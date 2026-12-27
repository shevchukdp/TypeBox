# shot-lang-console.ps1 - v0.46.0 "lang-console" composite screenshot
# (docs/screenshots/lang-console.png).
#
# Runs on a Windows box (CI windows-latest or a local desktop) with the built
# host + full 24-plugin roster + tbtest harness. Everything runs HEADLESS in a
# scratch box (TYPEBOX_HEADLESS=1, TB_QUIET=1): no settings dialog, no console
# surface on the human's screen. The left panel is a REAL PrintWindow capture
# of the headless console window whose main edit holds the RU /help answer
# ([Language] Console=ru with [UI] Language=en - console page RU, settings
# stay EN); the right card is the real answer readback + the real box logs
# (the unknown-code log-once line, the /help evidence, the plugdebug roster
# line) so every word on the image is evidence.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tests\shot-lang-console.ps1 `
#       -ExeDir build -TbTest tests\harness\tbtest.exe `
#       -Out docs\screenshots\lang-console.png [-CaptureDir evidence\raw-v0460]
#
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI); the Russian
# literals are built from UTF-16 units, the answer readback decodes UTF-8
# explicitly.
param(
    [string]$ExeDir,
    [string]$TbTest,
    [string]$Out,
    [string]$CaptureDir
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\common.ps1')

$repoRoot = Split-Path $PSScriptRoot -Parent
if (-not $ExeDir)  { $ExeDir = Join-Path $repoRoot 'build' }
if (-not $TbTest)  { $TbTest = Join-Path $repoRoot 'tests\harness\tbtest.exe' }
if (-not $Out)     { $Out = Join-Path $repoRoot 'docs\screenshots\lang-console.png' }
if (-not (Test-Path -LiteralPath (Join-Path $ExeDir 'TypeBox.exe'))) {
    Write-Host "FAIL: no TypeBox.exe under $ExeDir"; exit 2
}
if (-not (Test-Path -LiteralPath $TbTest)) {
    Write-Host "FAIL: no tbtest.exe at $TbTest"; exit 2
}
$plugDir = Join-Path $ExeDir 'Plugins'
if (-not (Test-Path -LiteralPath $plugDir)) {
    Write-Host "FAIL: no Plugins dir under $ExeDir"; exit 2
}

# «Внутренние команды:» = RU help_head (the /help console answer head)
$ruHelpHead = -join @([char]0x0412, [char]0x043D, [char]0x0443, [char]0x0442,
    [char]0x0440, [char]0x0435, [char]0x043D, [char]0x043D, [char]0x0438,
    [char]0x0435, [char]0x0020, [char]0x043A, [char]0x043E, [char]0x043C,
    [char]0x0430, [char]0x043D, [char]0x0434, [char]0x044B, [char]0x003A)

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;

public static class LangShotComposer
{
    static Color C(int r, int g, int b) { return Color.FromArgb(r, g, b); }

    static float DrawText(Graphics g, string text, Font font, Color color,
                          float x, float y, float width, float gap, bool wrap)
    {
        using (SolidBrush b = new SolidBrush(color))
        using (StringFormat sf = new StringFormat())
        {
            sf.Trimming = StringTrimming.Word;
            if (!wrap) sf.FormatFlags |= StringFormatFlags.NoWrap;
            SizeF sz = g.MeasureString(text, font, (int)width, sf);
            g.DrawString(text, font, b, new RectangleF(x, y, width, sz.Height + 2), sf);
            return y + sz.Height + gap;
        }
    }

    public static void Compose(
        string consolePath, string outPath, string headline,
        string typedLine, string answer, string[] logLines)
    {
        Color canvas = C(17, 19, 24), card = C(24, 26, 32);
        Color cap = C(150, 200, 255), light = C(240, 240, 240);
        Color dim = C(160, 170, 184), green = C(152, 201, 116);

        Font capFont = new Font("Segoe UI", 22, FontStyle.Regular, GraphicsUnit.Pixel);
        Font hdrFont = new Font("Consolas", 20, FontStyle.Bold, GraphicsUnit.Pixel);
        Font mono = new Font("Consolas", 18, FontStyle.Regular, GraphicsUnit.Pixel);
        Font monoLog = new Font("Consolas", 16, FontStyle.Regular, GraphicsUnit.Pixel);

        int W = 2920, margin = 40, gap = 40, colW = 1400;
        int capY1 = 36, contentY1 = 78, rowH = 680;
        int H = contentY1 + rowH + 40;
        int cx1 = margin, cx2 = margin + colW + gap;

        using (Bitmap bmp = new Bitmap(W, H, PixelFormat.Format24bppRgb))
        using (Graphics g = Graphics.FromImage(bmp))
        using (Image imgS = Image.FromFile(consolePath))
        {
            g.Clear(canvas);
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;

            // console capture keeps its own aspect, fitted into the row height
            int setH = rowH - 40;
            int setW = (int)Math.Round(imgS.Width * (double)setH / imgS.Height);
            if (setW > colW) { setW = colW; setH = (int)Math.Round(imgS.Height * ((double)colW / imgS.Width)); }

            DrawText(g, headline, capFont, cap, cx1, capY1, colW, 0, true);
            DrawText(g, "answer readback + TypeBox.log evidence", capFont, cap,
                     cx2, capY1, colW, 0, true);

            g.DrawImage(imgS, new Rectangle(cx1, contentY1, setW, setH));
            DrawText(g, "real PrintWindow capture of the headless console (RU /help answer)",
                     mono, green, cx1, contentY1 + setH + 10, colW, 0, true);

            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx2, contentY1, colW, rowH);
            float y = contentY1 + 20;
            y = DrawText(g, "console main edit after /help (read back, UTF-8 decoded)", hdrFont, cap,
                         cx2 + 24, y, colW - 48, 12, false);
            y = DrawText(g, typedLine, mono, dim,
                         cx2 + 24, y, colW - 48, 10, true);
            y = DrawText(g, answer, mono, light,
                         cx2 + 24, y, colW - 48, 16, true);
            y = DrawText(g, "TypeBox.log - headless scratch boxes, timestamps stripped",
                         hdrFont, cap, cx2 + 24, y, colW - 48, 12, false);
            foreach (string ln in logLines)
            {
                Color lc = light;
                if (ln.IndexOf("unknown code", StringComparison.Ordinal) >= 0) lc = green;
                else if (ln.IndexOf("Internal commands", StringComparison.Ordinal) >= 0) lc = dim;
                y = DrawText(g, ln, monoLog, lc, cx2 + 24, y, colW - 48, 5, true);
            }
            if (y > contentY1 + rowH - 6)
                throw new InvalidOperationException("right card overflow: " + y);

            string dir = System.IO.Path.GetDirectoryName(outPath);
            if (!String.IsNullOrEmpty(dir)) System.IO.Directory.CreateDirectory(dir);
            bmp.Save(outPath, ImageFormat.Png);
        }

        capFont.Dispose(); hdrFont.Dispose(); mono.Dispose(); monoLog.Dispose();
    }
}
'@

Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class LangShotNative
{
    [StructLayout(LayoutKind.Sequential)]
    struct RECT { public int Left, Top, Right, Bottom; }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr FindWindow(string cls, string title);
    [DllImport("user32.dll")]
    static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")]
    static extern bool PrintWindow(IntPtr h, IntPtr hdc, uint flags);
    [DllImport("user32.dll")]
    static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr FindWindowEx(IntPtr parent, IntPtr childAfter, string cls, string title);
    [DllImport("user32.dll")]
    static extern bool PostMessage(IntPtr hWnd, uint msg, IntPtr wParam, IntPtr lParam);

    // The main edit is a SINGLE-LINE control (ES_AUTOHSCROLL, no
    // ES_MULTILINE): the /help answer is one long line and the view parks at
    // the END of it (caret at end after EM_SETSEL(0,-1) selects all). The RU
    // help head sits mid-line (char ~400), past the visible width, so put
    // the caret AT the head (EM_SETSEL n,n) - ES_AUTOHSCROLL then scrolls the
    // head into view. (CI 52104808168: a vertical WM_VSCROLL SB_TOP is a
    // no-op on a single-line edit; caret-at-0 still hides the mid-line head.)
    public static string CaretAt(string cls, int start)
    {
        IntPtr h = FindWindow(cls, null);
        if (h == IntPtr.Zero) return "window not found: " + cls;
        IntPtr e = FindWindowEx(h, IntPtr.Zero, "EDIT", null);
        if (e == IntPtr.Zero) return "no EDIT child: " + cls;
        IntPtr p = (IntPtr)start;
        PostMessage(e, 0x00B1, p, p); // EM_SETSEL (start, start): caret to char
        return "ok edit=" + (uint)e;
    }

    public sealed class Shot { public Bitmap Bmp; public string Detail; }

    public static Shot Capture(string cls, int fillR, int fillG, int fillB)
    {
        string detail = "";
        IntPtr h = FindWindow(cls, null);
        if (h == IntPtr.Zero) return new Shot { Detail = "window not found: " + cls };
        RECT r;
        if (!GetWindowRect(h, out r)) return new Shot { Detail = "GetWindowRect failed: " + cls };
        int w = r.Right - r.Left, ht = r.Bottom - r.Top;
        if (w < 50 || ht < 30)
            return new Shot { Detail = String.Format("window too small: {0} {1}x{2}", cls, w, ht) };
        if (!IsWindowVisible(h)) detail += "WARNING: window not visible; ";
        foreach (uint flag in new uint[] { 0, 2 })
        {
            Bitmap bmp = new Bitmap(w, ht, PixelFormat.Format24bppRgb);
            bool ok = false;
            using (Graphics g = Graphics.FromImage(bmp))
            {
                g.Clear(Color.FromArgb(fillR, fillG, fillB));
                IntPtr hdc = g.GetHdc();
                try { ok = PrintWindow(h, hdc, flag); }
                finally { g.ReleaseHdc(hdc); }
            }
            Dictionary<int, int> seen = new Dictionary<int, int>();
            for (int yy = 1; yy < ht; yy += 9)
                for (int xx = 1; xx < w; xx += 13)
                    seen[bmp.GetPixel(xx, yy).ToArgb()] = 1;
            if (ok && seen.Count >= 8)
            {
                detail += String.Format("ok flag={0} {1}x{2} colors={3}", flag, w, ht, seen.Count);
                return new Shot { Bmp = bmp, Detail = detail };
            }
            detail += String.Format("(flag={0} unusable ok={1} colors={2}) ", flag, ok, seen.Count);
            bmp.Dispose();
        }
        return new Shot { Detail = detail };
    }
}
'@

