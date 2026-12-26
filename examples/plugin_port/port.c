/* port.dll - TypeBox TCP/UDP owning PID lookup + guarded kill (v0.44.0 wave 5, ROADMAP-V1 #6).
 *
 *   port              -> list bound TCP listeners + UDP endpoints (port/proto/PID)
 *   port <N>          -> owning PID(s) for local port N (TCP listeners + UDP endpoints)
 *   port kill <N>     -> two-strike confirm, then kill owning PID(s)
 *   port cancel       -> clear pending confirmation
 *
 * SAFETY CONTRACT: with TYPEBOX_HEADLESS=1 (or [UI] Headless=1) kill never
 * calls OpenProcess/TerminateProcess; it answers
 * "port: [headless] would kill pid=... on port N". [Port] Confirm=1 defaults
 * to two presses within WarnSec=60 seconds. Offline: only iphlpapi table
 * queries, no sockets/packets/network.
 *
 * GPL-3.0 - (c) D. Shevchuk. Part of the TypeBox examples, continues
 * TypeAndRun by Evgeniy Galantsev (https://github.com/galancev/typeandrun).
 */
#include <windows.h>
#include <iphlpapi.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define TB_BUILDING_DLL
#include "typebox_plugin.h"

#define PORT_OUT 2000
#define PORT_MAX_ROWS 256
#define PORT_SHOW 12

static const char* k[1] = { "port" };
static char g_out[PORT_OUT];

typedef struct {
    unsigned short port;
    char proto;          /* 'T' or 'U' */
    DWORD pid;
} PortRow;

static PortRow g_rows[PORT_MAX_ROWS];
static int g_rowCount = 0;
static int g_totalCount = 0;
static DWORD g_killPids[PORT_MAX_ROWS];
static int g_killCount = 0;

static HWND g_mainWnd = NULL;
static int g_headless = 0;
static int g_confirm = 1;
static int g_warnSec = 60;
static int g_pending = 0;
static int g_pendingPort = 0;
static ULONGLONG g_pendingTick = 0;

