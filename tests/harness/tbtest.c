/*
 * tbtest.c - TypeBox test harness (one command per process run).
 *
 * Restored 2026-12-21 from the surviving tbtest.exe behavioral reference
 * (branch handoff-artifacts-2026-12-21, sha256 in MANIFEST.md) after the
 * 2026-11-29 workspace wipe; contracts in docs/HANDOFF-2026-12-21.md S3 and
 * tests/README.md. It NEVER launches a real program and never touches a
 * window it did not find by class - every probe is a posted/sent message or
 * a read-only window query against a running TypeBox.
 *
 * Build (same toolchains as the host):
 *   MinGW-w64:  x86_64-w64-mingw32-gcc -O2 -o tbtest.exe tbtest.c -luser32 -lole32 -loleaut32
 *   MSVC:       cl /O2 /Fe:tbtest.exe tbtest.c user32.lib ole32.lib oleaut32.lib
 *
 * Usage: tbtest <command> [args...]   (exit code = 0 ok, >0 harness error)
 *
 * Commands (argv[1]) - the S3 contract set + the probes they ride on:
 *   visible                     IsWindowVisible(TypeBoxMain)          -> visible=%d
 *   hotkey                      WM_HOTKEY(kHotkeyId=666)              -> posted
 *   killlast                    WM_KEYDOWN VK_RETURN lParam=4 to the
 *                               main EDIT (headless: lParam claims Shift)
 *                                                               -> posted_shift_enter
 *   setfg <pid>                 SetForegroundWindow of a visible
 *                               window owned by <pid>                 -> setfg=%d / setfg=-1
 *   settings                    is TypeBoxSettings open?               -> settings=%d
 *   ctx                         WM_CONTEXTMENU at the window center   -> ctx=posted
 *   ddmove <row>                WM_MOUSEMOVE to a TypeBoxDropDown row -> ddmoved
 *   dd                          dropdown window state                  -> dd=none / dd=vis=%d|%s
 *   dropfiles                   WM_APP+33: in-process HDROP via WM_DROPFILES -> dropped
 *   dragself                    WM_APP+34: CF_HDROP/CF_UNICODETEXT proof    -> dragself
 *   dragrow <row>               LDOWN+MOVE+MOVE+UP on a dd row         -> dragrow
 *   ddrows                      WM_APP+35: dump live dd rows           -> ddrows
 *   dragmove <row>              LDOWN+MOVE+MOVE (drag threshold)       -> dragmove
 *   clickrow <row>              LDOWN+UP on a dd row                   -> clickrow
 *   obstate                     WM_APP+36 wp=0: onboarding state       -> obstate
 *   obconfetti                  WM_APP+36 wp=1: confetti self-test     -> obconfetti
 *   setsearch [query]           WM_APP+37 opens Settings, then
 *                               WM_COPYDATA dwData=38 carries the query -> setsearch
 *   followlog                   WM_APP+39: follow-focus verdict        -> followlog
 *   dwmtint                     WM_APP+40: DWM tint verdict            -> dwmtint
 *   hygiene <path>              WM_COPYDATA dwData=39: hygiene verdict -> hygiene
 *   hygienerlo <prefix>         same, payload gets U+202E"gpj.exe" appended
 *                                                               -> hygienerlo
 *   trustedit [roots]           WM_COPYDATA dwData=41: Settings
 *                               Trusted edit <- roots (';' separated) -> trustedit
 *   trustlamp                   WM_APP+41: trust lamp state            -> trustlamp
 *   dangercheck                 WM_APP+42: danger list verdicts        -> dangercheck
 *   setmain <text>              WM_SETTEXT(+caret end) on the main EDIT, UTF-8
 *                                                               -> mainset r=%ld
 *   setmainhex <hex>            same, UTF-16LE code units as hex pairs
 *                               ("4800" = 'H'); max 510 units   -> mainsethex r=%ld
 *   mainhome                    EM_SETSEL(0,0) - caret to start  -> home
 *   maintext                    WM_GETTEXT -> UTF-8             -> maintext=[%s] r=%ld gle=%lu
 *   mainkey <vk> [ctrl]         WM_KEYDOWN/UP <vk> (with a VK_CONTROL
 *                               down/up pair when [ctrl])        -> keyed
 *   okclick                     BM_CLICK the "OK" button of TypeBoxSettings -> okclicked=%d
 *   settextid <id> <text>       WM_SETTEXT on the Settings child
 *                               with control id <id>, UTF-8    -> set_id / id_not_found
 *   clickid <id>                BM_CLICK the Settings child with GWLP_ID <id> -> clicked=<id> r=<lresult>
 *   gettextid <id>              WM_GETTEXT UTF-8 from Settings child with GWLP_ID <id> -> textid=[%s] r=%ld
 *   btninfo <id>                v0.57 Settings button rect + hit-test (ChildWindowFromPointEx)
 *                               + visibility/tabstop -> btninfo id=%d rect=... hitid=%d ... vis=%d tab=%d
 *   setcheck <id> <0|1>         BM_SETCHECK on Settings checkbox with GWLP_ID <id> -> setcheck ...
 *   getcheck <id>               BM_GETCHECK on Settings checkbox with GWLP_ID <id> -> check id=%d state=%ld
 *   editctx                     WM_CONTEXTMENU sent to the main EDIT (not the frame) -> editctx ...
 *   ctxid <id>                  WM_COMMAND <id> to the main window (context-menu dispatch probe)
 *                               -> ctxid id=%d ok=%ld r=%ld
 *   dpichg <dpi>                WM_APP+31: pretend a DPI change        -> dpichg %d applied
 *   fontinfo                    WM_APP+32: font metrics log line   -> fontinfo logged
 *   uia [dd]                    v0.48: UIA client dump - root Name/ct +
 *                               per-row name/sel/ct/pat. Headless: the
 *                               host has no provider, so the dump shows
 *                               the DEFAULT window provider (Name = the
 *                               window title) - that contrast is the law.
 *   uainvoke <row>              v0.48: Invoke pattern on the row - RUNS
 *                               it (Enter path). Manual desktop probe
 *                               only; a suite that invoked an alias row
 *                               would break the zero-new-PID law.
 *   uiselect <row>              v0.48: SelectionItem Select on the row
 *                               (moves the highlight, runs nothing)
 *   uia43 <row>                 v0.48: post WM_APP+43 (the provider's
 *                               Invoke path) directly - the headless
 *                               'would run row N' refusal law
 *   rect <class>                window geometry by class name    -> rect %dx%d at %d,%d vis=%d / none
 *
 * Wide payloads ride WM_COPYDATA (dwData 38/39/41): a raw LPARAM pointer from
 * another process is NEVER dereferenced by the host, only COPYDATA is. ANSI
 * argv cannot carry U+202E, hence hygienerlo appends it inside the harness.
 * setmain/setmainhex/settextid/rect take UTF-8 argv; hygiene/hygienerlo/
 * trustedit/setsearch take the ANSI code page (CP_ACP) like the host console.
 */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>
