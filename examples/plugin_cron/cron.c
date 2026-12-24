/* cron.dll - TypeBox cron humanizer (v0.40.0 wave, ROADMAP-V1 #6).
 *
 *   cron <min> <hour> <dom> <month> <dow>
 *   cron next <n> <min> <hour> <dom> <month> <dow>
 *   cron <sec> <min> <hour> <dom> <month> <dow>   (6 fields, seconds first)
 *
 * Pure calendar math: no timers, no network, no files, no side effects.
 * Returns the human description and the next runs in local time. The next
 * scan is bounded to eight years; Feb 29 is found inside that window.
 *
 * GPL-3.0 - (c) D. Shevchuk. Part of the TypeBox examples, continues
 * TypeAndRun by Evgeniy Galantsev (https://github.com/galancev/typeandrun).
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>
#include <time.h>

#define TB_BUILDING_DLL
#include "typebox_plugin.h"

#define CRON_OUT 2048
#define CRON_HORIZON_DAYS (366 * 8)

static const char* k[1] = { "cron" };
static char g_out[CRON_OUT];

static const char* kMonthFull[12] = {
    "january", "february", "march", "april", "may", "june",
    "july", "august", "september", "october", "november", "december"
};
static const char* kMonthAb[12] = {
    "jan", "feb", "mar", "apr", "may", "jun",
    "jul", "aug", "sep", "oct", "nov", "dec"
};
static const char* kDowFull[7] = {
    "sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"
};
static const char* kDowAb[7] = {
    "sun", "mon", "tue", "wed", "thu", "fri", "sat"
};
static const char* kDowPlural[7] = {
    "Sundays", "Mondays", "Tuesdays", "Wednesdays", "Thursdays", "Fridays", "Saturdays"
};
static const char* kDowFullCap[7] = {
    "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"
};
static const char* kMonthFullCap[12] = {
    "January", "February", "March", "April", "May", "June",
    "July", "August", "September", "October", "November", "December"
};

enum { F_SEC = 0, F_MIN, F_HOUR, F_DOM, F_MONTH, F_DOW };

typedef struct {
    uint64_t sec, min, hour, dom, month, dow;
    int hasSec;
} CronSpec;

static int ciEq(const char* a, const char* b) {
    size_t la = strlen(a), lb = strlen(b);
    return la == lb && _strnicmp(a, b, la) == 0;
}

static int parseMonthName(const char* s) {
    int i;
    for (i = 0; i < 12; ++i)
        if (ciEq(s, kMonthFull[i]) || ciEq(s, kMonthAb[i])) return i + 1;
    return -1;
}

static int parseDowName(const char* s) {
    int i;
    for (i = 0; i < 7; ++i)
        if (ciEq(s, kDowFull[i]) || ciEq(s, kDowAb[i])) return i;
    return -1;
}

static int parseVal(const char* s, int kind, int lo, int hi, int* out) {
    int i;
    if (!s || !s[0]) return 0;
    if (kind == F_MONTH) {
        int v = parseMonthName(s);
        if (v >= 0) { *out = v; return 1; }
    } else if (kind == F_DOW) {
        int v = parseDowName(s);
        if (v >= 0) { *out = v; return 1; }
    }
    for (i = 0; s[i]; ++i)
        if (s[i] < '0' || s[i] > '9') return 0;
    {
        long v = strtol(s, NULL, 10);
        if (kind == F_DOW) {
            if (v < 0 || v > 7) return 0;
        } else if (v < lo || v > hi) {
            return 0;
        }
        *out = (int)v;
        return 1;
    }
}

/* Parse one cron field into a bitmask. Supports *, n, a-b, lists and /step;
 * month/day names are accepted. Returns 0 on malformed or out-of-range input. */
