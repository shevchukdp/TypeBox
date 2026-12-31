/* color.dll - TypeBox screen color picker (v0.50.0 Track A, ROADMAP-V1).
 *
 *   color        - цвет пикселя под курсором мыши (#RRGGBB + RGB в X,Y)
 *   color #RRGGBB - чипс/превью цвета: color #RRGGBB: RGB(R,G,B)
 *
 * Offline-first: GetCursorPos + GetDC(NULL) + GetPixel, никакой сети,
 * реестра и окон. Под TYPEBOX_HEADLESS=1 не берёт пиксель с экрана, не
 * трогает буфер обмена, только пишет "color: would run (headless)" в stderr
 * и возвращает TbNoRun().
 *
 * Build (MinGW, из examples/plugin_color\):
 *   x86_64-w64-mingw32-gcc -std=c11 -DUNICODE -D_UNICODE -O2
 *     -D TB_BUILDING_DLL -I ..\..\include -c color.c -o color.o
 *   x86_64-w64-mingw32-gcc -shared -o Plugins\color.dll color.o -lgdi32 -luser32
 * Build (MSVC, из examples/plugin_color\):
 *   cl /LD /O2 /D TB_BUILDING_DLL /I ..\..\include color.c
 *     /link user32.lib gdi32.lib /out:Plugins\color.dll
 *
 * GPL-3.0 - (c) D. Shevchuk. Part of the TypeBox examples.
 */
#include <windows.h>
#include <stdio.h>
#include <string.h>

#define TB_BUILDING_DLL
#include "typebox_plugin.h"

#define COLOR_OUT 512

static const char* k[1] = { "color" };
static char g_out[COLOR_OUT];

static int is_hex_char(char c) {
    return (c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') ||
           (c >= 'A' && c <= 'F');
}

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    return c - 'A' + 10;
}

/* color (без аргументов) - пиксель под текущим положением курсора. */
static char* pick_pixel(void) {
    POINT pt;
    HDC hdc;
    COLORREF cr;
    int r, g, b;

    if (GetCursorPos(&pt)) {
        hdc = GetDC(NULL);
        if (hdc) {
            cr = GetPixel(hdc, pt.x, pt.y);
            ReleaseDC(NULL, hdc);
            if (cr != CLR_INVALID) {
                r = GetRValue(cr);
                g = GetGValue(cr);
                b = GetBValue(cr);
                snprintf(g_out, COLOR_OUT,
                         "color: #%02X%02X%02X (%d,%d,%d) at %d,%d",
                         r, g, b, r, g, b, (int)pt.x, (int)pt.y);
                return g_out;
            }
        }
    }
    snprintf(g_out, COLOR_OUT, "color: cannot read pixel under cursor");
    return g_out;
}

/* color <hex> - чипс цвета. Принимает #RRGGBB или RRGGBB. */
static char* show_hex(const char* hex) {
    const char* p = hex;
    int r, g, b;

    if (p[0] == '#') ++p;
    if (strlen(p) != 6 ||
        !is_hex_char(p[0]) || !is_hex_char(p[1]) ||
        !is_hex_char(p[2]) || !is_hex_char(p[3]) ||
        !is_hex_char(p[4]) || !is_hex_char(p[5])) {
        snprintf(g_out, COLOR_OUT, "color: usage: color | color #RRGGBB");
        return g_out;
    }
    r = hex_val(p[0]) * 16 + hex_val(p[1]);
    g = hex_val(p[2]) * 16 + hex_val(p[3]);
    b = hex_val(p[4]) * 16 + hex_val(p[5]);
    snprintf(g_out, COLOR_OUT, "color #%02X%02X%02X: RGB(%d,%d,%d)",
             r, g, b, r, g, b);
    return g_out;
}

static char* dispatch(const char* rest) {
    while (*rest == ' ' || *rest == '\t') ++rest;
    if (!rest[0]) return pick_pixel();
    return show_hex(rest);
}

/* ------------------------------- ABI exports ------------------------------ */

TB_EXPORT int __cdecl GetCount(void) { return 1; }

TB_EXPORT const char* __cdecl GetString(int n) {
    return (n >= 0 && n < 1) ? k[n] : NULL;
}

TB_EXPORT TInfo __cdecl GetInfo(void) {
    return TbInfo("Color picker", "1.0",
                  "color | color #RRGGBB - screen color from cursor / hex chip",
                  "TypeBox examples", "GPL-3.0",
                  "https://github.com/shevchukdp/TypeBox");
}

static char g_etRows[2][32];
static int g_etCount = 0;

TB_EXPORT int __cdecl GetCountET(const char* input) {
    int len;
    g_etCount = 0;
    if (!input || !input[0]) return 0;
    len = lstrlenA(input);
    if (len <= 5 && _strnicmp(input, "color", (size_t)len) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "color", sizeof(g_etRows[0]));
        lstrcpynA(g_etRows[g_etCount++], "color #RRGGBB", sizeof(g_etRows[0]));
    } else if (_strnicmp(input, "color ", 6) == 0) {
        lstrcpynA(g_etRows[g_etCount++], "color #RRGGBB", sizeof(g_etRows[0]));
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
    char headless[8];
    DWORD hn;
    if (!line) return TbNoRun();
    while (*line == ' ' || *line == '\t') ++line;
    if (_strnicmp(line, "color", 5) != 0) return TbNoRun();
    if (line[5] && line[5] != ' ' && line[5] != '\t') return TbNoRun();
    hn = GetEnvironmentVariableA("TYPEBOX_HEADLESS", headless, sizeof(headless));
    if (hn == 1 && headless[0] == '1') {
        fprintf(stderr, "color: would run (headless)\n");
        return TbNoRun();
    }
    rest = line + 5;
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