/* v0.48: UIA client (screen-reader read-through). initguid.h MUST come
 * first - it emits the CLSID_CUIAutomation / IID data the dump below
 * references (MSVC + MinGW alike). oleauto.h brings the VARIANT/BSTR
 * helpers; tbtest links ole32+oleaut32 for CoCreateInstance /
 * SysFreeString / VariantClear. uiautomationclient.h is the frozen
 * client-side SDK header. */
#include <initguid.h>
#include <oleauto.h>
#include <uiautomationclient.h>

#define WM_HOTKEY_MSG 0x0312
#define KHotkeyId     666   /* same lineage as TypeAndRun HotKeyId=666 */

static int g_quiet = 0;

/* Mirrors the reference: TB_QUIET=1 silences the pad helpers; when the suite
 * forgot TYPEBOX_HEADLESS=1 the harness sets it for its own environment so a
 * stray probe can never be mistaken for a real-desktop run. */
static void PluginInjectGuard(void) {
    const char* q = getenv("TB_QUIET");
    g_quiet = (q && q[0] == '1') ? 1 : 0;
    const char* h = getenv("TYPEBOX_HEADLESS");
    if (!h || h[0] != '1') _putenv("TYPEBOX_HEADLESS=1");
}

static HWND MainWnd(void) { return FindWindowW(L"TypeBoxMain", NULL); }
static HWND SetWnd(void) { return FindWindowW(L"TypeBoxSettings", NULL); }

static HWND g_mainEditFound = NULL;
static BOOL CALLBACK MainEditCb(HWND c, LPARAM lp) {
    (void)lp;
    wchar_t cls[32] = {0};
    GetClassNameW(c, cls, 31);
    if (_wcsicmp(cls, L"EDIT") == 0) { g_mainEditFound = c; return FALSE; }
    return TRUE;
}
static HWND MainEdit(void) {
    HWND m = MainWnd();
    if (!m) return NULL;
    g_mainEditFound = NULL;
    EnumChildWindows(m, MainEditCb, 0);
    return g_mainEditFound;
}

/* ---- okclick / settextid helpers ---- */
static wchar_t g_wantW[64];
static int g_found = 0;
static BOOL CALLBACK ClickCb(HWND c, LPARAM lp) {
    (void)lp;
    wchar_t cls[64] = {0}, txt[64] = {0};
    GetClassNameW(c, cls, 63);
    GetWindowTextW(c, txt, 63);
    if (_wcsicmp(cls, L"BUTTON") == 0 && wcscmp(txt, g_wantW) == 0) {
        SendMessageW(c, 0x00F5 /* BM_CLICK */, 0, 0);
        g_found = 1;
        return FALSE;
    }
    return TRUE;
}