static int parseField(const char* tok, int kind, uint64_t* maskOut, char* err, int errsz) {
    int lo = 0, hi = 0;
    char buf[96];
    char* p;
    uint64_t mask = 0;

    switch (kind) {
    case F_SEC: case F_MIN: lo = 0; hi = 59; break;
    case F_HOUR: lo = 0; hi = 23; break;
    case F_DOM: lo = 1; hi = 31; break;
    case F_MONTH: lo = 1; hi = 12; break;
    case F_DOW: lo = 0; hi = 7; break;
    default: return 0;
    }
    if (!tok || !tok[0] || strlen(tok) >= sizeof(buf)) {
        lstrcpynA(err, "empty or too long token", errsz);
        return 0;
    }
    lstrcpynA(buf, tok, sizeof(buf));
    p = buf;
    while (*p) {
        char* part = p;
        char* q = p;
        char* slash;
        char* dash;
        int start, end, step = 1;
        while (*q && *q != ',') ++q;
        if (*q == ',') { *q = 0; p = q + 1; } else p = q;
        if (!*part) { lstrcpynA(err, "empty list item", errsz); return 0; }

        slash = strchr(part, '/');
        if (slash) {
            *slash = 0;
            if (!slash[1]) { lstrcpynA(err, "missing step after /", errsz); return 0; }
            {
                char* sp = slash + 1;
                int i;
                for (i = 0; sp[i]; ++i)
                    if (sp[i] < '0' || sp[i] > '9') {
                        lstrcpynA(err, "step must be a number", errsz);
                        return 0;
                    }
                step = atoi(sp);
                if (step < 1 || step > hi - lo + 1) {
                    lstrcpynA(err, "step out of range", errsz);
                    return 0;
                }
            }
        }

        if (ciEq(part, "*") || (ciEq(part, "?") && (kind == F_DOM || kind == F_DOW))) {
            start = lo;
            end = hi;
        } else {
            dash = strchr(part, '-');
            if (dash) {
                *dash = 0;
                if (!parseVal(part, kind, lo, hi, &start) ||
                    !parseVal(dash + 1, kind, lo, hi, &end)) {
                    lstrcpynA(err, "bad range value", errsz);
                    return 0;
                }
            } else {
                if (!parseVal(part, kind, lo, hi, &start)) {
                    lstrcpynA(err, "bad value", errsz);
                    return 0;
                }
                end = slash ? hi : start;
            }
        }
        if (start < lo || start > hi || end < lo || end > hi) {
            lstrcpynA(err, "value out of range", errsz);
            return 0;
        }
        /* fri-sun is parsed as 5-0; treat a zero end after a positive start as
         * Sunday (7), the standard cron dow range convention. */
        if (kind == F_DOW && end == 0 && start > 0) end = 7;
        if (start > end) {
            lstrcpynA(err, "range start is after end", errsz);
            return 0;
        }
        {
            int v;
            for (v = start; v <= end; v += step) mask |= ((uint64_t)1 << v);
        }
    }
    *maskOut = mask;
    return 1;
}

static int parseSpec(char** tok, int nfields, CronSpec* sp, char* err, int errsz) {
    int i, base = 0;
    static const char* fields5[5] = {
        "minute", "hour", "day-of-month", "month", "day-of-week"
    };
    static const int kinds5[5] = { F_MIN, F_HOUR, F_DOM, F_MONTH, F_DOW };
    memset(sp, 0, sizeof(*sp));
    if (nfields == 6) {
        sp->hasSec = 1;
        if (!parseField(tok[0], F_SEC, &sp->sec, err, errsz)) {
            lstrcpynA(err, "seconds field error", errsz);
            return 0;
        }
        base = 1;
    } else {
        sp->hasSec = 0;
        sp->sec = 0;
    }
    for (i = 0; i < 5; ++i) {
        uint64_t m = 0;
        if (!parseField(tok[base + i], kinds5[i], &m, err, errsz)) {
            lstrcpynA(err, fields5[i], errsz);
            lstrcpynA(err + strlen(err), ": invalid value", (int)(errsz - strlen(err)));
            return 0;
        }
        switch (kinds5[i]) {
        case F_MIN: sp->min = m; break;
        case F_HOUR: sp->hour = m; break;
        case F_DOM: sp->dom = m; break;
        case F_MONTH: sp->month = m; break;
        case F_DOW: sp->dow = m; break;
        default: break;
        }
    }
    return 1;
}

static uint64_t bitsRange(int lo, int hi) {
    uint64_t m = 0; int i;
    for (i = lo; i <= hi; ++i) m |= ((uint64_t)1 << i);
    return m;
}

static int isFull(uint64_t m, int lo, int hi) {
    return m == bitsRange(lo, hi) || (m & bitsRange(lo, hi)) == bitsRange(lo, hi);
}

static int singleVal(uint64_t m, int lo, int hi, int* v) {
    int i, n = 0, last = -1;
    for (i = lo; i <= hi; ++i)
        if (m & ((uint64_t)1 << i)) { ++n; last = i; }
    if (n == 1) { *v = last; return 1; }
    return 0;
}

