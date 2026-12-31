/* shot.dll - TypeBox full-screen screenshot plugin (ROADMAP-V1 #6 ladder).
 *
 *   shot            - краткая справка:  shot: usage — shot now | shot <region?>
 *   shot now        - скриншот первичного монитора в PNG в папку [Shot] Folder=
 *                     из TypeBox.ini (по умолчанию Shots\ рядом с экзешкой),
 *                     копия в буфер обмена (CF_BITMAP), ответ в консоль:
 *                     shot: saved C:\...\Shots\20261231_103045.png (clipboard)
 *
 * Офлайн-first: сети нет, реестр не трогается, окон не создаётся, пишется
 * только файл в Shots\ и буфер обмена. PNG кодируется через системную
 * gdiplus.dll (встроена в Windows), link -lgdiplus.
 *
 * Headless law: TYPEBOX_HEADLESS=1 -> ничего не делаем (нет скриншота, нет
 * файла, нет буфера обмена), OutputDebugStringA("shot: would run (headless)"),
 * возвращаем TbNoRun().
 *
 * Build (MinGW):
 *   x86_64-w64-mingw32-gcc -std=c11 -O2 -D TB_BUILDING_DLL -I ..\..\include -c shot.c -o shot.o
 *   x86_64-w64-mingw32-gcc -shared -o Plugins\shot.dll shot.o -lgdiplus -lgdi32 -luser32
 *
 * Build (MSVC):
 *   cl /LD /O2 /D TB_BUILDING_DLL /I ..\..\include shot.c /link user32.lib gdi32.lib gdiplus.lib /out:Plugins\shot.dll
 *
 * GPL-3.0 - (c) D. Shevchuk. Part of the TypeBox examples.
 */

#include <windows.h>
#include <gdiplus.h>
#include <stdio.h>
#include <string.h>
#include <time.h>

/* MSVC and MinGW-w64 both place GDI+ types in namespace Gdiplus when
   compiled as C++; keep C compilation (no namespace) for plain C builds. */
#ifdef __cplusplus
using namespace Gdiplus;
using namespace Gdiplus::DllExports;
#endif

#define TB_BUILDING_DLL
#include "typebox_plugin.h"

#define SHOT_OUT 4096

static const char* k[1] = { "shot" };
static char g_out[SHOT_OUT];

/* ---------------- environnement / папка скриншотов ---------------- */

static int shot_headless(void) {
    char buf[8];
    DWORD n = GetEnvironmentVariableA("TYPEBOX_HEADLESS", buf, sizeof(buf));
    return n == 1 && buf[0] == '1';
}

/* Папка из [Shot] Folder= TypeBox.ini; по умолчанию Shots\ рядом с экзешкой.
 * Возвращает путь с завершающим 백слешем. */
static int shot_folder(char* out, int cap) {
    char exe[MAX_PATH];
    char ini[MAX_PATH];
    char* slash;
    DWORD n;

    n = GetModuleFileNameA(NULL, exe, sizeof(exe));
    if (n == 0 || n == sizeof(exe)) return 0;
    slash = strrchr(exe, '\\');
    if (slash)
        *slash = 0;
    else
        exe[0] = 0;
    snprintf(ini, sizeof(ini), "%s\\TypeBox.ini", exe);

    if (GetPrivateProfileStringA("Shot", "Folder", "", out, cap, ini) > 0)
        return 1;
    snprintf(out, cap, "%s\\Shots\\", exe);
    return 1;
}

/* ---------------- захват экрана ---------------- */

static HBITMAP shot_capture_screen(void) {
    HDC hdcScreen = GetDC(NULL);
    HBITMAP hbm = NULL;

    if (!hdcScreen) return NULL;
    {
        int w = GetDeviceCaps(hdcScreen, HORZRES);
        int h = GetDeviceCaps(hdcScreen, VERTRES);
        HDC hdcMem = CreateCompatibleDC(hdcScreen);
        if (hdcMem) {
            hbm = CreateCompatibleBitmap(hdcScreen, w, h);
            if (hbm) {
                HBITMAP old = (HBITMAP)SelectObject(hdcMem, hbm);
                BitBlt(hdcMem, 0, 0, w, h, hdcScreen, 0, 0, SRCCOPY);
                SelectObject(hdcMem, old);
            }
            DeleteDC(hdcMem);
        }
        ReleaseDC(NULL, hdcScreen);
    }
    return hbm;
}