static HWND g_idFound = NULL;
static BOOL CALLBACK IdChildCb(HWND c, LPARAM lp) {
    if ((int)GetWindowLongPtrW(c, GWL_ID) == (int)lp) { g_idFound = c; return FALSE; }
    return TRUE;
}

/* ---- COPYDATA plumbing (x64 COPYDATASTRUCT: 8+8+8) ---- */
static LONG_PTR SendCopy(HWND target, DWORD_PTR tag, const wchar_t* w) {
    COPYDATASTRUCT cds;
    cds.dwData = tag;
    cds.cbData = (DWORD_PTR)((w ? (int)lstrlenW(w) : 0) + 1) * sizeof(wchar_t);
    cds.lpData = (LPVOID)w;
    return SendMessageW(target, WM_COPYDATA, 0, (LPARAM)&cds);
}

/* CP_ACP wide conversion of argv[2] into buf (cch wchar cap incl. NUL). */
static void ArgWideA(const char* s, wchar_t* buf, int cch) {
    MultiByteToWideChar(0, 0, s, -1, buf, cch);
    buf[cch - 1] = 0;
}
/* CP_UTF8 wide conversion of argv[2]. */
static void ArgWideU8(const char* s, wchar_t* buf, int cch) {
    MultiByteToWideChar(65001, 0, s, -1, buf, cch);
    buf[cch - 1] = 0;
}

/* ---- v0.48 UIA client helpers (uia / uainvoke / uiselect) -----------------
 * tbtest is its own process: it creates a fresh CUIAutomation, binds
 * ElementFromHandle on the target window and reads the host's provider.
 * Headless boxes never answer WM_GETOBJECT (the 3.1 law), so the dump then
 * shows the DEFAULT window provider (Name = the window title) - that
 * contrast is the dormancy assert. Output is line-oriented and ASCII except
 * for row names (UTF-8), so suites can parse it with -match. */
static int UiaDump(HWND target) {
    CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    IUIAutomation* au = NULL;
    HRESULT hr = CoCreateInstance(&CLSID_CUIAutomation, NULL, CLSCTX_INPROC_SERVER,
                                  &IID_IUIAutomation, (void**)&au);
    if (FAILED(hr) || !au) { printf("uia nocom hr=%ld\n", (long)hr); return 10; }
    IUIAutomationElement* root = NULL;
    hr = au->lpVtbl->ElementFromHandle(au, target, &root);
    if (FAILED(hr) || !root) { printf("uia noelement hr=%ld\n", (long)hr);
        au->lpVtbl->Release(au); return 11; }
    BSTR name = NULL;
    root->lpVtbl->get_CurrentName(root, &name);
    VARIANT vct; VariantInit(&vct);
    root->lpVtbl->GetCurrentPropertyValue(root, UIA_ControlTypePropertyId, &vct);
    IUIAutomationCondition* cond = NULL;
    au->lpVtbl->CreateTrueCondition(au, &cond);
    IUIAutomationElementArray* kids = NULL;
    int n = 0;
    if (cond) hr = root->lpVtbl->FindAll(root, TreeScope_Children, cond, &kids);
    if (SUCCEEDED(hr) && kids) kids->lpVtbl->get_Length(kids, &n);
    char a[512] = {0};
    if (name) { WideCharToMultiByte(65001, 0, name, -1, a, 511, NULL, NULL); SysFreeString(name); }
    printf("uia root=[%s] ct=%ld children=%d\n", a, vct.lVal == 0 ? 0 : (long)vct.lVal, n);
    VariantClear(&vct);
    int i;                                   /* C89-safe: CI compiles this as C */
    for (i = 0; i < n; ++i) {
        IUIAutomationElement* el = NULL;
        if (!kids || FAILED(kids->lpVtbl->GetElement(kids, i, &el)) || !el) continue;
        name = NULL;
        el->lpVtbl->get_CurrentName(el, &name);
        VARIANT vsel; VariantInit(&vsel);
        el->lpVtbl->GetCurrentPropertyValue(el, UIA_SelectionItemIsSelectedPropertyId, &vsel);
        VARIANT vct2; VariantInit(&vct2);
        el->lpVtbl->GetCurrentPropertyValue(el, UIA_ControlTypePropertyId, &vct2);
        IUnknown* pat = NULL;
        el->lpVtbl->GetCurrentPattern(el, UIA_InvokePatternId, &pat);
        char b[512] = {0};
        if (name) { WideCharToMultiByte(65001, 0, name, -1, b, 511, NULL, NULL); SysFreeString(name); }
        printf("uia row %d=[%s] sel=%d ct=%ld pat=%d\n", i, b,
               vsel.vt == VT_BOOL ? (vsel.boolVal ? 1 : 0) : -1,
               vct2.lVal == 0 ? 0 : (long)vct2.lVal, pat ? 1 : 0);
        if (pat) pat->lpVtbl->Release(pat);
        VariantClear(&vsel); VariantClear(&vct2);
        el->lpVtbl->Release(el);
    }
    if (kids) kids->lpVtbl->Release(kids);
    if (cond) cond->lpVtbl->Release(cond);
    root->lpVtbl->Release(root);
    au->lpVtbl->Release(au);
    CoUninitialize();
    return 0;
}