/* detect arithmetic progression from the first allowed value; returns start
 * and step when the mask is exactly {start, start+step, ...} within lo..hi. */
static int detectStep(uint64_t m, int lo, int hi, int* startOut, int* stepOut) {
    int i, start = -1, step = 0, first2 = -1;
    for (i = lo; i <= hi; ++i)
        if (m & ((uint64_t)1 << i)) {
            if (start < 0) start = i;
            else if (first2 < 0) first2 = i;
        }
    if (start < 0 || first2 < 0) return 0;
    step = first2 - start;
    if (step <= 0) return 0;
    for (i = lo; i <= hi; ++i) {
        int want = 0;
        if (i >= start) want = ((i - start) % step == 0) ? 1 : 0;
        if (((m & ((uint64_t)1 << i)) != 0) != (want != 0)) return 0;
    }
    *startOut = start;
    *stepOut = step;
    return step > 1;
}

static void twoDigit(char* out, int v) {
    if (v < 10) { out[0] = '0'; out[1] = (char)('0' + v); }
    else {
        out[0] = (char)('0' + v / 10);
        out[1] = (char)('0' + v % 10);
    }
}

static void fmtList(char* out, int cap, const char* label, uint64_t m,
                    int lo, int hi, int twoDigits) {
    char buf[256]; int pos = 0, i, first = 1;
    lstrcpynA(buf, label, sizeof(buf));
    pos = (int)strlen(buf);
    for (i = lo; i <= hi; ++i) {
        if (!(m & ((uint64_t)1 << i))) continue;
        char v[8];
        if (twoDigits) {
            twoDigit(v, i);
            v[2] = 0;
        } else {
            wsprintfA(v, "%d", i);
        }
        if (!first && pos < cap - 4) buf[pos++] = ',';
        lstrcpynA(buf + pos, v, cap - pos);
        pos = (int)strlen(buf);
        first = 0;
    }
    lstrcpynA(out, buf, cap);
}

static int dowAllowedMask(const CronSpec* sp, int day) {
    return (sp->dow & ((uint64_t)1 << day)) ||
           (day == 0 && (sp->dow & ((uint64_t)1 << 7)));
}

static int dowFull(const CronSpec* sp) {
    int i;
    for (i = 0; i < 7; ++i)
        if (!dowAllowedMask(sp, i)) return 0;
    return 1;
}

static void describeDow(char* out, int cap, const CronSpec* sp) {
    int allowed[7], n = 0, i;
    for (i = 0; i < 7; ++i) allowed[i] = dowAllowedMask(sp, i) != 0;
    for (i = 0; i < 7; ++i) if (allowed[i]) ++n;
    if (n == 7) { out[0] = 0; return; }
    if (n == 1) {
        for (i = 0; i < 7; ++i)
            if (allowed[i]) { lstrcpynA(out, kDowPlural[i], cap); return; }
    }
    {
        int start = -1, contiguous = 1;
        for (i = 0; i < 7; ++i) if (allowed[i]) { start = i; break; }
        for (i = start; i < 7; ++i) {
            if (allowed[i]) continue;
            if (i < start + n) contiguous = 0;
        }
        if (start >= 0 && contiguous && start + n <= 7) {
            char a[64];
            wsprintfA(a, "%s-%s", kDowFullCap[start], kDowFullCap[start + n - 1]);
            lstrcpynA(out, a, cap);
            return;
        }
        /* wrap range (Sat-Sun in cron is 6,7 -> 6,0) */
        if (allowed[6] && allowed[0]) {
            int hi = 6, lo = 0;
            while (lo <= hi && allowed[lo]) ++lo;
            if (lo > hi) { lstrcpynA(out, "Sat-Sun", cap); return; }
            /* check contiguous tail/head only */
            {
                int tail = 0;
                for (i = 6; i >= 0 && allowed[i]; --i) ++tail;
                int head = 0;
                for (i = 0; i <= 6 && allowed[i]; ++i) ++head;
                if (tail + head == n) {
                    char a[64];
                    wsprintfA(a, "%s-%s", kDowFullCap[7 - tail], kDowFullCap[head - 1]);
                    lstrcpynA(out, a, cap);
                    return;
                }
            }
        }
        {
            int pos = 0;
            for (i = 0; i < 7; ++i) {
                if (!allowed[i]) continue;
                if (pos && pos < cap - 4) out[pos++] = ',';
                lstrcpynA(out + pos, kDowFullCap[i], cap - pos);
                pos = (int)strlen(out);
            }
            out[pos] = 0;
        }
    }
}

