/* httpcode.dll - TypeBox HTTP status explainer (v0.41.0 wave 2, ROADMAP-V1 #6).
 *
 *   httpcode 404
 *   httpcode not found
 *   httpcode bad gateway
 *
 * Offline table only: no network, no files, no side effects. Answers with the
 * status title and a short plain-language hint; 4xx/5xx codes and words are
 * matched case-insensitively against the embedded table.
 *
 * GPL-3.0 - (c) D. Shevchuk. Part of the TypeBox examples, continues
 * TypeAndRun by Evgeniy Galantsev (https://github.com/galancev/typeandrun).
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>

#define TB_BUILDING_DLL
#include "typebox_plugin.h"

#define HTTPCODE_OUT 1400

static const char* k[1] = { "httpcode" };
static char g_out[HTTPCODE_OUT];

typedef struct {
    int code;
    const char* title;
    const char* hint;
} HttpDef;

static const HttpDef kDefs[] = {
    { 400, "Bad Request", "the server could not understand the request" },
    { 401, "Unauthorized", "authentication is required or failed" },
    { 402, "Payment Required", "payment is required to access this resource" },
    { 403, "Forbidden", "the server understood the request but refuses it" },
    { 404, "Not Found", "the requested resource could not be found" },
    { 405, "Method Not Allowed", "the request method is not supported here" },
    { 406, "Not Acceptable", "the server cannot produce a response matching the request" },
    { 407, "Proxy Authentication Required", "the proxy requires authentication" },
    { 408, "Request Timeout", "the server timed out waiting for the request" },
    { 409, "Conflict", "the request conflicts with the current state of the resource" },
    { 410, "Gone", "the resource is no longer available at this address" },
    { 411, "Length Required", "the request must declare its Content-Length" },
    { 412, "Precondition Failed", "a precondition in the request was not met" },
    { 413, "Payload Too Large", "the request body is larger than the server accepts" },
    { 414, "URI Too Long", "the request URI is longer than the server accepts" },
    { 415, "Unsupported Media Type", "the request media type is not supported" },
    { 416, "Range Not Satisfiable", "the requested range cannot be served" },
    { 417, "Expectation Failed", "the server cannot meet the expect request header" },
    { 418, "I'm a teapot", "an April Fools status kept in the RFC table" },
    { 421, "Misdirected Request", "the request was sent to a server unable to answer" },
    { 422, "Unprocessable Entity", "the request was well-formed but semantically invalid" },
    { 423, "Locked", "the resource is locked" },
    { 424, "Failed Dependency", "the request failed because a dependency failed" },
    { 425, "Too Early", "the server is not ready to process the request yet" },
    { 426, "Upgrade Required", "the client should switch to a different protocol" },
    { 428, "Precondition Required", "the request must carry a precondition" },
    { 429, "Too Many Requests", "the client is sending requests too quickly" },
    { 431, "Request Header Fields Too Large", "the request headers exceed the server limit" },
    { 451, "Unavailable For Legal Reasons", "access is blocked for legal reasons" },
    { 500, "Internal Server Error", "the server hit an unexpected condition" },
    { 501, "Not Implemented", "the server does not support the requested method" },
    { 502, "Bad Gateway", "an upstream server returned an invalid response" },
    { 503, "Service Unavailable", "the server is temporarily unable to handle the request" },
    { 504, "Gateway Timeout", "an upstream server did not answer in time" },
    { 505, "HTTP Version Not Supported", "the server does not support the HTTP version" },
    { 506, "Variant Also Negotiates", "content negotiation is misconfigured" },
    { 507, "Insufficient Storage", "the server could not store the request data" },
    { 508, "Loop Detected", "an infinite loop was detected while processing" },
    { 510, "Not Extended", "an extension required by the server is not supported" },
    { 511, "Network Authentication Required", "authentication is required to access the network" }
};
static const int kDefCount = (int)(sizeof(kDefs) / sizeof(kDefs[0]));

static const HttpDef* findCode(int code) {
    int i;
    for (i = 0; i < kDefCount; ++i)
        if (kDefs[i].code == code) return &kDefs[i];
    return NULL;
}

static const HttpDef* findWords(const char* words) {
    int i;
    char low[256];
    int n = 0;
    if (!words || !words[0]) return NULL;
    for (i = 0; words[i] && n < (int)sizeof(low) - 1; ++i) {
        low[n++] = (char)tolower((unsigned char)words[i]);
    }
    low[n] = 0;
    for (i = 0; i < kDefCount; ++i) {
        char title[128];
        int j;
        for (j = 0; kDefs[i].title[j] && j < (int)sizeof(title) - 1; ++j)
            title[j] = (char)tolower((unsigned char)kDefs[i].title[j]);
        title[j] = 0;
        if (strstr(title, low)) return &kDefs[i];
    }
    return NULL;
}

static void usage(void) {
    lstrcpynA(g_out, "httpcode: usage: httpcode <code> | httpcode <words>", HTTPCODE_OUT);
}

static char* dispatch(const char* rest) {
    char work[512];
    int nt = 0;
    char* tok[8];
    char* p;
    int i;

    if (!rest || !rest[0]) { usage(); return g_out; }
    lstrcpynA(work, rest, sizeof(work));
    p = work;
    while (*p && nt < 8) {
        while (*p == ' ' || *p == '\t') ++p;
        if (!*p) break;
        tok[nt++] = p;
        while (*p && *p != ' ' && *p != '\t') ++p;
        if (*p) *p++ = 0;
    }
    if (nt == 0) { usage(); return g_out; }

    {
        int allDigits = 1;
        for (i = 0; tok[0][i]; ++i)
            if (tok[0][i] < '0' || tok[0][i] > '9') { allDigits = 0; break; }
        if (allDigits) {
            int code = atoi(tok[0]);
            const HttpDef* d;
            if (code < 400 || code > 599) {
                lstrcpynA(g_out, "httpcode: code must be a 4xx or 5xx HTTP status", HTTPCODE_OUT);
                return g_out;
            }
            d = findCode(code);
            if (!d) {
                wsprintfA(g_out, "httpcode: %d is not in the offline 4xx/5xx table", code);
                return g_out;
            }
            wsprintfA(g_out, "httpcode: %d %s - %s", d->code, d->title, d->hint);
            return g_out;
        }
        /* words: join tokens with single spaces */
        {
            char phrase[256];
            int pos = 0;
            for (i = 0; i < nt; ++i) {
                if (i && pos < (int)sizeof(phrase) - 2) phrase[pos++] = ' ';
                lstrcpynA(phrase + pos, tok[i], (int)sizeof(phrase) - pos);
                pos = (int)strlen(phrase);
            }
            phrase[pos] = 0;
            {
                const HttpDef* d = findWords(phrase);
                if (!d) {
                    wsprintfA(g_out, "httpcode: no match for '%s' in offline 4xx/5xx table", phrase);
                    return g_out;
                }
                wsprintfA(g_out, "httpcode: %d %s - %s", d->code, d->title, d->hint);
                return g_out;
            }
        }
    }
}

