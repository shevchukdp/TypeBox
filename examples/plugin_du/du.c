/* du.dll - TypeBox directory size summary (v0.43.0 wave 4, ROADMAP-V1 #6).
 *
 *   du <dir> [depth]
 *
 * Offline read-only scan: counts files/bytes and lists the top-N entries at
 * the requested display depth (1..6, default 1). Directory sizes aggregate
 * recursively; files count at their own size. No network, no writes, no
 * side effects. Scan is capped at 50000 files / depth 8 with an honest
 * "(capped)" marker.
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

#define DU_OUT 1800
#define DU_MAX_ENTRIES 512
#define DU_MAX_FILES 50000
#define DU_MAX_DEPTH 8

static const char* k[1] = { "du" };
static char g_out[DU_OUT];

typedef struct {
    char rel[260];
    unsigned long long size;
    int depth;
} DuEntry;

static DuEntry g_entries[DU_MAX_ENTRIES];
static int g_entryCount = 0;
static int g_files = 0;
static unsigned long long g_bytes = 0;
static int g_capped = 0;

static void relJoin(const char* base, const char* name, char* out, int cap) {
    if (!base || !base[0]) {
        lstrcpynA(out, name, cap);
    } else {
        snprintf(out, cap, "%s/%s", base, name);
    }
}

static unsigned long long scanTree(const wchar_t* dir, const char* relBase, int depth) {
    wchar_t pat[MAX_PATH + 8];
    WIN32_FIND_DATAW fd;
    HANDLE hq;
    unsigned long long dirBytes = 0;

    if (g_capped || depth > DU_MAX_DEPTH) return dirBytes;
    if (dir[wcslen(dir) - 1] == L'\\')
        wsprintfW(pat, L"%s*", dir);
    else
        wsprintfW(pat, L"%s\\*", dir);
    hq = FindFirstFileW(pat, &fd);
    if (hq == INVALID_HANDLE_VALUE) return dirBytes;
    do {
        if (wcscmp(fd.cFileName, L".") == 0 || wcscmp(fd.cFileName, L"..") == 0)
            continue;
        if (g_files >= DU_MAX_FILES) { g_capped = 1; break; }
        {
            wchar_t full[MAX_PATH];
            char nameA[260];
            char rel[260];
            unsigned long long sz;
            int isDir = (fd.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY) != 0;
            wsprintfW(full, L"%s\\%s", dir, fd.cFileName);
            WideCharToMultiByte(CP_ACP, 0, fd.cFileName, -1, nameA, sizeof(nameA), NULL, NULL);
            relJoin(relBase, nameA, rel, sizeof(rel));
            if (isDir && !(fd.dwFileAttributes & FILE_ATTRIBUTE_REPARSE_POINT)) {
                sz = scanTree(full, rel, depth + 1);
                dirBytes += sz;
            } else if (isDir) {
                sz = 0;
            } else {
                sz = ((unsigned long long)fd.nFileSizeHigh << 32) + fd.nFileSizeLow;
                g_files += 1;
                g_bytes += sz;
                dirBytes += sz;
            }
            if (depth <= DU_MAX_DEPTH && g_entryCount < DU_MAX_ENTRIES) {
                DuEntry* e = &g_entries[g_entryCount++];
                lstrcpynA(e->rel, rel, sizeof(e->rel));
                e->size = sz;
                e->depth = depth;
            }
        }
    } while (FindNextFileW(hq, &fd));
    FindClose(hq);
    return dirBytes;
}

static char* dispatch(const char* rest) {
    char work[512];
    char* tok[4];
    int nt = 0;
    char* p;
    int maxDepth = 1;
    wchar_t dirW[MAX_PATH];
    DWORD attr;
    int i;

    if (!rest || !rest[0]) {
        lstrcpynA(g_out, "du: usage: du <dir> [depth]", DU_OUT);
        return g_out;
    }
    lstrcpynA(work, rest, sizeof(work));
    p = work;
    while (*p && nt < 4) {
        while (*p == ' ' || *p == '\t') ++p;
        if (!*p) break;
        if (*p == '"') {
            ++p;
            tok[nt++] = p;
            while (*p && *p != '"') ++p;
            if (*p == '"') *p++ = 0; else { tok[nt - 1] = NULL; break; }
        } else {
            tok[nt++] = p;
            while (*p && *p != ' ' && *p != '\t') ++p;
            if (*p) *p++ = 0;
        }
    }
    if (nt < 1 || !tok[0] || !tok[0][0]) {
        lstrcpynA(g_out, "du: usage: du <dir> [depth]", DU_OUT);
        return g_out;
    }
    if (nt >= 2 && tok[1]) {
        int depthOk = 1;
        for (i = 0; tok[1][i]; ++i)
            if (tok[1][i] < '0' || tok[1][i] > '9') { depthOk = 0; break; }
        if (!depthOk || tok[1][0] == 0) {
            lstrcpynA(g_out, "du: depth must be 1-6", DU_OUT);
            return g_out;
        }
        maxDepth = atoi(tok[1]);
        if (maxDepth < 1 || maxDepth > 6) {
            lstrcpynA(g_out, "du: depth must be 1-6", DU_OUT);
            return g_out;
        }
    }

    if (MultiByteToWideChar(CP_ACP, 0, tok[0], -1, dirW, MAX_PATH) == 0) {
        lstrcpynA(g_out, "du: directory name too long", DU_OUT);
        return g_out;
    }
    attr = GetFileAttributesW(dirW);
    if (attr == INVALID_FILE_ATTRIBUTES) {
        snprintf(g_out, DU_OUT, "du: path not found: %s", tok[0]);
        return g_out;
    }
    if (!(attr & FILE_ATTRIBUTE_DIRECTORY)) {
        snprintf(g_out, DU_OUT, "du: not a directory: %s", tok[0]);
        return g_out;
    }

    g_entryCount = 0; g_files = 0; g_bytes = 0; g_capped = 0;
    scanTree(dirW, "", 1);

    /* top N entries at display depth <= maxDepth, sorted descending by size */
    {
        DuEntry top[8];
        int nTop = 0;
        int limit = 5;
        for (i = 0; i < g_entryCount && nTop < 8; ++i) {
            if (g_entries[i].depth > maxDepth) continue;
            if (nTop < limit) {
                top[nTop++] = g_entries[i];
            } else {
                int minIdx = 0, j;
                for (j = 1; j < nTop; ++j)
                    if (top[j].size < top[minIdx].size) minIdx = j;
                if (g_entries[i].size > top[minIdx].size) top[minIdx] = g_entries[i];
            }
        }
        /* simple insertion sort descending */
        {
            int a, b;
            for (a = 1; a < nTop; ++a) {
                DuEntry key = top[a];
                b = a - 1;
                while (b >= 0 && top[b].size < key.size) { top[b + 1] = top[b]; --b; }
                top[b + 1] = key;
            }
        }
        snprintf(g_out, DU_OUT, "du: %d file(s), %llu byte(s)%s | top %d: ",
                 g_files, g_bytes, g_capped ? " (capped)" : "", nTop);
        {
            int pos = (int)strlen(g_out);
            for (i = 0; i < nTop; ++i) {
                if (i && pos < DU_OUT - 4) { g_out[pos++] = ','; g_out[pos++] = ' '; g_out[pos] = 0; }
                {
                    char line[320];
                    snprintf(line, sizeof(line), "%s %llu", top[i].rel, top[i].size);
                    lstrcpynA(g_out + pos, line, DU_OUT - pos);
                    pos = (int)strlen(g_out);
                }
            }
            g_out[pos] = 0;
        }
    }
    return g_out;
}

TB_EXPORT int __cdecl GetCount(void) { return 1; }

TB_EXPORT const char* __cdecl GetString(int n) {
    return (n >= 0 && n < 1) ? k[n] : NULL;
}

TB_EXPORT TInfo __cdecl GetInfo(void) {
    return TbInfo("Disk usage", "1.0",
                  "du <dir> [depth] - offline directory sizes, top-N entries",
                  "TypeBox examples", "GPL-3.0",
                  "https://github.com/shevchukdp/TypeBox");
}

static char g_etRows[4][32];
static int g_etCount = 0;

TB_EXPORT int __cdecl GetCountET(const char* input) {
    int len;
    g_etCount = 0;
    if (!input || !input[0]) return 0;
    len = lstrlenA(input);
    if (len <= 2 && _strnicmp(input, "du", (size_t)len) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "du .", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "du . 1", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "du Plugins 1", sizeof(g_etRows[0]));
    } else if (_strnicmp(input, "du ", 3) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "du .", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "du . 1", sizeof(g_etRows[0]));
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
    if (_strnicmp(line, "du", 2) != 0) return TbNoRun();
    if (line[2] && line[2] != ' ' && line[2] != '\t') return TbNoRun();
    rest = line + 2;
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