static void describeDom(char* out, int cap, const CronSpec* sp) {
    uint64_t domFull = bitsRange(1, 31);
    int domVal = 0;
    if (sp->dom == domFull) { out[0] = 0; return; }
    if (singleVal(sp->dom, 1, 31, &domVal)) {
        wsprintfA(out, "day %d", domVal);
        return;
    }
    fmtList(out, cap, "days ", sp->dom, 1, 31, 0);
}

static void describeMonth(char* out, int cap, const CronSpec* sp) {
    uint64_t monFull = bitsRange(1, 12);
    char buf[128]; int pos = 0, first = 1, i;
    if (sp->month == monFull) { out[0] = 0; return; }
    lstrcpynA(buf, "in ", sizeof(buf));
    pos = 3;
    for (i = 1; i <= 12; ++i) {
        if (!(sp->month & ((uint64_t)1 << i))) continue;
        if (!first && pos < cap - 4) buf[pos++] = ',';
        lstrcpynA(buf + pos, kMonthFullCap[i - 1], sizeof(buf) - pos);
        pos = (int)strlen(buf);
        first = 0;
    }
    lstrcpynA(out, buf, cap);
}

static void describeTime(char* out, int cap, const CronSpec* sp) {
    int hs = -1, ms = -1, ss = -1;
    int hourFull = isFull(sp->hour, 0, 23);
    int minFull = isFull(sp->min, 0, 59);
    int secFull = sp->hasSec ? isFull(sp->sec, 0, 59) : 1;
    int hourSingle = singleVal(sp->hour, 0, 23, &hs);
    int minSingle = singleVal(sp->min, 0, 59, &ms);
    int secSingle = sp->hasSec ? singleVal(sp->sec, 0, 59, &ss) : 0;
    int mstep = 0, mstart = 0, hstep = 0, hstart = 0;

    if (sp->hasSec) {
        if (hourFull && minFull && secFull) { lstrcpynA(out, "every second", cap); return; }
        if (hourFull && minFull && secSingle) {
            char b[32]; wsprintfA(b, "every minute at :%02d", ss);
            lstrcpynA(out, b, cap); return;
        }
        if (hourFull && minFull) {
            int sstep = 0, sstart = 0;
            if (detectStep(sp->sec, 0, 59, &sstart, &sstep)) {
                wsprintfA(out, "every %d seconds", sstep);
                return;
            }
            lstrcpynA(out, "at selected seconds", cap);
            return;
        }
    }
    if (hourFull && minFull) { lstrcpynA(out, "every minute", cap); return; }
    if (hourFull && minSingle) {
        if (sp->hasSec && secSingle && ss != 0) {
            wsprintfA(out, "every hour at :%02d:%02d", ms, ss);
        } else {
            wsprintfA(out, "every hour at :%02d", ms);
        }
        return;
    }
    if (hourSingle && minFull) {
        wsprintfA(out, "every minute during hour %02d", hs);
        return;
    }
    if (hourSingle && minSingle) {
        if (sp->hasSec && secSingle) {
            wsprintfA(out, "%02d:%02d:%02d", hs, ms, ss);
        } else if (sp->hasSec && secFull) {
            wsprintfA(out, "%02d:%02d (any second)", hs, ms);
        } else {
            wsprintfA(out, "%02d:%02d", hs, ms);
        }
        return;
    }
    if (minFull && hourFull && detectStep(sp->min, 0, 59, &mstart, &mstep)) {
        wsprintfA(out, "every %d minutes", mstep);
        return;
    }
    if (detectStep(sp->min, 0, 59, &mstart, &mstep) && hourFull) {
        wsprintfA(out, "every %d minutes", mstep);
        return;
    }
    if (detectStep(sp->hour, 0, 23, &hstart, &hstep)) {
        wsprintfA(out, "hours every %d at minute ", hstep);
        if (minSingle) wsprintfA(out + (int)strlen(out), "%02d", ms);
        else fmtList(out + (int)strlen(out), cap - (int)strlen(out),
                     "minute ", sp->min, 0, 59, 1);
        return;
    }
    if (minSingle) wsprintfA(out, "at :%02d", ms);
    else fmtList(out, cap, "minute ", sp->min, 0, 59, 1);
    if (!hourFull) {
        char hbuf[128]; fmtList(hbuf, sizeof(hbuf), " hour ", sp->hour, 0, 23, 1);
        lstrcpynA(out + (int)strlen(out), hbuf, cap - (int)strlen(out));
    }
}