static void loadConfig(void) {
    wchar_t exe[MAX_PATH] = {}, ini[MAX_PATH] = {}, hb[8];
    if (!GetModuleFileNameW(NULL, exe, MAX_PATH)) return;
    {
        wchar_t* bs = wcsrchr(exe, L'\\');
        if (bs) { bs[1] = 0; } else { exe[0] = 0; }
    }
    wsprintfW(ini, L"%sTypeBox.ini", exe);
    g_confirm = GetPrivateProfileIntW(L"Port", L"Confirm", 1, ini);
    g_warnSec = GetPrivateProfileIntW(L"Port", L"WarnSec", 60, ini);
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

static unsigned short portFromDword(DWORD dw) {
    unsigned short p = (unsigned short)(dw & 0xFFFFu);
    return (unsigned short)(((p & 0xFFu) << 8) | ((p >> 8) & 0xFFu));
}

static const char* protoName(char proto) {
    return proto == 'T' ? "TCP" : "UDP";
}

static void resetRows(void) {
    g_rowCount = 0;
    g_totalCount = 0;
    g_killCount = 0;
}

static void addRow(unsigned short port, char proto, DWORD pid, unsigned short filterPort) {
    int i;
    if (port == 0) return;
    if (filterPort && port != filterPort) return;
    for (i = 0; i < g_rowCount; ++i) {
        if (g_rows[i].port == port && g_rows[i].proto == proto && g_rows[i].pid == pid)
            return;
    }
    g_totalCount += 1;
    if (g_rowCount < PORT_MAX_ROWS) {
        g_rows[g_rowCount].port = port;
        g_rows[g_rowCount].proto = proto;
        g_rows[g_rowCount].pid = pid;
        g_rowCount += 1;
    }
}

static PVOID queryTable(int tcp, DWORD* sizeOut) {
    DWORD size = 0, err;
    PVOID buf = NULL;
    int tries;
    for (tries = 0; tries < 4; ++tries) {
        err = tcp ? GetExtendedTcpTable(NULL, &size, FALSE, AF_INET,
                                        TCP_TABLE_OWNER_PID_LISTENER, 0)
                  : GetExtendedUdpTable(NULL, &size, FALSE, AF_INET,
                                        UDP_TABLE_OWNER_PID, 0);
        if (err == ERROR_SUCCESS && size == 0) return NULL;
        if (err != ERROR_INSUFFICIENT_BUFFER && err != ERROR_SUCCESS) return NULL;
        if (size == 0) return NULL;
        buf = malloc(size);
        if (!buf) return NULL;
        err = tcp ? GetExtendedTcpTable(buf, &size, FALSE, AF_INET,
                                        TCP_TABLE_OWNER_PID_LISTENER, 0)
                  : GetExtendedUdpTable(buf, &size, FALSE, AF_INET,
                                        UDP_TABLE_OWNER_PID, 0);
        if (err == ERROR_SUCCESS) {
            *sizeOut = size;
            return buf;
        }
        free(buf);
        buf = NULL;
        if (err != ERROR_INSUFFICIENT_BUFFER) return NULL;
    }
    return NULL;
}

static void scanTables(unsigned short filterPort) {
    DWORD size = 0;
    PVOID buf;
    DWORD i;

    resetRows();
    buf = queryTable(1, &size);
    if (buf) {
        MIB_TCPTABLE_OWNER_PID* t = (MIB_TCPTABLE_OWNER_PID*)buf;
        for (i = 0; i < t->dwNumEntries; ++i) {
            MIB_TCPROW_OWNER_PID* r = &t->table[i];
            addRow(portFromDword(r->dwLocalPort), 'T', r->dwOwningPid, filterPort);
        }
        free(buf);
    }
    size = 0;
    buf = queryTable(0, &size);
    if (buf) {
        MIB_UDPTABLE_OWNER_PID* u = (MIB_UDPTABLE_OWNER_PID*)buf;
        for (i = 0; i < u->dwNumEntries; ++i) {
            MIB_UDPROW_OWNER_PID* r = &u->table[i];
            addRow(portFromDword(r->dwLocalPort), 'U', r->dwOwningPid, filterPort);
        }
        free(buf);
    }
    /* deterministic display: port, then TCP before UDP, then pid */
    for (i = 1; i < (DWORD)g_rowCount; ++i) {
        PortRow key = g_rows[i];
        int j = (int)i - 1;
        while (j >= 0 &&
               (g_rows[j].port > key.port ||
                (g_rows[j].port == key.port &&
                 (g_rows[j].proto > key.proto ||
                  (g_rows[j].proto == key.proto && g_rows[j].pid > key.pid))))) {
            g_rows[j + 1] = g_rows[j];
            --j;
        }
        g_rows[j + 1] = key;
    }
}

static void collectKillPids(void) {
    int i, j;
    g_killCount = 0;
    for (i = 0; i < g_rowCount; ++i) {
        DWORD pid = g_rows[i].pid;
        int seen = 0;
        if (pid == 0) continue;
        for (j = 0; j < g_killCount; ++j)
            if (g_killPids[j] == pid) { seen = 1; break; }
        if (!seen && g_killCount < PORT_MAX_ROWS)
            g_killPids[g_killCount++] = pid;
    }
}

static char* listPorts(void) {
    int i;
    int show = g_rowCount < PORT_SHOW ? g_rowCount : PORT_SHOW;
    int pos;
    if (g_totalCount == 0) {
        lstrcpynA(g_out, "port: no listening sockets", PORT_OUT);
        return g_out;
    }
    snprintf(g_out, PORT_OUT, "port: %d socket(s): ", g_totalCount);
    pos = (int)strlen(g_out);
    for (i = 0; i < show; ++i) {
        if (i && pos < PORT_OUT - 6) {
            g_out[pos++] = ','; g_out[pos++] = ' '; g_out[pos] = 0;
        }
        if (pos < PORT_OUT - 24) {
            snprintf(g_out + pos, PORT_OUT - pos, "%s %u pid=%u",
                     protoName(g_rows[i].proto),
                     (unsigned)g_rows[i].port, (unsigned)g_rows[i].pid);
            pos = (int)strlen(g_out);
        }
    }
    if (g_totalCount > show && pos < PORT_OUT - 24) {
        snprintf(g_out + pos, PORT_OUT - pos, " (+%d more)", g_totalCount - show);
    }
    return g_out;
}

static char* lookupPort(unsigned short port) {
    int i, pos;
    scanTables(port);
    if (g_rowCount == 0) {
        snprintf(g_out, PORT_OUT, "port: no listener on port %u", (unsigned)port);
        return g_out;
    }
    snprintf(g_out, PORT_OUT, "port: %u ", (unsigned)port);
    pos = (int)strlen(g_out);
    for (i = 0; i < g_rowCount; ++i) {
        if (i && pos < PORT_OUT - 6) {
            g_out[pos++] = ','; g_out[pos++] = ' '; g_out[pos] = 0;
        }
        if (pos < PORT_OUT - 24) {
            snprintf(g_out + pos, PORT_OUT - pos, "%s pid=%u",
                     protoName(g_rows[i].proto),
                     (unsigned)g_rows[i].pid);
            pos = (int)strlen(g_out);
        }
    }
    return g_out;
}

static void usage(void) {
    lstrcpynA(g_out, "port: usage: port [N|kill N|cancel]", PORT_OUT);
}

static int parsePort(const char* s, unsigned short* out) {
    int v = 0;
    int i = 0;
    if (!s || !s[0]) return 0;
    for (i = 0; s[i]; ++i) {
        if (s[i] < '0' || s[i] > '9') return 0;
        v = v * 10 + (s[i] - '0');
        if (v > 65535) return 0;
    }
    if (v < 1 || v > 65535) return 0;
    *out = (unsigned short)v;
    return 1;
}

static char* killPort(unsigned short port) {
    int i, pos;
    if (g_confirm) {
        ULONGLONG now = GetTickCount64();
        int fresh = !(g_pending && g_pendingPort == (int)port &&
                      now - g_pendingTick < (ULONGLONG)g_warnSec * 1000ULL);
        if (fresh) {
            g_pending = 1;
            g_pendingPort = (int)port;
            g_pendingTick = now;
            snprintf(g_out, PORT_OUT,
                     "port: press again within %d s: port kill %u",
                     g_warnSec, (unsigned)port);
            return g_out;
        }
    }
    g_pending = 0;
    scanTables(port);
    collectKillPids();
    if (g_killCount == 0) {
        snprintf(g_out, PORT_OUT, "port: no listener on port %u", (unsigned)port);
        return g_out;
    }
    if (g_headless) {
        snprintf(g_out, PORT_OUT, "port: [headless] would kill ");
        pos = (int)strlen(g_out);
        for (i = 0; i < g_killCount; ++i) {
            if (i && pos < PORT_OUT - 6) {
                g_out[pos++] = ','; g_out[pos++] = ' '; g_out[pos] = 0;
            }
            if (pos < PORT_OUT - 24) {
                snprintf(g_out + pos, PORT_OUT - pos, "pid=%u",
                         (unsigned)g_killPids[i]);
                pos = (int)strlen(g_out);
            }
        }
        if (pos < PORT_OUT - 32) {
            snprintf(g_out + pos, PORT_OUT - pos, " on port %u", (unsigned)port);
        }
        return g_out;
    }
    snprintf(g_out, PORT_OUT, "port: kill");
    pos = (int)strlen(g_out);
    for (i = 0; i < g_killCount; ++i) {
        DWORD pid = g_killPids[i];
        HANDLE hp = OpenProcess(PROCESS_TERMINATE, FALSE, pid);
        int ok = 0;
        DWORD err = 0;
        if (hp) {
            ok = TerminateProcess(hp, 0) ? 1 : 0;
            if (!ok) err = GetLastError();
            CloseHandle(hp);
        } else {
            err = GetLastError();
        }
        if (pos < PORT_OUT - 48) {
            if (ok) {
                snprintf(g_out + pos, PORT_OUT - pos,
                         (i ? ", pid=%u ok" : " pid=%u ok"), (unsigned)pid);
            } else {
                snprintf(g_out + pos, PORT_OUT - pos,
                         (i ? ", pid=%u failed (error=%u)" : " pid=%u failed (error=%u)"),
                         (unsigned)pid, (unsigned)err);
            }
            pos = (int)strlen(g_out);
        }
    }
    return g_out;
}

static char* dispatch(const char* rest) {
    char work[256];
    char* tok[4];
    int nt = 0;
    char* p;
    unsigned short port = 0;

    if (!rest || !rest[0]) {
        scanTables(0);
        return listPorts();
    }
    lstrcpynA(work, rest, sizeof(work));
    p = work;
    while (*p && nt < 4) {
        while (*p == ' ' || *p == '\t') ++p;
        if (!*p) break;
        tok[nt++] = p;
        while (*p && *p != ' ' && *p != '\t') ++p;
        if (*p) *p++ = 0;
    }
    if (nt == 0) {
        scanTables(0);
        return listPorts();
    }
    if (_stricmp(tok[0], "kill") == 0) {
        if (nt < 2 || !tok[1] || !tok[1][0]) {
            usage();
            return g_out;
        }
        if (!parsePort(tok[1], &port)) {
            lstrcpynA(g_out, "port: port must be 1-65535", PORT_OUT);
            return g_out;
        }
        return killPort(port);
    }
    if (_stricmp(tok[0], "cancel") == 0) {
        g_pending = 0;
        lstrcpynA(g_out, "port: confirmation cleared - nothing was killed", PORT_OUT);
        return g_out;
    }
    if (!parsePort(tok[0], &port)) {
        lstrcpynA(g_out, "port: port must be 1-65535", PORT_OUT);
        return g_out;
    }
    return lookupPort(port);
}

TB_EXPORT int __cdecl GetCount(void) { return 1; }

TB_EXPORT const char* __cdecl GetString(int n) {
    return (n >= 0 && n < 1) ? k[n] : NULL;
}

TB_EXPORT TInfo __cdecl GetInfo(void) {
    return TbInfo("Port viewer", "1.0",
                  "port [N|kill N|cancel] - TCP/UDP owning PID lookup, guarded kill",
                  "TypeBox examples", "GPL-3.0",
                  "https://github.com/shevchukdp/TypeBox");
}

static char g_etRows[3][32];
static int g_etCount = 0;

TB_EXPORT int __cdecl GetCountET(const char* input) {
    int len;
    g_etCount = 0;
    if (!input || !input[0]) return 0;
    len = lstrlenA(input);
    if (len <= 4 && _strnicmp(input, "port", (size_t)len) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "port 80", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "port kill 80", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "port cancel", sizeof(g_etRows[0]));
    } else if (_strnicmp(input, "port ", 5) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "port 80", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "port kill 80", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "port cancel", sizeof(g_etRows[0]));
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
    if (_strnicmp(line, "port", 4) != 0) return TbNoRun();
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