function Capture-Window {
    param([string]$Class, [string]$Path, [int]$FillR, [int]$FillG, [int]$FillB)
    $shot = [LangShotNative]::Capture($Class, $FillR, $FillG, $FillB)
    if ($null -eq $shot -or $null -eq $shot.Bmp) {
        throw ("PrintWindow capture failed: " + $Class + " [" + $shot.Detail + "]")
    }
    $shot.Bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host ("capture " + $Class + " -> " + $Path + " (" + $shot.Detail + ")")
    $shot.Bmp.Dispose()
}

function Get-MainText {
    # maintext via .NET redirect with explicit UTF-8 decoding (PS 5.1 console
    # encoding would turn the Cyrillic RU answer into mojibake).
    param([string]$TbTestPath)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $TbTestPath
    $psi.Arguments = 'maintext'
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $line = $proc.StandardOutput.ReadToEnd().Trim()
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) { return '' }
    if ($line -match '(?s)^maintext=\[(.*)\] r=\d+ gle=\d+$') { return $Matches[1] }
    return ''
}

function New-Box-With-Ini {
    # scratch box + tbtest + a full INI: console visible, no tray noise, and a
    # per-call [UI]/[Language] language pair (the whole point of the wave).
    # Pure CRLF on purpose: GetPrivateProfileStringW does not split lines on a
    # bare \n, so a here-string (LF) body swallows the [Language] header into
    # the previous value and the section silently stops existing (the v0.45
    # suite writers are all CRLF strings for the same reason).
    param([string]$From, [string]$UiLang, [string]$ConsoleLang)
    $b = New-ScratchBox $From
    Copy-Item -LiteralPath $TbTest -Destination $b
    $iniSeed = ("[UI]" + "`r`n" +
        "Language=$UiLang" + "`r`n" +
        "[Show]" + "`r`n" +
        "Width=960" + "`r`n" +
        "Height=150" + "`r`n" +
        "ShowConsoleOnStart=1" + "`r`n" +
        "TrayIcon=0" + "`r`n" +
        "BalloonTips=0" + "`r`n")
    if ($ConsoleLang) { $iniSeed += "[Language]`r`nConsole=$ConsoleLang`r`n" }
    [System.IO.File]::WriteAllText((Join-Path $b 'TypeBox.ini'), $iniSeed,
                                   (New-Object System.Text.UTF8Encoding($false)))
    return $b
}