/* ---------------- сохранение PNG через GDI+ ---------------- */

static int shot_encoder_clsid(const WCHAR* mime, CLSID* clsid) {
    UINT n = 0, size = 0;
    ImageCodecInfo* ci;
    int i;
    int found = -1;

    if (GdipGetImageEncodersSize(&n, &size) != Ok || size == 0) return -1;
    ci = (ImageCodecInfo*)HeapAlloc(GetProcessHeap(), 0, size);
    if (!ci) return -1;
    if (GdipGetImageEncoders(n, size, ci) == Ok) {
        for (i = 0; i < (int)n; ++i) {
            if (ci[i].MimeType && lstrcmpW(ci[i].MimeType, mime) == 0) {
                *clsid = ci[i].Clsid;
                found = 0;
                break;
            }
        }
    }
    HeapFree(GetProcessHeap(), 0, ci);
    return found;
}

static int shot_save_png(HBITMAP hbm, const WCHAR* path) {
    GdiplusStartupInput input;
    ULONG_PTR token = 0;
    GpBitmap* bitmap = NULL;
    CLSID clsid;
    int ok = 0;

    ZeroMemory(&input, sizeof(input));
    input.GdiplusVersion = 1;
    if (GdiplusStartup(&token, &input, NULL) != Ok) return 0;
    if (GdipCreateBitmapFromHBITMAP(hbm, NULL, &bitmap) != Ok) goto done;
    if (shot_encoder_clsid(L"image/png", &clsid) != 0) goto done;
    if (GdipSaveImageToFile((GpImage*)(void*)bitmap, path, &clsid, NULL) != Ok) goto done;
    ok = 1;
done:
    if (bitmap) GdipDisposeImage((GpImage*)(void*)bitmap);
    if (token) GdiplusShutdown(token);
    return ok;
}

/* ---------------- буфер обмена ---------------- */

/* Успех -> clipboard забирает владение hbm (DeleteObject не вызывать!). */
static int shot_clipboard(HBITMAP hbm) {
    int ok = 0;
    if (OpenClipboard(NULL)) {
        EmptyClipboard();
        if (SetClipboardData(CF_BITMAP, hbm) != NULL) ok = 1;
        CloseClipboard();
    }
    return ok;
}

/* ---------------- shot now ---------------- */

static char* shot_cmd_now(void) {
    HBITMAP hbm = shot_capture_screen();
    char folderA[MAX_PATH];
    char ts[16];
    char fullA[MAX_PATH];
    WCHAR folderW[MAX_PATH];
    WCHAR fullW[MAX_PATH];
    SYSTEMTIME st;
    const char* sep;

    if (!hbm) {
        lstrcpynA(g_out, "shot: screen capture failed", SHOT_OUT);
        return g_out;
    }
    if (!shot_folder(folderA, sizeof(folderA))) {
        DeleteObject(hbm);
        lstrcpynA(g_out, "shot: shots folder not found", SHOT_OUT);
        return g_out;
    }

    GetLocalTime(&st);
    snprintf(ts, sizeof(ts), "%04u%02u%02u_%02u%02u%02u",
             (unsigned)st.wYear, (unsigned)st.wMonth, (unsigned)st.wDay,
             (unsigned)st.wHour, (unsigned)st.wMinute, (unsigned)st.wSecond);

    sep = (folderA[0] && folderA[strlen(folderA) - 1] != '\\' &&
           folderA[strlen(folderA) - 1] != '/') ? "\\" : "";
    snprintf(fullA, sizeof(fullA), "%s%s%s.png", folderA, sep, ts);

    MultiByteToWideChar(CP_ACP, 0, folderA, -1, folderW, MAX_PATH);
    MultiByteToWideChar(CP_ACP, 0, fullA, -1, fullW, MAX_PATH);

    if (GetFileAttributesW(folderW) == INVALID_FILE_ATTRIBUTES) {
        if (!CreateDirectoryW(folderW, NULL)) {
            DeleteObject(hbm);
            lstrcpynA(g_out, "shot: cannot create shots folder", SHOT_OUT);
            return g_out;
        }
    }

    if (!shot_save_png(hbm, fullW)) {
        DeleteObject(hbm);
        lstrcpynA(g_out, "shot: png save failed", SHOT_OUT);
        return g_out;
    }

    if (!shot_clipboard(hbm)) {
        /* картинка уже сохранена; bitmap освобождаем сами */
        DeleteObject(hbm);
        snprintf(g_out, SHOT_OUT, "shot: saved %s (clipboard busy)", fullA);
        return g_out;
    }
    /* clipboard забрал владение hbm - не DeleteObject! */

    snprintf(g_out, SHOT_OUT, "shot: saved %s (clipboard)", fullA);
    return g_out;
}

