# shot-uia-provider.ps1 - v0.48.0 "uia-provider" composite screenshot
# (docs/screenshots/uia-provider.png).
#
# Runs on a Windows box (CI windows-latest or a local desktop) with the built
# host + full 24-plugin roster + tbtest harness. THE ONE WAVE THAT RUNS A GUI
# BOX: the UIA provider exists only outside TYPEBOX_HEADLESS (3.1 law), so the
# read-back needs a real box (TB_QUIET=1, scratch box, one GUI run at a time,
# no Enter ever). The left panel is a REAL WM_PRINTCLIENT/PrintWindow capture
# of the drop-down whose rows are the seeded aliases ("nihon <CJK>", "nihome")
# for the typed line "nih". The right card is the REAL UIA client read-back
# (tbtest uia / uia dd - a fresh CUIAutomation in its own process reading the
# host's provider: root Name/ControlType, per-row name/selection/control
# type/Invoke pattern) + the real box logs, so every word on the image is
# evidence. The manual NVDA/Narrator checklist lives in docs/ACCESSIBILITY.md.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tests\shot-uia-provider.ps1 `
#       -ExeDir build -TbTest tests\harness\tbtest.exe `
#       -Out docs\screenshots\uia-provider.png [-CaptureDir evidence\raw-v0480]
#
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI); the CJK literals
# are built from UTF-16 units and the box INI is written UTF-16LE+BOM so
# GetPrivateProfile* reads the alias name correctly.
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
if (-not $Out)     { $Out = Join-Path $repoRoot 'docs\screenshots\uia-provider.png' }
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

# «日本語» = the CJK tail of the seeded alias name (UTF-16 units)
$cjkNihon = -join @([char]0x65E5, [char]0x672C, [char]0x8A9E)

# The uia dump prints row names as UTF-8; make PS 5.1 decode native stdout
# that way too, so the CJK alias survives into the composite. Best effort.
try { [Console]::OutputEncoding = [System.Text.Encoding]::UTF8 } catch { }

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;

public static class UiaShotComposer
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
        string ddPath, string outPath, string headline,
        string typedLine, string[] uiaLines, string[] logLines)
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
        using (Image imgS = Image.FromFile(ddPath))
        {
            g.Clear(canvas);
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;

            // the drop-down capture keeps its own aspect, fitted into the row
            int setH = rowH - 40;
            int setW = (int)Math.Round(imgS.Width * (double)setH / imgS.Height);
            if (setW > colW) { setW = colW; setH = (int)Math.Round(imgS.Height * ((double)colW / imgS.Width)); }

            DrawText(g, headline, capFont, cap, cx1, capY1, colW, 0, true);
            DrawText(g, "UIA read-back + TypeBox.log evidence", capFont, cap,
                     cx2, capY1, colW, 0, true);

            g.DrawImage(imgS, new Rectangle(cx1, contentY1, setW, setH));
            DrawText(g, "real WM_PRINTCLIENT capture of the drop-down (typed \"nih\", two seeded alias rows)",
                     mono, green, cx1, contentY1 + setH + 10, colW, 0, true);

            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx2, contentY1, colW, rowH);
            float y = contentY1 + 20;
            y = DrawText(g, "UIA read-back (tbtest uia - real client, live provider)", hdrFont, cap,
                         cx2 + 24, y, colW - 48, 12, false);
            y = DrawText(g, typedLine, mono, dim,
                         cx2 + 24, y, colW - 48, 10, true);
            foreach (string ln in uiaLines)
            {
                Color lc = light;
                if (ln.StartsWith("uia root", StringComparison.Ordinal)) lc = cap;
                else if (ln.IndexOf("pat=1", StringComparison.Ordinal) >= 0) lc = green;
                y = DrawText(g, ln, monoLog, lc, cx2 + 24, y, colW - 48, 5, true);
            }
            y = DrawText(g, "TypeBox.log - GUI scratch box, timestamps stripped",
                         hdrFont, cap, cx2 + 24, y, colW - 48, 12, false);
            foreach (string ln in logLines)
            {
                Color lc = light;
                if (ln.IndexOf("ddrow", StringComparison.Ordinal) >= 0) lc = dim;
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
using System.Text;

public static class UiaShotNative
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
    static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern int GetWindowText(IntPtr h, StringBuilder text, int max);
    [DllImport("user32.dll")]
    static extern int GetWindowTextLength(IntPtr h);

    public sealed class Shot { public Bitmap Bmp; public string Detail; }

    const uint WM_PRINTCLIENT = 0x0318;

    static int CountColors(Bitmap bmp, int w, int ht)
    {
        // Dense grid on purpose (v0.47 lesson): a drop-down is short, so a
        // sparse grid can score a CORRECTLY painted row under the threshold.
        // 3x5px keeps the check meaningful - a blank capture still scores 1-2.
        Dictionary<int, int> seen = new Dictionary<int, int>();
        for (int yy = 1; yy < ht; yy += 3)
            for (int xx = 1; xx < w; xx += 5)
                seen[bmp.GetPixel(xx, yy).ToArgb()] = 1;
        return seen.Count;
    }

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
        // state probe: the dd title carries "TypeBoxDropDown|items|sel|top|..."
        int tl = GetWindowTextLength(h);
        StringBuilder ttl = new StringBuilder(tl + 2);
        GetWindowText(h, ttl, ttl.Capacity);
        detail += String.Format("rect {0}x{1} title '{2}'; ", w, ht, ttl);

        // Method 1: explicit WM_PRINTCLIENT - deterministic, no DWM-surface
        // staleness. DropDownProc answers WM_PRINTCLIENT by design.
        {
            Bitmap bmp = new Bitmap(w, ht, PixelFormat.Format24bppRgb);
            using (Graphics g = Graphics.FromImage(bmp))
            {
                g.Clear(Color.FromArgb(fillR, fillG, fillB));
                IntPtr hdc = g.GetHdc();
                try { SendMessage(h, WM_PRINTCLIENT, hdc, IntPtr.Zero); }
                finally { g.ReleaseHdc(hdc); }
            }
            int seen = CountColors(bmp, w, ht);
            if (seen >= 8)
            {
                detail += String.Format("ok WM_PRINTCLIENT {0}x{1} colors={2}", w, ht, seen);
                return new Shot { Bmp = bmp, Detail = detail };
            }
            detail += String.Format("(WM_PRINTCLIENT colors={0}) ", seen);
            bmp.Dispose();
        }
        // Methods 2+3: classic PrintWindow, as every earlier wave used.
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
            int seen = CountColors(bmp, w, ht);
            if (ok && seen >= 8)
            {
                detail += String.Format("ok flag={0} {1}x{2} colors={3}", flag, w, ht, seen);
                return new Shot { Bmp = bmp, Detail = detail };
            }
            detail += String.Format("(flag={0} unusable ok={1} colors={2}) ", flag, ok, seen);
            bmp.Dispose();
        }
        return new Shot { Detail = detail };
    }
}
'@

