# shot-wave.ps1 - generic composite screenshot for plugin-ladder waves.
#
# Runs headless on Windows with the built host + full roster + tbtest harness.
# It really types one plugin command, presses Enter, captures the live console
# window with PrintWindow, reads the plugin answer back from the main edit,
# gathers the manifest/handled/plugdebug log lines, and composes a two-panel
# image: left = real console capture, right = answer + TypeBox.log evidence.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tests\shot-wave.ps1 `
#       -ExeDir build -TbTest tests\harness\tbtest.exe -Wave v0400 `
#       -Word cron -Cmd "cron 0 3 * * 1" -Headline "cron wave - Mondays 03:00 + next 5 runs" `
#       -Out docs\screenshots\cron.png [-CaptureDir evidence\raw]
#
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI).
param(
    [string]$ExeDir,
    [string]$TbTest,
    [string]$Wave,
    [string]$Word,
    [string]$Cmd,
    [string]$Headline,
    [string]$Out,
    [string]$CaptureDir
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\common.ps1')

$repoRoot = Split-Path $PSScriptRoot -Parent
if (-not $ExeDir)  { $ExeDir = Join-Path $repoRoot 'build' }
if (-not $TbTest)  { $TbTest = Join-Path $repoRoot 'tests\harness\tbtest.exe' }
if (-not $Wave)    { $Wave = 'v0400' }
if (-not $Word)    { $Word = 'cron' }
if (-not $Cmd)     { $Cmd = 'cron 0 3 * * 1' }
if (-not $Headline) { $Headline = ($Word + ' wave - plugin answer + next runs') }
if (-not $Out)     { $Out = Join-Path $repoRoot ('docs\screenshots\' + $Word + '.png') }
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

public static class WaveShotComposer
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
        using (Image imgC = Image.FromFile(consolePath))
        {
            g.Clear(canvas);
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;

            int consH = (int)Math.Round(imgC.Height * (1400.0 / imgC.Width));

            DrawText(g, headline, capFont, cap, cx1, capY1, colW, 0, true);
            DrawText(g, "live edit readback + TypeBox.log evidence", capFont, cap,
                     cx2, capY1, colW, 0, true);

            g.DrawImage(imgC, new Rectangle(cx1, contentY1, colW, consH));
            DrawText(g, "real PrintWindow capture of the headless console after Enter",
                     mono, green, cx1, contentY1 + consH + 10, colW, 0, true);

            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx2, contentY1, colW, rowH);
            float y = contentY1 + 20;
            y = DrawText(g, "plugin answer (read back from the main edit)", hdrFont, cap,
                         cx2 + 24, y, colW - 48, 12, false);
            y = DrawText(g, "typed: " + typedLine, mono, dim,
                         cx2 + 24, y, colW - 48, 10, true);
            y = DrawText(g, answer, mono, light,
                         cx2 + 24, y, colW - 48, 16, true);
            y = DrawText(g, "TypeBox.log - headless scratch box, timestamps stripped",
                         hdrFont, cap, cx2 + 24, y, colW - 48, 12, false);
            foreach (string ln in logLines)
            {
                Color lc = light;
                if (ln.IndexOf("plugin manifest:", StringComparison.Ordinal) >= 0) lc = green;
                else if (ln.IndexOf("handled:", StringComparison.Ordinal) >= 0) lc = green;
                y = DrawText(g, ln, monoLog, lc,
                             cx2 + 24, y, colW - 48, 6, true);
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

public static class WaveShotNative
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
    $shot = [WaveShotNative]::Capture($Class, $FillR, $FillG, $FillB)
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
        New-Item -ItemType Directory -Path $capDir | Out-Null
        $createdCapDir = $true
    }

    $box = New-ScratchBox $ExeDir
    Copy-Item -LiteralPath $TbTest -Destination $box
    $tb = Join-Path $box 'tbtest.exe'

    $iniSeed = @"
[UI]
Language=en
[Show]
Width=960
Height=150
ShowConsoleOnStart=1
TrayIcon=0
BalloonTips=0
[Font]
Name=Courier New
Size=18
Bold=1
[Theme]
Name=cozy-dark
"@
    [System.IO.File]::WriteAllText((Join-Path $box 'TypeBox.ini'), $iniSeed,
                                   (New-Object System.Text.UTF8Encoding($false)))

    $proc = Start-Box $box
    if (-not $proc) { throw 'host did not come up' }
    Start-Sleep -Milliseconds 900

    function Ensure-Visible {
        $v = Tb $tb @('visible')
        if (($v.Lines -join '') -match 'visible=0') {
            Tb $tb @('hotkey') | Out-Null
            Start-Sleep -Milliseconds 700
        }
    }

    Ensure-Visible
    Tb $tb @('setmain', $Cmd) | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200

    $handledRegex = 'plugin: ' + [regex]::Escape($Word) + ' handled: ' + [regex]::Escape($Cmd)
    if (-not (Wait-LogLine $box $handledRegex 4000)) {
        throw ('plugin handled line did not appear: ' + $handledRegex)
    }

    $mt = Tb $tb @('maintext')
    $mtText = ($mt.Lines -join "`n")
    $m = [regex]::Match($mtText, '(?s)maintext=\[(.*)\] r=\d+ gle=\d+')
    if (-not $m.Success) { throw ('maintext parse failed: ' + $mtText) }
    $answer = $m.Groups[1].Value
    if (-not $answer) { throw 'plugin answer is empty in the main edit' }

    $conPng = Join-Path $capDir 'console.png'
    [void](Capture-Window -Class 'TypeBoxMain' -Path $conPng -FillR 43 -FillG 38 -FillB 34)

    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    if (-not (Wait-LogLine $box 'plugdebug: \d+ \|' 4000)) {
        throw 'plugdebug roster line did not appear'
    }

    $raw = @(Read-BoxLog $box)
    $clean = @()
    foreach ($ln in $raw) {
        $clean += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    if (@($clean | Where-Object { $_ -match 'FAULTED|plugin load failed' }).Count -gt 0) {
        throw 'FAULTED or plugin load failure present in the log'
    }
    function First-Line {
        param([string]$Regex)
        foreach ($c in $clean) { if ($c -match $Regex) { return $c } }
        throw ("log line not found: " + $Regex)
    }
    $manifestLine = First-Line ('^plugin manifest: ' + [regex]::Escape($Word) + ' ok ')
    $handledLine  = First-Line ('^plugin: ' + [regex]::Escape($Word) + ' handled: ')
    $pdLine       = First-Line '^/plugdebug: plugdebug: \d+ \|'
    $segMatch = [regex]::Match($pdLine, ([regex]::Escape($Word) + ' (?:ok|idle|FAULT) [^|]+'))
    if (-not $segMatch.Success) { throw ('plugdebug segment missing for ' + $Word + ': ' + $pdLine) }
    $seg = ($segMatch.Value).Trim()

    $logLines = @($manifestLine, $handledLine, ('plugdebug segment: ' + $seg))

    Stop-Box $proc
    $proc = $null
    $logSrc = Join-Path $box 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc) {
        Copy-Item -LiteralPath $logSrc -Destination (Join-Path $capDir ('shot-' + $Wave + '-box.log')) -Force
    }

    [WaveShotComposer]::Compose($conPng, $Out, $Headline, $Cmd, $answer, $logLines)

    if (-not (Test-Path -LiteralPath $Out)) { throw ('composite not written: ' + $Out) }
    $size = (Get-Item -LiteralPath $Out).Length
    if ($size -lt 30000) { throw ('composite suspiciously small: ' + $size) }
    Write-Host ("wave shot written: " + $Out + " (" + $size + " bytes)")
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