function Type-Line {
    param([string]$TbTestPath, [string]$Line)
    $v = Tb $TbTestPath @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $TbTestPath @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Tb $TbTestPath @('setmain', $Line) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
}

function First-Line {
    param([string[]]$Lines, [string]$Regex)
    foreach ($c in $Lines) { if ($c -match $Regex) { return $c } }
    throw ("log line not found: " + $Regex)
}

# one GUI run at a time: refuse to start if any TypeBoxMain exists
$pre = Tb $TbTest @('visible')
if ($pre.Code -ne 2) {
    Write-Host "FAIL: another TypeBox instance is running - one GUI run at a time"; exit 2
}

$box = $null
$box2 = $null
$proc = $null
$proc2 = $null
$capDir = $null
$createdCapDir = $false

try {
    if ($CaptureDir) {
        New-Item -ItemType Directory -Path $CaptureDir -Force | Out-Null
        $capDir = (Resolve-Path -LiteralPath $CaptureDir).Path
    } else {
        $capDir = Join-Path $env:TEMP ('tb-shot-' + (Get-Random -Maximum 9999))
        New-Item -ItemType Directory -Path $capDir -Force | Out-Null
        $createdCapDir = $true
    }

    # ============ box 1: [UI] en + [Language] Console=ru -> console RU =====
    $box = New-Box-With-Ini $ExeDir 'en' 'ru'
    $tb = Join-Path $box 'tbtest.exe'
    $proc = Start-Box $box
    if (-not $proc) { throw 'host did not come up (box 1)' }
    Start-Sleep -Milliseconds 2500

    $rawBoot = @(Read-BoxLog $box)
    foreach ($ln in $rawBoot) {
        if ($ln -match 'FAULTED|plugin load failed') { throw 'plugin faulted at boot: ' + $ln }
    }

    Type-Line $tb '/help'
    $answer = Get-MainText $tb
    if ($answer -notlike ("*" + $ruHelpHead + "*")) {
        throw ('console page did not follow [Language] Console=ru: [' + $answer + ']')
    }
    # keep the RU answer in the edit for the capture, and park the caret at
    # the RU help head so it is inside the visible 960x150 capture (the
    # single-line edit parks at the line end; the head is mid-line, char ~400,
    # past the visible width - a caret AT the head scrolls it into view)
    $headPos = $answer.IndexOf($ruHelpHead)
    if ($headPos -lt 0) { throw 'RU help head not found in the answer' }
    $headPos = [Math]::Max(0, $headPos - 6)   # a little lead-in context
    $st = [LangShotNative]::CaretAt('TypeBoxMain', $headPos)
    if ($st -notlike 'ok edit=*') { throw ('caret-at-head failed: ' + $st) }
    Write-Host ("caret-at-head: " + $st + " pos=" + $headPos)
    Start-Sleep -Milliseconds 400
    $conPng = Join-Path $capDir 'console-ru.png'
    [void](Capture-Window -Class 'TypeBoxMain' -Path $conPng -FillR 24 -FillG 26 -FillB 32)

    # headless law evidence from box 1 (ASCII-safe prefix; the em-dash in the
    # log title stays out of the regex - v0.450 gate lesson)
    if (-not (Wait-LogLine $box '\[headless\] dialog suppressed: \[TypeBox' 4000)) {
        throw 'headless /help suppression line did not appear (box 1)'
    }
    $raw1 = @(Read-BoxLog $box)
    $clean1 = @()
    foreach ($ln in $raw1) {
        $clean1 += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    $supp1Line = First-Line -Lines $clean1 -Regex '^\[headless\] dialog suppressed: \[TypeBox'

    Stop-Box $proc
    $proc = $null
    $logSrc = Join-Path $box 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc) {
        Copy-Item -LiteralPath $logSrc -Destination (Join-Path $capDir 'shot-v0460-box1.log') -Force
    }

    # ============ box 2: [UI] en + [Language] Console=xx -> log-once + EN ===
    $box2 = New-Box-With-Ini $ExeDir 'en' 'xx'
    $tb2 = Join-Path $box2 'tbtest.exe'
    $proc2 = Start-Box $box2
    if (-not $proc2) { throw 'host did not come up (box 2)' }
    Start-Sleep -Milliseconds 2500

    if (-not (Wait-LogLine $box2 '\[Language\] Console=xx unknown code, inherited global language' 6000)) {
        throw 'unknown-code log-once line did not appear'
    }
    Type-Line $tb2 '/help'
    $answer2 = Get-MainText $tb2
    if ($answer2 -notlike '*Internal commands:*') {
        throw ('unknown code must inherit the global EN console: [' + $answer2 + ']')
    }

    $raw2 = @(Read-BoxLog $box2)
    $clean2 = @()
    foreach ($ln in $raw2) {
        $clean2 += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    $unknownLine = First-Line -Lines $clean2 -Regex '^\[Language\] Console=xx unknown code, inherited global language$'
    # the EN /help body in the suppressed-dialog line = the unknown code
    # inherited the global EN console (the RU head is NOT in this line)
    $supp2Line = First-Line -Lines $clean2 -Regex '^\[headless\] dialog suppressed: \[TypeBox'

    # roster carry evidence from box 2
    Clear-BoxLog $box2
    Type-Line $tb2 '/plugdebug'
    if (-not (Wait-LogLine $box2 'plugdebug: 24 \|' 4000)) {
        throw 'plugdebug roster line did not appear'
    }
    $raw3 = @(Read-BoxLog $box2)
    $clean3 = @()
    foreach ($ln in $raw3) {
        $clean3 += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    # the log line is '/plugdebug: ' + full, and full itself starts with the
    # localized 'plugdebug:' prefix -> the doubled prefix is the real format
    $pdLine = First-Line -Lines $clean3 -Regex '^/plugdebug: plugdebug: 24 \|'

    Stop-Box $proc2
    $proc2 = $null
    $logSrc2 = Join-Path $box2 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc2) {
        Copy-Item -LiteralPath $logSrc2 -Destination (Join-Path $capDir 'shot-v0460-box2.log') -Force
    }

    # show the EN intro + the RU head + a few command lines (500 chars is past
    # the RU help_head at ~430 and short enough for the right card)
    $answerShow = if ($answer.Length -gt 500) { $answer.Substring(0, 500) + ' ...' } else { $answer }
    [LangShotComposer]::Compose(
        $conPng, $Out,
        'Console page in RU while Settings stays EN - [Language] Console=ru',
        'typed: /help  ([UI] Language=en + [Language] Console=ru)',
        $answerShow,
        @($unknownLine, $supp2Line, $pdLine))

    if (-not (Test-Path -LiteralPath $Out)) { throw ('composite not written: ' + $Out) }
    $size = (Get-Item -LiteralPath $Out).Length
    if ($size -lt 60000) { throw ('composite suspiciously small: ' + $size) }
    Write-Host ("lang-console shot written: " + $Out + " (" + $size + " bytes)")
    exit 0
}
catch {
    Write-Host ("FAIL: " + $_.Exception.Message)
    exit 1
}
finally {
    if ($proc) { Stop-Box $proc }
    if ($proc2) { Stop-Box $proc2 }
    foreach ($b in @($box, $box2)) {
        if ($b -and (Test-Path -LiteralPath $b)) {
            Remove-Item -LiteralPath $b -Recurse -Force -ErrorAction SilentlyContinue
        }
    }
    if ($createdCapDir -and $capDir -and (Test-Path -LiteralPath $capDir)) {
        Remove-Item -LiteralPath $capDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
