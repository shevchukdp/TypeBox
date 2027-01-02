# shot-uxbatch.ps1 - v0.54.0 "UX batch wave" composite screenshot
# (docs/screenshots/shot-uxbatch.png).
#
# Runs on a Windows box with the built host + full 26-plugin roster + tbtest.
# THE GUI RUN: the left panel is a REAL PrintWindow capture of the TypeBox
# console showing /plugdebug (26 plugins). The right card is the REAL answer
# readback, the headless no-op log evidence from a TYPEBOX_HEADLESS=1
# scratch box (notepad.exe path runs suppressed, TrackPathUse never logs
# "alias suggestion"), and TypeBox.log evidence - every word on the image is
# evidence. Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI);
# headless uses no CJK.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tests\shot-uxbatch.ps1 `
#       -ExeDir build -TbTest tests\harness\tbtest.exe `
#       -Out docs\screenshots\shot-uxbatch.png [-CaptureDir evidence\raw-v0540]
param(
    [string]$ExeDir,
    [string]$TbTest,
    [string]$Out,
    [string]$CaptureDir
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\common.ps1')

$repoRoot = Split-Path $PSScriptRoot -Parent
# v0.55: read the version from VERSION instead of pinning 0.54.0, so the
# shared composite shot works for both the v0540 and v0550 waves.
$tbVer = (Get-Content (Join-Path $repoRoot 'VERSION') -Raw).Trim()
$verPattern = 'TypeBox ' + [regex]::Escape($tbVer) + ' started;'
if (-not $ExeDir)  { $ExeDir = Join-Path $repoRoot 'build' }
if (-not $TbTest)  { $TbTest = Join-Path $repoRoot 'tests\harness\tbtest.exe' }
if (-not $Out)     { $Out = Join-Path $repoRoot 'docs\screenshots\shot-uxbatch.png' }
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
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.Drawing.Text;
using System.IO;

public static class HeadlessComposer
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
        int capY1 = 34, contentY1 = 112, rowH = 680;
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
            DrawText(g, "main edit readback + headless no-op evidence + TypeBox.log", capFont, cap,
                     cx2, capY1, colW, 0, true);

            g.DrawImage(imgC, new Rectangle(cx1, contentY1, colW, consH));
            DrawText(g, "real PrintWindow capture of the TypeBox console after Enter - " +
                        "main edit shows the /plugdebug roster (26 plugins)",
                     mono, green, cx1, contentY1 + consH + 10, colW, 0, true);

            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx2, contentY1, colW, rowH);
            float y = contentY1 + 20;
            y = DrawText(g, "console main edit after /plugdebug (read back) + headless no-op evidence",
                         hdrFont, cap, cx2 + 24, y, colW - 48, 12, false);
            y = DrawText(g, "typed: " + typedLine, mono, dim,
                         cx2 + 24, y, colW - 48, 10, true);
            y = DrawText(g, answer, mono, light,
                         cx2 + 24, y, colW - 48, 16, true);
            y = DrawText(g, "TypeBox.log - GUI console + headless box, timestamps stripped",
                         hdrFont, cap, cx2 + 24, y, colW - 48, 12, false);
            foreach (string ln in logLines)
            {
                Color lc = light;
                if (ln.IndexOf("plugin manifest:", StringComparison.Ordinal) >= 0) lc = green;
                else if (ln.IndexOf("headless: would run", StringComparison.Ordinal) >= 0) lc = green;
                else if (ln.IndexOf("plugdebug segment:", StringComparison.Ordinal) >= 0) lc = green;
                else if (ln.IndexOf("TrackPathUse:", StringComparison.Ordinal) >= 0) lc = green;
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

public static class ShotNative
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
    $shot = [ShotNative]::Capture($Class, $FillR, $FillG, $FillB)
    if ($null -eq $shot -or $null -eq $shot.Bmp) {
        throw ("PrintWindow capture failed: " + $Class + " [" + $shot.Detail + "]")
    }
    $shot.Bmp.Save($Path, [System.Drawing.Imaging.ImageFormat]::Png)
    $shot.Bmp.Dispose()
    Write-Host ("capture " + $Class + " -> " + $Path + " (" + $shot.Detail + ")")
}