TB_EXPORT int __cdecl GetCount(void) { return 1; }

TB_EXPORT const char* __cdecl GetString(int n) {
    return (n >= 0 && n < 1) ? k[n] : NULL;
}

TB_EXPORT TInfo __cdecl GetInfo(void) {
    return TbInfo("HTTP code", "1.0",
                  "httpcode <code> | httpcode <words> - offline HTTP 4xx/5xx explainer",
                  "TypeBox examples", "GPL-3.0",
                  "https://github.com/shevchukdp/TypeBox");
}

static char g_etRows[6][64];
static int g_etCount = 0;

TB_EXPORT int __cdecl GetCountET(const char* input) {
    int len;
    g_etCount = 0;
    if (!input || !input[0]) return 0;
    len = lstrlenA(input);
    if (len <= 8 && _strnicmp(input, "httpcode", (size_t)len) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "httpcode 404", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "httpcode 401", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "httpcode 500", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "httpcode 503", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "httpcode bad gateway", sizeof(g_etRows[0]));
    } else if (_strnicmp(input, "httpcode ", 9) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "httpcode 404", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "httpcode 502", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "httpcode not found", sizeof(g_etRows[0]));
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
    if (_strnicmp(line, "httpcode", 8) != 0) return TbNoRun();
    if (line[8] && line[8] != ' ' && line[8] != '\t') return TbNoRun();
    rest = line + 8;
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