static void describeSpec(const CronSpec* sp, char* out, int cap) {
    char dowDesc[160] = "", domDesc[64] = "", monDesc[64] = "", timeDesc[160] = "";
    int dowIsFull = dowFull(sp);
    int domWild = sp->dom == bitsRange(1, 31);
    describeDow(dowDesc, sizeof(dowDesc), sp);
    describeDom(domDesc, sizeof(domDesc), sp);
    describeMonth(monDesc, sizeof(monDesc), sp);
    describeTime(timeDesc, sizeof(timeDesc), sp);

    if (!dowIsFull) {
        lstrcpynA(out, dowDesc, cap);
        if (!domWild && domDesc[0]) {
            lstrcpynA(out + (int)strlen(out), " or ", cap - (int)strlen(out));
            lstrcpynA(out + (int)strlen(out), domDesc, cap - (int)strlen(out));
        }
        if (monDesc[0]) {
            lstrcpynA(out + (int)strlen(out), " ", cap - (int)strlen(out));
            lstrcpynA(out + (int)strlen(out), monDesc, cap - (int)strlen(out));
        }
    } else if (!domWild && domDesc[0]) {
        lstrcpynA(out, domDesc, cap);
        if (monDesc[0]) {
            lstrcpynA(out + (int)strlen(out), " ", cap - (int)strlen(out));
            lstrcpynA(out + (int)strlen(out), monDesc, cap - (int)strlen(out));
        }
    } else if (monDesc[0]) {
        lstrcpynA(out, "every day ", cap);
        lstrcpynA(out + (int)strlen(out), monDesc, cap - (int)strlen(out));
    } else if (_strnicmp(timeDesc, "every ", 6) == 0) {
        out[0] = 0;
    } else {
        lstrcpynA(out, "every day", cap);
    }
    if (timeDesc[0]) {
        if (out[0] && cap - (int)strlen(out) > 2)
            lstrcpynA(out + (int)strlen(out), " ", cap - (int)strlen(out));
        lstrcpynA(out + (int)strlen(out), timeDesc, cap - (int)strlen(out));
    }
}

static int dayMatches(const CronSpec* sp, int mon, int dom, int wday) {
    uint64_t domFull = bitsRange(1, 31);
    int domWild = sp->dom == domFull;
    int dowWild = dowFull(sp);
    int domOk = (sp->dom & ((uint64_t)1 << dom)) != 0;
    int dowOk = dowAllowedMask(sp, wday) != 0;
    int monOk = (sp->month & ((uint64_t)1 << mon)) != 0;
    if (!monOk) return 0;
    if (domWild && dowWild) return 1;
    if (domWild) return dowOk;
    if (dowWild) return domOk;
    return domOk || dowOk;
}

static int localtime_safe(struct tm* out, const time_t* t);

