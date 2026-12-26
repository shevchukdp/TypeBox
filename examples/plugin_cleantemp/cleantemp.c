/* cleantemp.dll - TypeBox temp inventory + guarded wipe (v0.42.0 wave 3, ROADMAP-V1 #6).
 *
 *   cleantemp              -> inventory (file count + bytes)
 *   cleantemp list         -> inventory (same read-only scan)
 *   cleantemp wipe         -> two-strike confirm, then clean temp files
 *   cleantemp cancel       -> clear pending confirmation
 *
 * SAFETY CONTRACT: with TYPEBOX_HEADLESS=1 (or [UI] Headless=1) no file is
 * deleted; wipe answers "cleantemp: [headless] would clean N file(s), B byte(s)".
 * [CleanTemp] Confirm=1 defaults to two presses within WarnSec=60 seconds.
 *
 * GPL-3.0 - (c) D. Shevchuk. Part of the TypeBox examples, continues
 * TypeAndRun by Evgeniy Galantsev (https://github.com/galancev/typeandrun).
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define TB_BUILDING_DLL
#include "typebox_plugin.h"

#define CLEANTEMP_OUT 1200
#define CLEANTEMP_MAX_FILES 20000

static const char* k[1] = { "cleantemp" };
static char g_out[CLEANTEMP_OUT];

static HWND g_mainWnd = NULL;
static int g_headless = 0;
static int g_confirm = 1;
static int g_warnSec = 60;
static int g_pending = 0;
static ULONGLONG g_pendingTick = 0;

static void loadConfig(void) {
    wchar_t exe[MAX_PATH] = {}, ini[MAX_PATH] = {}, hb[8];
    if (!GetModuleFileNameW(NULL, exe, MAX_PATH)) return;
    {
        wchar_t* bs = wcsrchr(exe, L'\\');
        if (bs) { bs[1] = 0; } else { exe[0] = 0; }
    }
    wsprintfW(ini, L"%sTypeBox.ini", exe);
    g_confirm = GetPrivateProfileIntW(L"CleanTemp", L"Confirm", 1, ini);
    g_warnSec = GetPrivateProfileIntW(L"CleanTemp", L"WarnSec", 60, ini);
    if (g_warnSec < 5) g_warnSec = 5;
    if (g_warnSec > 300) g_warnSec = 300;
    GetPrivateProfileStringW(L"UI", L"Headless", L"0", hb, 8, ini);
    if (hb[0] == L'1') g_headless = 1;
    {
        wchar_t e[8] = L"";
        if (GetEnvironmentVariableW(L"TYPEBOX_HEADLESS", e, 8) > 0 && e[0] == L'1')
            g_headless = 1;
    }
}

static int tempRoot(wchar_t* out, int cap) {
    DWORD n = GetTempPathW((DWORD)cap, out);
    if (n == 0 || n >= (DWORD)cap || out[0] == 0) return 0;
    return 1;
}

static int scanDir(const wchar_t* dir, int depth, int* files,
                   unsigned long long* bytes, int* capped) {
    wchar_t pat[MAX_PATH + 8];
    WIN32_FIND_DATAW fd;
    HANDLE hq;
    int done = 0;

    if (depth > 8) { *capped = 1; return 1; }
    if (dir[wcslen(dir) - 1] == L'\\')
        wsprintfW(pat, L"%s*", dir);
    else
        wsprintfW(pat, L"%s\\*", dir);
    hq = FindFirstFileW(pat, &fd);
    if (hq == INVALID_HANDLE_VALUE) return 0;
    do {
        if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0)
            continue;
        if (*files >= CLEANTEMP_MAX_FILES) { *capped = 1; break; }
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
                wchar_t sub[MAX_PATH];
                wsprintfW(sub, L"%s\\%s", dir, fd.cFileName);
                scanDir(sub, depth + 1, files, bytes, capped);
            }
        } else {
            unsigned long long sz = ((unsigned long long)fd.nFileSizeHigh << 32)
                                    + fd.nFileSizeLow;
            *files += 1;
            *bytes += sz;
            done++;
        }
    } while (FindNextFileW(hq, &fd));
    FindClose(hq);
    (void)done;
    return 1;
}

static int wipeDir(const wchar_t* dir, int depth, int* files,
                   unsigned long long* bytes) {
    wchar_t pat[MAX_PATH + 8];
    WIN32_FIND_DATAW fd;
    HANDLE hq;

    if (depth > 8) return 0;
    if (dir[wcslen(dir) - 1] == L'\\')
        wsprintfW(pat, L"%s*", dir);
    else
        wsprintfW(pat, L"%s\\*", dir);
    hq = FindFirstFileW(pat, &fd);
    if (hq == INVALID_HANDLE_VALUE) return 0;
    do {
        if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0)
            continue;
        if (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) {
            if (!(fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
                wchar_t sub[MAX_PATH];
                wsprintfW(sub, L"%s\\%s", dir, fd.cFileName);
                wipeDir(sub, depth + 1, files, bytes);
                RemoveDirectoryW(sub);
            }
        } else {
            wchar_t full[MAX_PATH];
            unsigned long long sz = ((unsigned long long)fd.nFileSizeHigh << 32)
                                    + fd.nFileSizeLow;
            wsprintfW(full, L"%s\\%s", dir, fd.cFileName);
            if (DeleteFileW(full)) {
                *files += 1;
                *bytes += sz;
            }
        }
    } while (FindNextFileW(hq, &fd));
    FindClose(hq);
    return 1;
}

static void usage(void) {
    lstrcpynA(g_out, "cleantemp: usage: cleantemp [list|wipe|cancel]", CLEANTEMP_OUT);
}

static char* inventory(void) {
    wchar_t root[MAX_PATH] = {};
    int files = 0, capped = 0;
    unsigned long long bytes = 0;
    if (!tempRoot(root, MAX_PATH)) {
        lstrcpynA(g_out, "cleantemp: cannot resolve temp folder", CLEANTEMP_OUT);
        return g_out;
    }
    scanDir(root, 0, &files, &bytes, &capped);
    if (capped) files = CLEANTEMP_MAX_FILES;
    snprintf(g_out, CLEANTEMP_OUT, "cleantemp: temp inventory: %d file(s), %llu byte(s)%s",
             files, bytes, capped ? " (capped)" : "");
    return g_out;
}

static char* wipe(void) {
    wchar_t root[MAX_PATH] = {};
    int files = 0, capped = 0;
    unsigned long long bytes = 0;
    int fresh;

    if (g_confirm) {
        fresh = !(g_pending && GetTickCount64() - g_pendingTick
                  < (ULONGLONG)g_warnSec * 1000ULL);
        if (fresh) {
            g_pending = 1;
            g_pendingTick = GetTickCount64();
            snprintf(g_out, CLEANTEMP_OUT,
                     "cleantemp: press again within %d s: cleantemp wipe", g_warnSec);
            return g_out;
        }
    }
    g_pending = 0;
    if (!tempRoot(root, MAX_PATH)) {
        lstrcpynA(g_out, "cleantemp: cannot resolve temp folder", CLEANTEMP_OUT);
        return g_out;
    }
    scanDir(root, 0, &files, &bytes, &capped);
    if (capped) files = CLEANTEMP_MAX_FILES;
    if (g_headless) {
        snprintf(g_out, CLEANTEMP_OUT,
                 "cleantemp: [headless] would clean %d file(s), %llu byte(s)%s",
                 files, bytes, capped ? " (capped)" : "");
        return g_out;
    }
    {
        int cleanedFiles = 0;
        unsigned long long cleanedBytes = 0;
        wipeDir(root, 0, &cleanedFiles, &cleanedBytes);
        snprintf(g_out, CLEANTEMP_OUT,
                 "cleantemp: cleaned %d file(s), %llu byte(s)", cleanedFiles, cleanedBytes);
    }
    return g_out;
}

static char* dispatch(const char* rest) {
    char work[256];
    char* p;
    int nt = 0;
    char* tok[4];

    if (!rest || !rest[0]) return inventory();
    lstrcpynA(work, rest, sizeof(work));
    p = work;
    while (*p && nt < 4) {
        while (*p == ' ' || *p == '\t') ++p;
        if (!*p) break;
        tok[nt++] = p;
        while (*p && *p != ' ' && *p != '\t') ++p;
        if (*p) *p++ = 0;
    }
    if (nt == 0) return inventory();
    if (_stricmp(tok[0], "list") == 0) return inventory();
    if (_stricmp(tok[0], "wipe") == 0) return wipe();
    if (_stricmp(tok[0], "cancel") == 0) {
        g_pending = 0;
        lstrcpynA(g_out, "cleantemp: confirmation cleared - nothing was wiped", CLEANTEMP_OUT);
        return g_out;
    }
    usage();
    return g_out;
}

TB_EXPORT int __cdecl GetCount(void) { return 1; }

TB_EXPORT const char* __cdecl GetString(int n) {
    return (n >= 0 && n < 1) ? k[n] : NULL;
}

TB_EXPORT TInfo __cdecl GetInfo(void) {
    return TbInfo("Clean temp", "1.0",
                  "cleantemp [list|wipe|cancel] - temp inventory sizes, guarded wipe",
                  "TypeBox examples", "GPL-3.0",
                  "https://github.com/shevchukdp/TypeBox");
}

static char g_etRows[4][48];
static int g_etCount = 0;

TB_EXPORT int __cdecl GetCountET(const char* input) {
    int len;
    g_etCount = 0;
    if (!input || !input[0]) return 0;
    len = lstrlenA(input);
    if (len <= 9 && _strnicmp(input, "cleantemp", (size_t)len) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "cleantemp list", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cleantemp wipe", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cleantemp cancel", sizeof(g_etRows[0]));
    } else if (_strnicmp(input, "cleantemp ", 10) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "cleantemp list", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "cleantemp wipe", sizeof(g_etRows[0]));
    }
    return g_etCount;
}

TB_EXPORT const char* __cdecl GetStringET(int n) {
    return (n >= 0 && n < g_etCount) ? g_etRows[n] : NULL;
}

TB_EXPORT void __cdecl Load(HWND mainWnd) {
    g_mainWnd = mainWnd;
    loadConfig();
}

TB_EXPORT void __cdecl Unload(void) { g_pending = 0; }

TB_EXPORT TExec __cdecl RunString(const char* line) {
    const char* rest;
    if (!line) return TbNoRun();
    while (*line == ' ' || *line == '\t') ++line;
    if (_strnicmp(line, "cleantemp", 9) != 0) return TbNoRun();
    if (line[9] && line[9] != ' ' && line[9] != '\t') return TbNoRun();
    rest = line + 9;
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