function Start-GUIBox {
    param([string]$BoxDir, [int]$TimeoutSec = 25)
    if (Test-Path Env:TYPEBOX_HEADLESS) { Remove-Item Env:TYPEBOX_HEADLESS }
    $env:TB_QUIET = '1'
    $tb = Join-Path $BoxDir 'tbtest.exe'
    $p = Start-Process -FilePath (Join-Path $BoxDir 'TypeBox.exe') -WorkingDirectory $BoxDir -PassThru
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if ($p.HasExited) { return $null }
        & $tb visible *> $null
        if ($LASTEXITCODE -ne 2) { return $p }
        Start-Sleep -Milliseconds 300
    }
    Stop-Box $p
    return $null
}

function First-Line {
    param([string[]]$Lines, [string]$Regex)
    foreach ($c in $Lines) { if ($c -match $Regex) { return $c } }
    throw ("log line not found: " + $Regex)
}

function Type-Line {
    param([string]$TbTestPath, [string]$Line, [int]$SleepMs = 1200)
    Tb $TbTestPath @('setmain', $Line) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds $SleepMs
}

function Clean-Log {
    param([string]$BoxDir)
    $clean = @()
    foreach ($ln in (Read-BoxLog $BoxDir)) {
        $clean += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    return $clean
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

    # ============ GUI box: real console capture (no TYPEBOX_HEADLESS) ======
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
"@
    [System.IO.File]::WriteAllText((Join-Path $box 'TypeBox.ini'), $iniSeed,
                                   (New-Object System.Text.UTF8Encoding($false)))
    if (Test-Path Env:TYPEBOX_HEADLESS) { Remove-Item Env:TYPEBOX_HEADLESS }
    $env:TB_QUIET = '1'
    $proc = Start-GUIBox $box
    if (-not $proc) { throw 'host did not come up' }
    Start-Sleep -Milliseconds 2500

    $rawBoot = @(Read-BoxLog $box)
    foreach ($ln in $rawBoot) {
        if ($ln -match 'FAULTED|plugin load failed') { throw 'plugin faulted at boot: ' + $ln }
    }
    if (-not (Wait-LogLine $box $verPattern 8000)) {
        throw 'the startup log line did not appear'
    }

    # type the first line: /plugdebug roster, then capture the real console
    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Type-Line $tb '/plugdebug'
    $mt = Tb $tb @('maintext')
    $mtText = ($mt.Lines -join "`n")
    $m = [regex]::Match($mtText, '(?s)maintext=\[(.*)\] r=\d+ gle=\d+')
    if (-not $m.Success) { throw ('maintext parse failed: ' + $mtText) }
    $answer = $m.Groups[1].Value
    if (-not $answer) { throw 'main edit answer is empty after /plugdebug' }
    if (-not ($answer -match 'plugdebug: 26 \|')) {
        throw ('answer does not contain plugdebug: 26 | : ' + $answer)
    }

    $conPng = Join-Path $capDir 'console-uxbatch.png'
    [void](Capture-Window -Class 'TypeBoxMain' -Path $conPng -FillR 43 -FillG 38 -FillB 34)

    # (no /checkconfig here: its head report goes to the console edit + a
    # MODAL dialog and never to TypeBox.log, and the modal blocks the read-back
    # - the composite does not consume it. L4_checkconfig coverage lives in
    # gate-v0540 via the proven Get-BoxText pattern.)

    Stop-Box $proc
    $proc = $null
    $logSrc = Join-Path $box 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc) {
        Copy-Item -LiteralPath $logSrc -Destination (Join-Path $capDir 'shot-uxbatch-box.log') -Force
    }

    $clean = Clean-Log $box
    $manifestLine = First-Line -Lines $clean -Regex ('^plugin manifest: color ok ')
    $pdLine = First-Line -Lines $clean -Regex '^/plugdebug: plugdebug: 26 \|'
    $segMatch = [regex]::Match($pdLine, 'color (?:ok|idle|FAULT) [^|]+')
    $seg = if ($segMatch.Success) { $segMatch.Value.Trim() } else { 'plugdebug color segment: not found' }

    # ============ headless box: real no-op evidence (v0.54 law) ==========
    $box2 = New-ScratchBox $ExeDir
    Copy-Item -LiteralPath $TbTest -Destination $box2
    $tb2 = Join-Path $box2 'tbtest.exe'
    $iniH = @"
[Aliases]
qa-alias-x=notepad.exe
"@
    [System.IO.File]::WriteAllText((Join-Path $box2 'TypeBox.ini'), $iniH,
                                   (New-Object System.Text.UTF8Encoding($false)))
    $proc2 = Start-Box $box2
    if (-not $proc2) { throw 'host did not come up (headless box)' }
    Start-Sleep -Milliseconds 2500
    foreach ($ln in (Read-BoxLog $box2)) {
        if ($ln -match 'FAULTED|plugin load failed') { throw 'plugin faulted at headless boot: ' + $ln }
    }
    if (-not (Wait-LogLine $box2 $verPattern 8000)) {
        throw 'headless startup log line did not appear'
    }
    for ($i = 1; $i -le 5; $i++) {
        Tb $tb2 @('setmain', 'C:\Windows\System32\notepad.exe') | Out-Null
        Tb $tb2 @('mainkey', '13') | Out-Null
        Start-Sleep -Milliseconds 900
    }
    if (-not (Wait-LogLine $box2 'headless: would run' 6000)) {
        throw 'headless path suppression line did not appear'
    }
    $sug = @(Read-BoxLog $box2 | Where-Object { $_ -match 'alias suggestion' })
    if ($sug.Count -ne 0) { throw 'TrackPathUse fired under headless (alias suggestion present) - v0.54 no-op law broken' }

    Stop-Box $proc2
    $proc2 = $null
    $logSrc2 = Join-Path $box2 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc2) {
        Copy-Item -LiteralPath $logSrc2 -Destination (Join-Path $capDir 'shot-uxbatch-headless-box.log') -Force
    }

    $clean2 = Clean-Log $box2
    $hlLine = $null
    try {
        $hlLine = First-Line -Lines $clean2 -Regex '^headless: would run \(file suppressed\)'
    } catch {
        $hlLine = First-Line -Lines $clean2 -Regex '^headless: would run'
    }

    $answerShow = if ($answer.Length -gt 500) { $answer.Substring(0, 500) + ' ...' } else { $answer }
    $logLines = @($manifestLine, ('plugdebug segment: ' + $seg), $hlLine,
                  'TrackPathUse: 5x path runs under headless -> 0 alias suggestions (no-op law)')

    [HeadlessComposer]::Compose($conPng, $Out,
        'UX batch wave - context-menu alias-from-line + Tab navigation + settings-dialog clamp + frequent-path alias suggestion (headless no-op) + distribution hygiene (no shipped INI)',
        '/plugdebug', $answerShow, $logLines)

    if (-not (Test-Path -LiteralPath $Out)) { throw ('composite not written: ' + $Out) }
    $size = (Get-Item -LiteralPath $Out).Length
    if ($size -lt 30000) { throw ('composite suspiciously small: ' + $size) }
    Write-Host ("shot composite written: " + $Out + " (" + $size + " bytes)")
    exit 0
}
catch {
    Write-Host ("FAIL: " + $_.Exception.Message)
    exit 1
}
finally {
    if ($proc)  { Stop-Box $proc }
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