static int UiaActRow(HWND target, int row, int invoke) {
    CoInitializeEx(NULL, COINIT_APARTMENTTHREADED);
    IUIAutomation* au = NULL;
    if (FAILED(CoCreateInstance(&CLSID_CUIAutomation, NULL, CLSCTX_INPROC_SERVER,
                                &IID_IUIAutomation, (void**)&au)) || !au) {
        printf("uia nocom\n"); return 10;
    }
    IUIAutomationElement* root = NULL;
    au->lpVtbl->ElementFromHandle(au, target, &root);
    IUIAutomationCondition* cond = NULL;
    au->lpVtbl->CreateTrueCondition(au, &cond);
    IUIAutomationElementArray* kids = NULL;
    if (root && cond) root->lpVtbl->FindAll(root, TreeScope_Children, cond, &kids);
    int n = 0;
    if (kids) kids->lpVtbl->get_Length(kids, &n);
    HRESULT hr = E_FAIL;
    HRESULT phr = E_FAIL;   // v0.48: pattern-fetch hr, printed separately -
                            // E_FAIL here means the pattern pointer never came
                            // back (walk/marshal fault), distinct from a Select
                            // that failed on its own.
    if (kids && row >= 0 && row < n) {
        IUIAutomationElement* el = NULL;
        if (SUCCEEDED(kids->lpVtbl->GetElement(kids, row, &el)) && el) {
            if (invoke) {
                IInvokeProvider* ip = NULL;
                IUnknown* unk = NULL;
                phr = el->lpVtbl->GetCurrentPattern(el, UIA_InvokePatternId, &unk);
                if (SUCCEEDED(phr) && unk) { ip = (IInvokeProvider*)unk; hr = ip->lpVtbl->Invoke(ip); unk->lpVtbl->Release(unk); }
            } else {
                ISelectionItemProvider* si = NULL;
                IUnknown* unk = NULL;
                phr = el->lpVtbl->GetCurrentPattern(el, UIA_SelectionItemPatternId, &unk);
                if (SUCCEEDED(phr) && unk) { si = (ISelectionItemProvider*)unk; hr = si->lpVtbl->Select(si); unk->lpVtbl->Release(unk); }
            }
            el->lpVtbl->Release(el);
        }
    }
    printf("uia act=%s row=%d phr=%ld hr=%ld n=%d\n", invoke ? "invoke" : "select",
           row, (long)phr, (long)hr, n);
    if (kids) kids->lpVtbl->Release(kids);
    if (cond) cond->lpVtbl->Release(cond);
    if (root) root->lpVtbl->Release(root);
    au->lpVtbl->Release(au);
    CoUninitialize();
    return SUCCEEDED(hr) ? 0 : 12;
}