function Capture-Window {
    param([string]$Class, [string]$Path, [int]$FillR, [int]$FillG, [int]$FillB)
    $shot = [UiaShotNative]::Capture($Class, $FillR, $FillG, $FillB)
    if ($null -eq $shot -or $null -eq $shot.Bmp) {
        throw ("PrintWindow capture failed: " + $Class + " [" + $shot.Detail + "]")
    }
    $shot.Bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host ("capture " + $Class + " -> " + $Path + " (" + $shot.Detail + ")")
    $shot.Bmp.Dispose()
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
$proc = $null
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

    # ============ the box: GUI mode + the two seeded aliases ================
    $box = New-ScratchBox $ExeDir
    Copy-Item -LiteralPath $TbTest -Destination $box
    $tb = Join-Path $box 'tbtest.exe'
    # UTF-16LE+BOM: the alias name carries CJK and GetPrivateProfile* only
    # reads ANSI or UTF-16 INI files. Pure CRLF (v0.45 shot lesson).
    $iniSeed = ("[UI]" + "`r`n" +
        "Language=en" + "`r`n" +
        "[Show]" + "`r`n" +
        "Width=960" + "`r`n" +
        "Height=150" + "`r`n" +
        "ShowConsoleOnStart=1" + "`r`n" +
        "TrayIcon=0" + "`r`n" +
        "BalloonTips=0" + "`r`n" +
        "[Aliases]" + "`r`n" +
        "nihon " + $cjkNihon + " = notepad.exe" + "`r`n" +
        "nihome = calc.exe" + "`r`n")
    [System.IO.File]::WriteAllText((Join-Path $box 'TypeBox.ini'), $iniSeed,
                                   [System.Text.Encoding]::Unicode)
    # v0.48 law flip: the UIA provider exists ONLY in GUI mode - the shot's
    # box must NOT see TYPEBOX_HEADLESS (TB_QUIET=1 stays).
    if (Test-Path Env:TYPEBOX_HEADLESS) { Remove-Item Env:TYPEBOX_HEADLESS }
    $env:TB_QUIET = '1'
    $proc = Start-Process -FilePath (Join-Path $box 'TypeBox.exe') -WorkingDirectory $box -PassThru
    $deadline = (Get-Date).AddSeconds(25)
    while ((Get-Date) -lt $deadline) {
        if ($proc.HasExited) { throw 'host exited during startup' }
        $v0 = Tb $tb @('visible')
        if ($v0.Code -ne 2) { break }
        Start-Sleep -Milliseconds 300
    }
    Start-Sleep -Milliseconds 2500

    $rawBoot = @(Read-BoxLog $box)
    foreach ($ln in $rawBoot) {
        if ($ln -match 'FAULTED|plugin load failed') { throw 'plugin faulted at boot: ' + $ln }
    }
    if (-not (Wait-LogLine $box 'TypeBox 0\.48\.0 started;' 8000)) {
        throw 'the startup log line did not appear'
    }
    $cleanBoot = @()
    foreach ($ln in $rawBoot) {
        $cleanBoot += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    $startedLine = First-Line -Lines $cleanBoot -Regex '^TypeBox 0\.48\.0 started;'

    # type "nih" (the last-char trick: WM_SETTEXT does not fire EN_CHANGE,
    # the drop-down only updates on a real keystroke) -> two alias rows
    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Tb $tb @('setmain', 'ni') | Out-Null
    Tb $tb @('mainkey', '72') | Out-Null   # VK_H = 0x48; 104 = VK_NUMPAD8 would type '8'
    Start-Sleep -Milliseconds 1200
    $dd = Tb $tb @('dd')
    if (($dd.Lines -join '') -notmatch 'dd=vis=1') {
        throw ('the drop-down did not open: ' + ($dd.Lines -join ''))
    }

    # the REAL UIA read-back: a fresh client process reading the live provider
    $uiaLines = @()
    $uMain = Tb $tb @('uia')
    foreach ($ln in $uMain.Lines) {
        if ($ln -match '^uia ') { $uiaLines += $ln }
    }
    $mainRoot = @($uiaLines | Where-Object { $_ -match '^uia root=' }) | Select-Object -First 1
    if (-not $mainRoot -or ($mainRoot -notmatch 'children=([2-9]|\d{2,})$')) {
        throw ('the main root does not carry the rows: ' + ($uiaLines -join ' | '))
    }
    $uDd = Tb $tb @('uia', 'dd')
    foreach ($ln in $uDd.Lines) {
        if ($ln -match '^uia ') { $uiaLines += $ln }
    }

    [void](Tb $tb @('ddrows'))
    if (-not (Wait-LogLine $box 'ddrow\[0\]' 5000)) {
        throw 'the ddrows dump did not appear'
    }
    $rowLine = First-Line -Lines @(Read-BoxLog $box) -Regex 'ddrow\[0\]'

    # the REAL capture: the drop-down window with the two alias rows painted
    $ddPng = Join-Path $capDir 'dropdown-uia.png'
    [void](Capture-Window -Class 'TypeBoxDropDown' -Path $ddPng -FillR 24 -FillG 26 -FillB 32)

    Stop-Box $proc
    $proc = $null
    $logSrc = Join-Path $box 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc) {
        Copy-Item -LiteralPath $logSrc -Destination (Join-Path $capDir 'shot-v0480-box.log') -Force
    }

    [UiaShotComposer]::Compose(
        $ddPng, $Out,
        'UIA provider: screen readers can read the drop-down rows - name, selection, Invoke (NVDA/Narrator prototype)',
        'typed: nih  (seeded aliases: nihon <CJK>, nihome)',
        $uiaLines,
        @($startedLine, $rowLine))

    if (-not (Test-Path -LiteralPath $Out)) { throw ('composite not written: ' + $Out) }
    $size = (Get-Item -LiteralPath $Out).Length
    # Sanity floor, not an exact-size gate. A fully rendered 2920x798 composite
    # (drop-down capture + two text cards) lands around 55-65 KB; a blank or
    # truncated one is far below 30 KB. 40000 separates the two with margin on
    # both sides. (v0.48 CI lesson: the original 60000 sat just ABOVE the real
    # rendered size and failed a correct composite - a sanity gate must sit
    # below the minimum valid render, not above it.)
    if ($size -lt 40000) { throw ('composite suspiciously small: ' + $size) }
    Write-Host ("uia-provider shot written: " + $Out + " (" + $size + " bytes)")
    exit 0
}
catch {
    Write-Host ("FAIL: " + $_.Exception.Message)
    exit 1
}
finally {
    if ($proc) { Stop-Box $proc }
    if ($box -and (Test-Path -LiteralPath $box)) {
        Remove-Item -LiteralPath $box -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($createdCapDir -and $capDir -and (Test-Path -LiteralPath $capDir)) {
        Remove-Item -LiteralPath $capDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}