static int nextRuns(const CronSpec* sp, int want, char* out, int cap) {
    time_t now = time(NULL);
    struct tm lt;
    struct tm base;
    int used = 0, offset;
    char* pos = out;
    int remaining = cap;

    if (!localtime_safe(&lt, &now)) return 0;
    base = lt;
    base.tm_hour = 12;
    base.tm_min = 0;
    base.tm_sec = 0;
    base.tm_isdst = -1;
    {
        time_t bt = mktime(&base);
        if (bt == (time_t)-1) return 0;
        lt = *localtime(&bt);
        base = lt;
    }

    for (offset = 0; offset <= CRON_HORIZON_DAYS && used < want; ++offset) {
        struct tm day = base;
        int hour, minute, second;
        day.tm_mday += offset;
        day.tm_hour = 12;
        day.tm_min = 0;
        day.tm_sec = 0;
        day.tm_isdst = -1;
        {
            time_t dt = mktime(&day);
            if (dt == (time_t)-1) continue;
            day = *localtime(&dt);
        }
        if (!dayMatches(sp, day.tm_mon + 1, day.tm_mday, day.tm_wday)) continue;
        for (hour = 0; hour < 24; ++hour) {
            if (!(sp->hour & ((uint64_t)1 << hour))) continue;
            for (minute = 0; minute < 60; ++minute) {
                if (!(sp->min & ((uint64_t)1 << minute))) continue;
                if (!sp->hasSec) {
                    second = 0;
                    {
                        struct tm cand = day;
                        time_t ct;
                        cand.tm_hour = hour;
                        cand.tm_min = minute;
                        cand.tm_sec = second;
                        cand.tm_isdst = -1;
                        ct = mktime(&cand);
                        if (ct != (time_t)-1 && ct > now) {
                            int y = cand.tm_year + 1900;
                            int mo = cand.tm_mon + 1;
                            int d = cand.tm_mday;
                            int w = cand.tm_wday;
                            char line[48];
                            wsprintfA(line, "%s %04d-%02d-%02d %02d:%02d",
                                      kDowAb[w], y, mo, d, hour, minute);
                            if (remaining > (int)strlen(line) + 3) {
                                lstrcpynA(pos, line, remaining);
                                pos += (int)strlen(line);
                                remaining -= (int)strlen(line);
                                used++;
                                if (used < want && remaining > 2) {
                                    pos[0] = ','; pos[1] = ' '; pos[2] = 0;
                                    pos += 2; remaining -= 2;
                                }
                            }
                            if (used >= want) break;
                        }
                    }
                } else {
                    for (second = 0; second < 60; ++second) {
                        if (!(sp->sec & ((uint64_t)1 << second))) continue;
                        {
                            struct tm cand = day;
                            time_t ct;
                            cand.tm_hour = hour;
                            cand.tm_min = minute;
                            cand.tm_sec = second;
                            cand.tm_isdst = -1;
                            ct = mktime(&cand);
                            if (ct != (time_t)-1 && ct > now) {
                                int y = cand.tm_year + 1900;
                                int mo = cand.tm_mon + 1;
                                int d = cand.tm_mday;
                                int w = cand.tm_wday;
                                char line[64];
                                wsprintfA(line, "%s %04d-%02d-%02d %02d:%02d:%02d",
                                          kDowAb[w], y, mo, d, hour, minute, second);
                                if (remaining > (int)strlen(line) + 3) {
                                    lstrcpynA(pos, line, remaining);
                                    pos += (int)strlen(line);
                                    remaining -= (int)strlen(line);
                                    used++;
                                    if (used < want && remaining > 2) {
                                        pos[0] = ','; pos[1] = ' '; pos[2] = 0;
                                        pos += 2; remaining -= 2;
                                    }
                                }
                                if (used >= want) break;
                            }
                        }
                    }
                    if (used >= want) break;
                }
                if (used >= want) break;
            }
            if (used >= want) break;
        }
    }
    out[used ? (int)strlen(out) : 0] = 0;
    return used;
}

static int localtime_safe(struct tm* out, const time_t* t) {
    struct tm* p = localtime(t);
    if (!p) return 0;
    *out = *p;
    return 1;
}

static void usage(void) {
    lstrcpynA(g_out,
        "cron: usage: cron <min> <hour> <dom> <month> <dow> | "
        "cron next <1-10> <min> <hour> <dom> <month> <dow> "
        "(6 fields = sec first)", CRON_OUT);
}