int main(int argc, char** argv) {
    /* per-monitor DPI awareness like the host, else system DPI aware */
    HMODULE u32 = LoadLibraryW(L"user32.dll");
    if (u32) {
        FARPROC spdac = GetProcAddress(u32, "SetProcessDpiAwarenessContext");
        if (spdac) ((void(*)(HANDLE))(void*)spdac)((HANDLE)(int)-4);
        else if (GetProcAddress(u32, "SetProcessDPIAware"))
             ((void(*)(void))(void*)GetProcAddress(u32, "SetProcessDPIAware"))();
        FreeLibrary(u32);
    }
    if (argc <= 1) return 1;
    PluginInjectGuard();

    const char* cmd = argv[1];
    HWND main_ = MainWnd();
    if (!main_) { printf("no_window\n"); return 2; }

    if (strcmp(cmd, "visible") == 0) {
        printf("visible=%d\n", (int)IsWindowVisible(main_));
    } else if (strcmp(cmd, "hotkey") == 0) {
        PostMessageW(main_, WM_HOTKEY_MSG, KHotkeyId, 0);
        printf("posted\n");
    } else if (strcmp(cmd, "killlast") == 0) {
        HWND ed = FindWindowExW(main_, NULL, L"EDIT", NULL);
        if (!ed) { printf("no_edit\n"); return 3; }
        /* headless: lParam bit 2 claims Shift (MinGW MK_SHIFT=0x0004) so the
         * host kills the last alias process instead of a human's real Shift */
        PostMessageW(ed, WM_KEYDOWN, VK_RETURN, 4);
        printf("posted_shift_enter\n");
    } else if (strcmp(cmd, "setfg") == 0) {
        if (argc > 2) {
            int pid = atoi(argv[2]);
            HWND w = GetWindow(GetDesktopWindow(), GW_CHILD);
            for (; w; w = GetWindow(w, GW_HWNDNEXT)) {
                DWORD wp = 0;
                GetWindowThreadProcessId(w, &wp);
                if ((int)wp == pid && IsWindowVisible(w)) {
                    printf("setfg=%d\n", (int)SetForegroundWindow(w));
                    return 0;
                }
            }
            printf("setfg=-1\n");
        }
    } else if (strcmp(cmd, "settings") == 0) {
        printf("settings=%d\n", (int)(SetWnd() != NULL));
    } else if (strcmp(cmd, "ctx") == 0) {
        RECT r; GetWindowRect(main_, &r);
        LPARAM pt = (LONG_PTR)(((r.left + r.right) / 2) | (((r.top + r.bottom) / 2) << 16));
        PostMessageW(main_, WM_CONTEXTMENU, (WPARAM)main_, pt);
        printf("ctx=posted\n");
    } else if (strcmp(cmd, "ddmove") == 0) {
        if (argc > 2) {
            HWND dd = FindWindowW(L"TypeBoxDropDown", NULL);
            if (!dd) { printf("no_dd\n"); return 8; }
            int row = atoi(argv[2]);
            PostMessageW(dd, WM_MOUSEMOVE, 0, (LONG_PTR)((row << 16) | 0x14));
            printf("ddmoved\n");
        }
    } else if (strcmp(cmd, "dd") == 0) {
        HWND dd = FindWindowW(L"TypeBoxDropDown", NULL);
        if (!dd) {
            printf("dd=none\n");
        } else {
            wchar_t t[128] = {0};
            char a[256] = {0};
            GetWindowTextW(dd, t, 127);
            WideCharToMultiByte(65001, 0, t, -1, a, 256, NULL, NULL);
            printf("dd=vis=%d|%s\n", (int)IsWindowVisible(dd), a);
        }
    } else if (strcmp(cmd, "dropfiles") == 0) {
        PostMessageW(main_, WM_APP + 33, 0, 0);
        printf("dropped\n");
    } else if (strcmp(cmd, "dragself") == 0) {
        PostMessageW(main_, WM_APP + 34, 0, 0);
        printf("dragself\n");
    } else if (strcmp(cmd, "dragrow") == 0) {
        if (argc > 2) {
            HWND dd = FindWindowW(L"TypeBoxDropDown", NULL);
            if (!dd) { printf("no_dd\n"); return 8; }
            int row = atoi(argv[2]);
            PostMessageW(dd, WM_LBUTTONDOWN, 1, (LONG_PTR)((row << 16) | 0x0a));
            PostMessageW(dd, WM_MOUSEMOVE,   1, (LONG_PTR)((row << 16) | 0x0a));
            PostMessageW(dd, WM_MOUSEMOVE,   1, (LONG_PTR)((row << 16) | 0x3c));
            PostMessageW(dd, WM_LBUTTONUP,   0, (LONG_PTR)((row << 16) | 0x3c));
            printf("dragrow\n");
        }
    } else if (strcmp(cmd, "ddrows") == 0) {
        PostMessageW(main_, WM_APP + 35, 0, 0);
        printf("ddrows\n");
    } else if (strcmp(cmd, "dragmove") == 0) {
        if (argc > 2) {
            HWND dd = FindWindowW(L"TypeBoxDropDown", NULL);
            if (!dd) { printf("no_dd\n"); return 8; }
            int row = atoi(argv[2]);
            PostMessageW(dd, WM_LBUTTONDOWN, 1, (LONG_PTR)((row << 16) | 0x0a));
            PostMessageW(dd, WM_MOUSEMOVE,   1, (LONG_PTR)((row << 16) | 0x0a));
            PostMessageW(dd, WM_MOUSEMOVE,   1, (LONG_PTR)((row << 16) | 0x3c));
            printf("dragmove\n");
        }
    } else if (strcmp(cmd, "clickrow") == 0) {
        if (argc > 2) {
            HWND dd = FindWindowW(L"TypeBoxDropDown", NULL);
            if (!dd) { printf("no_dd\n"); return 8; }
            int row = atoi(argv[2]);
            PostMessageW(dd, WM_LBUTTONDOWN, 1, (LONG_PTR)((row << 16) | 0x0a));
            PostMessageW(dd, WM_LBUTTONUP,   0, (LONG_PTR)((row << 16) | 0x0a));
            printf("clickrow\n");
        }
    } else if (strcmp(cmd, "obstate") == 0) {
        PostMessageW(main_, WM_APP + 36, 0, 0);
        printf("obstate\n");
    } else if (strcmp(cmd, "obconfetti") == 0) {
        PostMessageW(main_, WM_APP + 36, 1, 0);
        printf("obconfetti\n");
    } else if (strcmp(cmd, "setsearch") == 0) {
        wchar_t q[128];
        if (argc > 2) ArgWideA(argv[2], q, 128);
        else q[0] = 0;
        SendMessageW(main_, WM_APP + 37, 0, 0);   /* opens Settings (sync) */
        SendCopy(main_, 38, q);
        printf("setsearch\n");
    } else if (strcmp(cmd, "followlog") == 0) {
        PostMessageW(main_, WM_APP + 39, 0, 0);
        printf("followlog\n");
    } else if (strcmp(cmd, "dwmtint") == 0) {
        PostMessageW(main_, WM_APP + 40, 0, 0);
        printf("dwmtint\n");
    } else if (strcmp(cmd, "hygiene") == 0) {
        if (argc > 2) {
            wchar_t p[2048];
            ArgWideA(argv[2], p, 2048);
            SendCopy(main_, 39, p);
            printf("hygiene\n");
        }
    } else if (strcmp(cmd, "hygienerlo") == 0) {
        if (argc > 2) {
            wchar_t p[2000];
            ArgWideA(argv[2], p, 2000);
            lstrcatW(p, L"\x202E" L"gpj.exe");   /* RLO + lying name */
            SendCopy(main_, 39, p);
            printf("hygienerlo\n");
        }
    } else if (strcmp(cmd, "trustedit") == 0) {
        wchar_t t[1024];
        if (argc > 2) ArgWideA(argv[2], t, 1024);
        else t[0] = 0;
        SendCopy(main_, 41, t);
        printf("trustedit\n");
    } else if (strcmp(cmd, "trustlamp") == 0) {
        PostMessageW(main_, WM_APP + 41, 0, 0);
        printf("trustlamp\n");
    } else if (strcmp(cmd, "dangercheck") == 0) {
        PostMessageW(main_, WM_APP + 42, 0, 0);
        printf("dangercheck\n");
    } else if (strcmp(cmd, "setmain") == 0) {
        if (argc > 2) {
            HWND ed = MainEdit();
            if (!ed) { printf("no_main_edit\n"); return 7; }
            wchar_t buf[256];
            ArgWideU8(argv[2], buf, 256);
            LONG_PTR r = SendMessageTimeoutW(ed, WM_SETTEXT, 0, (LPARAM)buf,
                                             2, 2000, NULL);
            int len = (int)lstrlenW(buf);
            SendMessageTimeoutW(ed, EM_SETSEL, len, len, 2, 2000, NULL);
            printf("mainset r=%ld\n", (long)r);
        }
    } else if (strcmp(cmd, "setmainhex") == 0) {
        if (argc > 2) {
            HWND ed = MainEdit();
            if (!ed) { printf("no_main_edit\n"); return 7; }
            wchar_t buf[512];
            const char* p = argv[2];
            int n = 0;
            /* reference loop: hi/lo reset each pass, char check AFTER the
             * write, bound check last (n > 0x1fe breaks) - %2x per pair */
            for (;;) {
                int hi = 0, lo = 0;
                sscanf(p,     "%2x", &hi);
                sscanf(p + 2, "%2x", &lo);
                buf[n++] = (wchar_t)(hi | (lo << 8));   /* UTF-16LE order */
                p += 4;
                if (!p[0] || !p[1] || !p[2] || !p[3]) break;
                if (n > 0x1fe) break;
            }
            buf[n] = 0;
            LONG_PTR r = SendMessageTimeoutW(ed, WM_SETTEXT, 0, (LPARAM)buf,
                                             2, 2000, NULL);
            SendMessageTimeoutW(ed, EM_SETSEL, n, n, 2, 2000, NULL);
            printf("mainsethex r=%ld\n", (long)r);
        }
    } else if (strcmp(cmd, "mainhome") == 0) {
        HWND ed = MainEdit();
        if (!ed) { printf("no_edit\n"); return 5; }
        SendMessageTimeoutW(ed, EM_SETSEL, 0, 0, 2, 2000, NULL);
        printf("home\n");
    } else if (strcmp(cmd, "maintext") == 0) {
        HWND ed = MainEdit();
        if (!ed) { printf("no_edit\n"); return 5; }
        wchar_t t[4100] = {0};   /* ref WM_GETTEXT wParam=0xfff */
        LONG_PTR r = SendMessageTimeoutW(ed, WM_GETTEXT, 4095, (LPARAM)t, 2, 2000, NULL);
        char a[3000] = {0};
        WideCharToMultiByte(65001, 0, t, -1, a, 3000, NULL, NULL);
        printf("maintext=[%s] r=%ld gle=%lu\n", a, (long)r, (unsigned long)GetLastError());
    } else if (strcmp(cmd, "mainkey") == 0) {
        if (argc > 2) {
            HWND ed = MainEdit();
            if (!ed) { printf("no_edit\n"); return 5; }
            unsigned short vk = (unsigned short)atoi(argv[2]);  /* ref stores WORD */
            int ctrl = (argc > 3 && strcmp(argv[3], "ctrl") == 0) ? 1 : 0;
            if (ctrl) {
                PostMessageW(ed, WM_KEYDOWN, VK_CONTROL, 0x1d0001);
                PostMessageW(ed, WM_KEYUP,   VK_CONTROL, 0xc01d0001);
            }
            PostMessageW(ed, WM_KEYDOWN, vk, ctrl ? 9 : 1);
            PostMessageW(ed, WM_KEYUP,   vk, 0xc0000001);
            printf("keyed\n");
        }
    } else if (strcmp(cmd, "okclick") == 0) {
        wcscpy(g_wantW, L"OK");
        HWND sw = SetWnd();
        EnumChildWindows(sw, ClickCb, 0);
        printf("okclicked=%d\n", g_found);
    } else if (strcmp(cmd, "settextid") == 0) {
        if (argc > 3) {
            int id = atoi(argv[2]);
            g_idFound = NULL;
            EnumChildWindows(SetWnd(), IdChildCb, (LPARAM)id);
            if (!g_idFound) { printf("id_not_found\n"); return 9; }
            wchar_t buf[256];
            ArgWideU8(argv[3], buf, 256);
            SendMessageW(g_idFound, WM_SETTEXT, 0, (LPARAM)buf);
            printf("set_id\n");
        }
    } else if (strcmp(cmd, "clickid") == 0) {
        if (argc > 2) {
            int id = atoi(argv[2]);
            g_idFound = NULL;
            EnumChildWindows(SetWnd(), IdChildCb, (LPARAM)id);
            if (!g_idFound) { printf("id_not_found\n"); return 9; }
            LONG_PTR r = SendMessageTimeoutW(g_idFound, 0x00F5 /* BM_CLICK */, 0, 0,
                                             2, 2000, NULL);
            printf("clicked=%d r=%ld\n", id, (long)r);
        }
    } else if (strcmp(cmd, "btninfo") == 0) {
        if (argc > 2) {
            int id = atoi(argv[2]);
            HWND sw = SetWnd();
            if (!sw) { printf("no_settings\n"); return 4; }
            g_idFound = NULL;
            EnumChildWindows(sw, IdChildCb, (LPARAM)id);
            if (!g_idFound) { printf("id_not_found\n"); return 9; }
            RECT br; GetWindowRect(g_idFound, &br);
            POINT tl = { br.left, br.top }, brpt = { br.right, br.bottom };
            ScreenToClient(sw, &tl);
            ScreenToClient(sw, &brpt);
            RECT cr; GetClientRect(sw, &cr);
            POINT mid = { (tl.x + brpt.x) / 2, (tl.y + brpt.y) / 2 };
            HWND hit = ChildWindowFromPointEx(sw, mid, 0);
            int hid = hit ? (int)GetWindowLongPtrW(hit, GWL_ID) : -1;
            wchar_t cls[64] = { 0 };
            if (hit) GetClassNameW(hit, cls, 63);
            char ca[128] = { 0 };
            WideCharToMultiByte(65001, 0, cls, -1, ca, 127, NULL, NULL);
            int tab = (int)(GetWindowLongW(g_idFound, GWL_STYLE) & WS_TABSTOP) ? 1 : 0;
            printf("btninfo id=%d rect=%d,%d,%dx%d client=%dx%d hitid=%d hitcls=%s vis=%d tab=%d\n",
                   id, (int)tl.x, (int)tl.y, (int)(brpt.x - tl.x), (int)(brpt.y - tl.y),
                   (int)cr.right, (int)cr.bottom, hid, ca,
                   (int)IsWindowVisible(g_idFound), tab);
            return 0;
        }
    } else if (strcmp(cmd, "setcheck") == 0) {
        if (argc > 3) {
            int id = atoi(argv[2]);
            HWND sw = SetWnd();
            if (!sw) { printf("no_settings\n"); return 4; }
            g_idFound = NULL;
            EnumChildWindows(sw, IdChildCb, (LPARAM)id);
            if (!g_idFound) { printf("id_not_found\n"); return 9; }
            int v = atoi(argv[3]) ? BST_CHECKED : BST_UNCHECKED;
            LONG_PTR r = SendMessageTimeoutW(g_idFound, 0x00F1 /* BM_SETCHECK */, (WPARAM)v, 0,
                                             2, 2000, NULL);
            printf("setcheck id=%d state=%d r=%ld\n", id, v, (long)r);
        }
    } else if (strcmp(cmd, "getcheck") == 0) {
        if (argc > 2) {
            int id = atoi(argv[2]);
            HWND sw = SetWnd();
            if (!sw) { printf("no_settings\n"); return 4; }
            g_idFound = NULL;
            EnumChildWindows(sw, IdChildCb, (LPARAM)id);
            if (!g_idFound) { printf("id_not_found\n"); return 9; }
            DWORD_PTR chk = 0;
            SendMessageTimeoutW(g_idFound, 0x00F0 /* BM_GETCHECK */, 0, 0,
                                2, 2000, &chk);
            printf("check id=%d state=%lu\n", id, (unsigned long)chk);
        }
    } else if (strcmp(cmd, "editctx") == 0) {
        HWND ed = MainEdit();
        if (!ed) { printf("no_edit\n"); return 5; }
        RECT r; GetWindowRect(ed, &r);
        LPARAM pt = (LPARAM)(((r.left + r.right) / 2) | (((r.top + r.bottom) / 2) << 16));
        DWORD_PTR rr = 0;
        LONG_PTR ok = SendMessageTimeoutW(ed, WM_CONTEXTMENU, (WPARAM)ed, pt,
                                          2, 2000, &rr);
        printf("editctx ok=%ld r=%ld gle=%lu\n", (long)ok, (long)rr,
               (unsigned long)GetLastError());
    } else if (strcmp(cmd, "ctxid") == 0) {
        if (argc > 2) {
            int id = atoi(argv[2]);
            DWORD_PTR rr = 0;
            LONG_PTR ok = SendMessageTimeoutW(main_, WM_COMMAND, (WPARAM)id, 0,
                                              2, 2000, &rr);
            printf("ctxid id=%d ok=%ld r=%ld\n", id, (long)ok, (long)rr);
        }
    } else if (strcmp(cmd, "gettextid") == 0) {
        if (argc > 2) {
            int id = atoi(argv[2]);
            g_idFound = NULL;
            EnumChildWindows(SetWnd(), IdChildCb, (LPARAM)id);
            if (!g_idFound) { printf("id_not_found\n"); return 9; }
            wchar_t t[2048] = {0};
            LONG_PTR r = SendMessageTimeoutW(g_idFound, WM_GETTEXT, 2047, (LPARAM)t,
                                             2, 2000, NULL);
            char a[3000] = {0};
            WideCharToMultiByte(65001, 0, t, -1, a, 3000, NULL, NULL);
            printf("textid=[%s] r=%ld\n", a, (long)r);
        }
    } else if (strcmp(cmd, "dpichg") == 0) {
        if (argc > 2) {
            int d = atoi(argv[2]);
            SendMessageW(main_, WM_APP + 31, (WPARAM)d, 0);
            printf("dpichg %d applied\n", d);
        }
    } else if (strcmp(cmd, "fontinfo") == 0) {
        SendMessageW(main_, WM_APP + 32, 0, 0);
        printf("fontinfo logged\n");
    } else if (strcmp(cmd, "uia") == 0) {
        /* v0.48: 'uia' dumps the main window's UIA tree; 'uia dd' the
         * drop-down's. Headless: the host has no provider, so the dump
         * shows the default window provider (Name = window title). */
        int onDd = (argc > 2 && strcmp(argv[2], "dd") == 0);
        HWND t = onDd ? FindWindowW(L"TypeBoxDropDown", NULL) : main_;
        if (!t) { printf(onDd ? "dd=none\n" : "no_window\n"); return onDd ? 8 : 2; }
        return UiaDump(t);
    } else if (strcmp(cmd, "uainvoke") == 0) {
        /* v0.48: Invoke pattern on the DROP-DOWN row - RUNS it (Enter path).
         * Manual desktop probe only; CI proves Invoke by pattern presence (pat=1
         * in the uia dump) + the headless uia43 law, never by running.
         * v0.48 CI lesson: this used to act on main_ - the console root. The
         * patterns live on the dd tree's rows; act on the dd window itself. */
        if (argc > 2) {
            HWND dd = FindWindowW(L"TypeBoxDropDown", NULL);
            if (!dd) { printf("dd=none\n"); return 8; }
            return UiaActRow(dd, atoi(argv[2]), 1);
        }
    } else if (strcmp(cmd, "uiselect") == 0) {
        /* v0.48: SelectionItem.Select on the dd row - moves the highlight,
         * runs nothing. Safe for suites. (v0.48 CI lesson: was main_ - see
         * uainvoke above; the dd window is the one carrying the row tree.) */
        if (argc > 2) {
            HWND dd = FindWindowW(L"TypeBoxDropDown", NULL);
            if (!dd) { printf("dd=none\n"); return 8; }
            return UiaActRow(dd, atoi(argv[2]), 0);
        }
    } else if (strcmp(cmd, "uia43") == 0) {
        /* v0.48: post WM_APP+43 (the provider's Invoke path) directly -
         * the headless refusal law: the box must log 'uia invoke: would
         * run row N' and run nothing. UIA is not involved (a headless box
         * has no provider to call). */
        if (argc > 2) {
            PostMessageW(main_, WM_APP + 43, (WPARAM)(unsigned)atoi(argv[2]), 0);
            printf("uia43\n");
        }
    } else if (strcmp(cmd, "rect") == 0) {
        if (argc > 2) {
            wchar_t cls[96];
            ArgWideU8(argv[2], cls, 96);
            HWND w = FindWindowW(cls, NULL);
            if (!w) { printf("none\n"); return 6; }
            RECT r; GetWindowRect(w, &r);
            printf("rect %dx%d at %d,%d vis=%d\n",
                   (int)(r.right - r.left), (int)(r.bottom - r.top),
                   (int)r.left, (int)r.top, (int)IsWindowVisible(w));
        }
    }
    /* unknown command: silent, exit 0 (reference behaviour) */
    return 0;
}
