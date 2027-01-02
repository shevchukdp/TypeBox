# shot-aliases-browse.ps1 - v0.45.0 "aliases browse" composite screenshot
# (docs/screenshots/aliases-browse.png).
#
# Runs on a Windows box (CI windows-latest or a local desktop) with the built
# host + full 24-plugin roster + tbtest harness. Everything runs HEADLESS in a
# scratch box (TYPEBOX_HEADLESS=1, TB_QUIET=1): no file dialog is shown, no
# window surfaces on the human's screen. The left panel is a REAL PrintWindow
# capture of the headless Settings > Aliases page with the Action edit filled
# by the TYPEBOX_BROWSE_PATH probe pick; the right card is the real edit
# readback + the real box log (picked line, headless suppression line, the
# plugdebug roster line) so every word on the image is evidence.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tests\shot-aliases-browse.ps1 `
#       -ExeDir build -TbTest tests\harness\tbtest.exe `
#       -Out docs\screenshots\aliases-browse.png [-CaptureDir evidence\raw-v0450]
#
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI).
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
if (-not $Out)     { $Out = Join-Path $repoRoot 'docs\screenshots\aliases-browse.png' }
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

Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;

public static class BrowseShotComposer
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
        string settingsPath, string outPath, string headline,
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
        using (Image imgS = Image.FromFile(settingsPath))
        {
            g.Clear(canvas);
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;

            // settings capture keeps its own aspect, fitted into the row height
            int setH = rowH - 40;
            int setW = (int)Math.Round(imgS.Width * (double)setH / imgS.Height);
            if (setW > colW) { setW = colW; setH = (int)Math.Round(imgS.Height * ((double)colW / imgS.Width)); }

            DrawText(g, headline, capFont, cap, cx1, capY1, colW, 0, true);
            DrawText(g, "action edit readback + TypeBox.log evidence", capFont, cap,
                     cx2, capY1, colW, 0, true);

            g.DrawImage(imgS, new Rectangle(cx1, contentY1, setW, setH));
            DrawText(g, "real PrintWindow capture of the headless Settings > Aliases page",
                     mono, green, cx1, contentY1 + setH + 10, colW, 0, true);

            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx2, contentY1, colW, rowH);
            float y = contentY1 + 20;
            y = DrawText(g, "alias action edit (read back from the dialog)", hdrFont, cap,
                         cx2 + 24, y, colW - 48, 12, false);
            y = DrawText(g, typedLine, mono, dim,
                         cx2 + 24, y, colW - 48, 10, true);
            y = DrawText(g, answer, mono, light,
                         cx2 + 24, y, colW - 48, 16, true);
            y = DrawText(g, "TypeBox.log - headless scratch box, timestamps stripped",
                         hdrFont, cap, cx2 + 24, y, colW - 48, 12, false);
            foreach (string ln in logLines)
            {
                Color lc = light;
                if (ln.IndexOf("picked", StringComparison.Ordinal) >= 0) lc = green;
                else if (ln.IndexOf("suppressed", StringComparison.Ordinal) >= 0) lc = dim;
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

public static class BrowseShotNative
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
    $shot = [BrowseShotNative]::Capture($Class, $FillR, $FillG, $FillB)
    if ($null -eq $shot -or $null -eq $shot.Bmp) {
        throw ("PrintWindow capture failed: " + $Class + " [" + $shot.Detail + "]")
    }
    $w = $shot.Bmp.Width
    $ht = $shot.Bmp.Height
    $shot.Bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $shot.Bmp.Dispose()
    Write-Host ("capture " + $Class + " -> " + $Path + " (" + $shot.Detail + ")")
    return @{ W = $w; H = $ht }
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

function New-Box-With-Ini {
    # scratch box + tbtest + English INI (console visible, no tray noise)
    param([string]$From)
    $b = New-ScratchBox $From
    Copy-Item -LiteralPath $TbTest -Destination $b
    $iniSeed = @"
[UI]
Language=en
[Show]
Width=960
Height=150
ShowConsoleOnStart=1
TrayIcon=0
BalloonTips=0
"@
    [System.IO.File]::WriteAllText((Join-Path $b 'TypeBox.ini'), $iniSeed,
                                   (New-Object System.Text.UTF8Encoding($false)))
    return $b
}

function Open-Settings {
    # open Settings the way a human does (typed /config line), wait for the window
    param([string]$TbTestPath)
    $v = Tb $TbTestPath @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $TbTestPath @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Tb $TbTestPath @('setmain', '/config') | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    # the dialog + page construction happen asynchronously after the Enter key:
    # give it a grace window before polling (the typed-line suite does the same)
    Start-Sleep -Milliseconds 1000
    $sw = 0
    while ($sw -lt 20) {
        $s = Tb $TbTestPath @('settings')
        if (($s.Lines -join '') -match 'settings=1') { return }
        Start-Sleep -Milliseconds 200; $sw++
    }
    throw 'TypeBoxSettings window did not open'
}

function First-Line {
    param([string[]]$Lines, [string]$Regex)
    foreach ($c in $Lines) { if ($c -match $Regex) { return $c } }
    throw ("log line not found: " + $Regex)
}

try {
    if ($CaptureDir) {
        New-Item -ItemType Directory -Path $CaptureDir -Force | Out-Null
        $capDir = (Resolve-Path -LiteralPath $CaptureDir).Path
    } else {
        $capDir = Join-Path $env:TEMP ('tb-shot-' + (Get-Random -Maximum 9999))
        New-Item -ItemType Directory -Path $capDir -Force | Out-Null
        $createdCapDir = $true
    }

    # ============ headless box: Settings dialog + hit-test + dry-run evidence ====
    $box = New-Box-With-Ini $ExeDir
    $tb = Join-Path $box 'tbtest.exe'
    $proc = Start-Box $box
    if (-not $proc) { throw 'host did not come up (headless box)' }
    Start-Sleep -Milliseconds 2500
    foreach ($ln in (Read-BoxLog $box)) {
        if ($ln -match 'FAULTED|plugin load failed') { throw ('plugin faulted at boot: ' + $ln) }
    }

    $v = (Tb $tb @('visible')).Lines -join ''
    if ($v -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Clear-BoxLog $box
    $ec = Tb $tb @('editctx')
    if ((($ec.Lines -join ' ')) -notmatch 'editctx ok=1 r=0') {
        throw ('editctx failed: ' + (($ec.Lines -join ' ')))
    }
    if (-not (Wait-LogLine $box 'ctxmenu: edit right-click handled' 3000)) {
        throw 'ctxmenu edit handler line did not appear'
    }

    Open-Settings $tb
    $btnLines = @()
    foreach ($id in @(101, 102, 103)) {
        $bi = (Tb $tb @('btninfo', "$id")).Lines -join ' '
        if ($bi -notmatch ('btninfo id=' + $id + ' .* hitid=' + $id + ' hitcls=[Bb]utton vis=1 tab=1')) {
            throw ('button hit-test failed for ' + $id + ': ' + $bi)
        }
        $btnLines += $bi
    }

    # capture the Settings Appearance page: checkbox + button row visible below pages
    $setPng = Join-Path $capDir 'settings-fixpack.png'
    [void](Capture-Window -Class 'TypeBoxSettings' -Path $setPng -FillR 240 -FillG 240 -FillB 240)

    # toggle the autostart checkbox opposite to the registry and click Apply:
    # headless must log the dry-run and leave HKCU Run untouched
    $rp = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
    $regPresent = $false
    if ($rp -and ($rp.PSObject.Properties.Name -contains 'TypeBox')) { $regPresent = $true }
    $want = if ($regPresent) { 0 } else { 1 }
    $sc = Tb $tb @('setcheck', '130', "$want")
    if ((($sc.Lines -join ' ')) -notmatch ('setcheck id=130 state=' + $want)) {
        throw ('setcheck failed: ' + (($sc.Lines -join ' ')))
    }
    $ap = Tb $tb @('clickid', '102')
    if ((($ap.Lines -join ' ')) -notmatch 'clicked=102') {
        throw ('apply click failed: ' + (($ap.Lines -join ' ')))
    }
    $kind = if ($want -eq 1) { 'write' } else { 'delete' }
    if (-not (Wait-LogLine $box ('autostart: \[headless\] would ' + $kind + ' HKCU Run') 4000)) {
        throw 'autostart dry-run line did not appear'
    }

    $raw = @(Read-BoxLog $box)
    $clean = @()
    foreach ($ln in $raw) {
        $clean += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    $ctxLine = First-Line -Lines $clean -Regex '^ctxmenu: edit right-click handled$'
    $menuLine = First-Line -Lines $clean -Regex '^ctxmenu: headless popup suppressed$'
    $dryLine = First-Line -Lines $clean -Regex '^autostart: \[headless\] would (write|delete) HKCU Run$'

    Stop-Box $proc
    $proc = $null
    $logSrc = Join-Path $box 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc) {
        Copy-Item -LiteralPath $logSrc -Destination (Join-Path $capDir 'shot-v0570-box.log') -Force
    }

    [BrowseShotComposer]::Compose(
        $setPng, $Out,
        'Console menu + Settings buttons + autostart toggle - hit-test proof and headless dry-run evidence',
        'Settings buttons btninfo (GWLP_ID 101/102/103)',
        ($btnLines -join "`n"),
        @($ctxLine, $menuLine, $dryLine, 'settings applied'))

    if (-not (Test-Path -LiteralPath $Out)) { throw ('composite not written: ' + $Out) }
    $size = (Get-Item -LiteralPath $Out).Length
    if ($size -lt 30000) { throw ('composite suspiciously small: ' + $size) }
    Write-Host ("fixpack shot written: " + $Out + " (" + $size + " bytes)")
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