static char* splitTokens(const char* rest, char* work, int workCap, char** tok, int maxTok, int* nt) {
    int n = 0;
    char* p;
    *nt = 0;
    if (!rest) return NULL;
    lstrcpynA(work, rest, workCap);
    p = work;
    while (*p && n < maxTok) {
        while (*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n') ++p;
        if (!*p) break;
        tok[n++] = p;
        while (*p && !(*p == ' ' || *p == '\t' || *p == '\r' || *p == '\n')) ++p;
        if (*p) *p++ = 0;
    }
    *nt = n;
    return work;
}

static char* dispatch(const char* rest) {
    char pre[512];
    char work[512];
    char* tok[10];
    int nt = 0, nfields, want = 5, i;
    CronSpec sp;
    char err[128];

    if (!rest || !rest[0]) { usage(); return g_out; }
    lstrcpynA(pre, rest, sizeof(pre));
    {
        size_t plen = strlen(pre);
        if (plen >= 2 && pre[0] == '"' && pre[plen - 1] == '"') {
            pre[plen - 1] = 0;
            memmove(pre, pre + 1, plen - 1);
        }
    }
    splitTokens(pre, work, sizeof(work), tok, 10, &nt);
    if (nt == 0) { usage(); return g_out; }

    if (ciEq(tok[0], "next")) {
        if (nt < 2) { usage(); return g_out; }
        for (i = 0; tok[1][i]; ++i)
            if (tok[1][i] < '0' || tok[1][i] > '9') {
                lstrcpynA(g_out, "cron: next count must be a number 1-10", CRON_OUT);
                return g_out;
            }
        want = atoi(tok[1]);
        if (want < 1 || want > 10) {
            lstrcpynA(g_out, "cron: next count must be 1-10", CRON_OUT);
            return g_out;
        }
        nfields = nt - 2;
        if (nfields != 5 && nfields != 6) {
            wsprintfA(g_out, "cron: expected 5 cron fields (or 6 with seconds), got %d", nfields);
            return g_out;
        }
        if (!parseSpec(tok + 2, nfields, &sp, err, sizeof(err))) {
            wsprintfA(g_out, "cron: %s", err);
            return g_out;
        }
    } else {
        nfields = nt;
        if (nfields != 5 && nfields != 6) {
            wsprintfA(g_out, "cron: expected 5 cron fields (or 6 with seconds), got %d", nfields);
            return g_out;
        }
        if (!parseSpec(tok, nfields, &sp, err, sizeof(err))) {
            wsprintfA(g_out, "cron: %s", err);
            return g_out;
        }
    }

    {
        char desc[512] = "";
        char runs[900] = "";
        int got;
        describeSpec(&sp, desc, sizeof(desc));
        got = nextRuns(&sp, want, runs, sizeof(runs));
        if (got == 0) {
            wsprintfA(g_out, "cron: %s | next %d: none within 8 years", desc, want);
        } else {
            wsprintfA(g_out, "cron: %s | next %d: %s", desc, want, runs);
        }
        return g_out;
    }
}

TB_EXPORT int __cdecl GetCount(void) { return 1; }

TB_EXPORT const char* __cdecl GetString(int n) {
    return (n >= 0 && n < 1) ? k[n] : NULL;
}

TB_EXPORT TInfo __cdecl GetInfo(void) {
    return TbInfo("Cron", "1.0",
                  "cron <min> <hour> <dom> <month> <dow> - humanize and list next runs",
                  "TypeBox examples", "GPL-3.0",
                  "https://github.com/shevchukdp/TypeBox");
}

static char g_etRows[5][128];
static int g_etCount = 0;

TB_EXPORT int __cdecl GetCountET(const char* input) {
    int len;
    g_etCount = 0;
    if (!input || !input[0]) return 0;
    len = lstrlenA(input);
    if (len <= 4 && _strnicmp(input, "cron", (size_t)len) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "cron 0 3 * * 1", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cron */5 * * * *", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cron 30 8 * * 1-5", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cron 15 14 1 * *", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cron next 5 0 3 * * 1", sizeof(g_etRows[0]));
    } else if (_strnicmp(input, "cron ", 5) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "cron 0 3 * * 1", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cron next 5 0 3 * * 1", sizeof(g_etRows[0]));
    }
    return g_etCount;
}

TB_EXPORT const char* __cdecl GetStringET(int n) {
    return (n >= 0 && n < g_etCount) ? g_etRows[n] : NULL;
}

TB_EXPORT void __cdecl Load(HWND mainWnd) { (void)mainWnd; }
TB_EXPORT void __cdecl Unload(void) { }

TB_EXPORT TExec __cdecl RunString(const char* line) {
    const char* rest;
    if (!line) return TbNoRun();
    while (*line == ' ' || *line == '\t') ++line;
    if (_strnicmp(line, "cron", 4) != 0) return TbNoRun();
    if (line[4] && line[4] != ' ' && line[4] != '\t') return TbNoRun();
    rest = line + 4;
    while (*rest == ' ' || *rest == '\t') ++rest;
    {
        char* ans = dispatch(rest);
        if (!ans || !ans[0]) return TbNoRun();
        return TbAnswer(ans, 0, (int)strlen(ans));
    }
}

BOOL WINAPI DllMain(HINSTANCE h, DWORD reason, void* unused) {
    (void)unused; (void)h;
    if (reason == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(h);
    return TRUE;
}