/* ---------------- ABI exports ----------------
   All plugin entry points must keep C linkage (no C++ name mangling) so the
   host can resolve them by plain names (GetCount, GetString, RunString, …). */

extern "C" {

TB_EXPORT int __cdecl GetCount(void) { return 1; }

TB_EXPORT const char* __cdecl GetString(int n) {
    return (n >= 0 && n < 1) ? k[n] : NULL;
}

TB_EXPORT TInfo __cdecl GetInfo(void) {
    return TbInfo("Shot", "1.0",
                  "shot now - full-screen screenshot to [Shot] Folder= + clipboard (PNG via gdiplus.dll)",
                  "TypeBox examples", "GPL-3.0",
                  "https://github.com/shevchukdp/TypeBox");
}

static const char* g_etRows[2] = { "shot", "shot now" };

TB_EXPORT int __cdecl GetCountET(const char* line) {
    if (!line) return 0;
    if (_strnicmp(line, "shot", 4) != 0) return 0;
    if (line[4] && line[4] != ' ' && line[4] != '\t') return 0;
    return 2;
}

TB_EXPORT const char* __cdecl GetStringET(int n) {
    return (n >= 0 && n < 2) ? g_etRows[n] : NULL;
}

TB_EXPORT void __cdecl Load(HWND mainWnd) { (void)mainWnd; }
TB_EXPORT void __cdecl Unload(void) { }

TB_EXPORT TExec __cdecl RunString(const char* line) {
    const char* rest;
    if (!line) return TbNoRun();
    while (*line == ' ' || *line == '\t') ++line;
    if (_strnicmp(line, "shot", 4) != 0) return TbNoRun();
    if (line[4] && line[4] != ' ' && line[4] != '\t') return TbNoRun();
    rest = line + 4;
    while (*rest == ' ' || *rest == '\t') ++rest;

    if (shot_headless()) {
        OutputDebugStringA("shot: would run (headless)\n");
        return TbNoRun();
    }

    if (!*rest) {
        /* \x97 = em dash в CP1251/CP1252 (ANSI), строка как в спецификации */
        lstrcpynA(g_out, "shot: usage \x97 shot now | shot <region?>", SHOT_OUT);
        return TbAnswer(g_out, 0, (int)strlen(g_out));
    }
    if (_strnicmp(rest, "now", 3) == 0 &&
        (rest[3] == '\0' || rest[3] == ' ' || rest[3] == '\t')) {
        char* ans = shot_cmd_now();
        if (!ans || !ans[0]) return TbNoRun();
        return TbAnswer(ans, 0, (int)strlen(ans));
    }
    lstrcpynA(g_out, "shot: usage \x97 shot now | shot <region?>", SHOT_OUT);
    return TbAnswer(g_out, 0, (int)strlen(g_out));
}

BOOL WINAPI DllMain(HINSTANCE h, DWORD reason, void* unused) {
    (void)unused; (void)h;
    if (reason == DLL_PROCESS_ATTACH) DisableThreadLibraryCalls(h);
    return TRUE;
}

} /* extern "C" */
