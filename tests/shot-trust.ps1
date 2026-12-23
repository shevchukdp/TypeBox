# shot-trust.ps1 - v0.39.0 "trust" composite screenshot (docs/screenshots/trust.png).
#
# Runs on a Windows box (CI windows-latest or a local desktop) with the built
# host + 19 plugins + tbtest harness. Everything runs HEADLESS in a scratch
# box (TYPEBOX_HEADLESS=1, TB_QUIET=1): no real program is launched, no dialog
# is answered YES, no window surfaces on the human's screen. The three window
# panels are REAL PrintWindow captures of the headless host (console with a
# lying name typed, Settings > Execution with the Trusted field, console with
# a trusted file = green lamp); the three text panels are drawn from the real
# box log / console answer so every word on the image is evidence.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File tests\shot-trust.ps1 `
#       -ExeDir build -TbTest tests\harness\tbtest.exe -Out docs\screenshots\trust.png
#
# Optional -CaptureDir keeps the raw console1/settings/console3 PNGs.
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
if (-not $Out)     { $Out = Join-Path $repoRoot 'docs\screenshots\trust.png' }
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

public static class TrustShotComposer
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
        string console1Path, string settingsPath, string console3Path,
        string outPath, string lyingPath, string anatomySentence,
        string anatomyQuestion, string blockedLine, string checkAnswer,
        string checkTail, string missingLine, string trustedProbeLine,
        string[] logLines)
    {
        Color canvas = C(17, 19, 24), card = C(24, 26, 32);
        Color cap = C(150, 200, 255), light = C(240, 240, 240);
        Color dim = C(160, 170, 184), green = C(152, 201, 116);
        Color red = C(224, 108, 117), amber = C(224, 175, 104);

        Font capFont = new Font("Segoe UI", 24, FontStyle.Regular, GraphicsUnit.Pixel);
        Font hdrFont = new Font("Segoe UI", 22, FontStyle.Regular, GraphicsUnit.Pixel);
        Font mono = new Font("Consolas", 18, FontStyle.Regular, GraphicsUnit.Pixel);
        Font monoSmall = new Font("Consolas", 16, FontStyle.Regular, GraphicsUnit.Pixel);
        Font monoBold = new Font("Consolas", 20, FontStyle.Bold, GraphicsUnit.Pixel);
        Font monoLog = new Font("Consolas", 16, FontStyle.Regular, GraphicsUnit.Pixel);

        int W = 4660, margin = 40, gap = 40, colW = 1500;
        int capY1 = 36, contentY1 = 78, row1H = 300;
        int capY2 = contentY1 + row1H + 44;
        int contentY2 = capY2 + 42, row2H = 680;
        int H = contentY2 + row2H + 40;

        int cx1 = margin, cx2 = margin + colW + gap, cx3 = margin + 2 * (colW + gap);

        using (Bitmap bmp = new Bitmap(W, H, PixelFormat.Format24bppRgb))
        using (Graphics g = Graphics.FromImage(bmp))
        using (Image imgC1 = Image.FromFile(console1Path))
        using (Image imgSet = Image.FromFile(settingsPath))
        using (Image imgC3 = Image.FromFile(console3Path))
        {
            g.Clear(canvas);
            g.TextRenderingHint = TextRenderingHint.ClearTypeGridFit;
            g.InterpolationMode = InterpolationMode.HighQualityBicubic;

            // console captures are scaled to the 1500px column width
            int consH = (int)Math.Round(imgC1.Height * (1500.0 / imgC1.Width));
            int setH = 675;   // 800x675 precedent (first-run.png)
            int setW = (int)Math.Round(imgSet.Width * (double)setH / imgSet.Height);

            // ---- captions row 1
            DrawText(g, "lying name typed: report.pdf.exe - the console is ready to run it",
                     capFont, cap, cx1, capY1, colW, 0, false);
            DrawText(g, "anatomy warning (dialog copy): the LAST extension is the one Windows obeys",
                     capFont, cap, cx2, capY1, colW, 0, false);
            DrawText(g, "trusted folder: a file inside it burns the green lamp",
                     capFont, cap, cx3, capY1, colW, 0, false);

            // ---- panel 1: console with the lying path typed
            g.DrawImage(imgC1, new Rectangle(cx1, contentY1, 1500, consH));

            // ---- panel 2: anatomy block card
            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx2, contentY1, colW, row1H);
            float y = contentY1 + 20;
            y = DrawText(g, "TypeBox \u2014 hidden file type", hdrFont, cap,
                         cx2 + 24, y, colW - 48, 12, false);
            string body = lyingPath + "\r\n\r\n" + anatomySentence +
                          "\r\n\r\n" + anatomyQuestion;
            y = DrawText(g, body, mono, light, cx2 + 24, y, colW - 48, 14, true);
            y = DrawText(g, blockedLine, monoSmall, green, cx2 + 24, y, colW - 48, 0, true);
            if (y > contentY1 + row1H - 6)
                throw new InvalidOperationException("panel 2 card overflow: " + y);

            // ---- panel 3: trusted console + probe line
            int c3H = (int)Math.Round(imgC3.Height * (1500.0 / imgC3.Width));
            g.DrawImage(imgC3, new Rectangle(cx3, contentY1, 1500, c3H));
            DrawText(g, trustedProbeLine, mono, green, cx3, contentY1 + c3H + 10,
                     colW, 0, false);

            // ---- captions row 2
            DrawText(g, "Settings > Execution (found via search 'trusted'): Hygiene switch + Trusted folders field",
                     capFont, cap, cx1, capY2, colW, 0, false);
            DrawText(g, "/checkconfig audits the list: missing folders are named, not kept",
                     capFont, cap, cx2, capY2, colW, 0, false);
            DrawText(g, "probe verdicts on the real box log (headless suite evidence)",
                     capFont, cap, cx3, capY2, colW, 0, false);

            // ---- panel 4: real Settings capture
            g.DrawImage(imgSet, new Rectangle(cx1, contentY2, setW, setH));

            // ---- panel 5: /checkconfig card
            int p5H = 300;
            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx2, contentY2, colW, p5H);
            y = contentY2 + 20;
            y = DrawText(g, "/checkconfig  (console answer, read back from the edit)",
                         hdrFont, cap, cx2 + 24, y, colW - 48, 12, false);
            y = DrawText(g, checkAnswer, mono, light, cx2 + 24, y, colW - 48, 12, true);
            y = DrawText(g, checkTail, monoBold, green, cx2 + 24, y, colW - 48, 10, true);
            y = DrawText(g, missingLine, monoSmall, red, cx2 + 24, y, colW - 48, 0, true);
            if (y > contentY2 + p5H - 6)
                throw new InvalidOperationException("panel 5 card overflow: " + y);

            // ---- panel 6: real log verdicts card
            int p6H = 360;
            using (SolidBrush cb = new SolidBrush(card))
                g.FillRectangle(cb, cx3, contentY2, colW, p6H);
            y = contentY2 + 20;
            y = DrawText(g, "TypeBox.log - probe verdicts (headless, scratch box; timestamps stripped)",
                         hdrFont, cap, cx3 + 24, y, colW - 48, 12, false);
            foreach (string ln in logLines)
            {
                Color lc = light;
                if (ln.IndexOf("blocked hygiene", StringComparison.Ordinal) >= 0) lc = red;
                else if (ln.IndexOf("trust", StringComparison.Ordinal) >= 0) lc = green;
                else if (ln.IndexOf("danger:", StringComparison.Ordinal) >= 0) lc = amber;
                y = DrawText(g, ln, monoLog, lc, cx3 + 24, y, colW - 48, 5, true);
            }
            if (y > contentY2 + p6H - 6)
                throw new InvalidOperationException("panel 6 card overflow: " + y);

            string dir = System.IO.Path.GetDirectoryName(outPath);
            if (!String.IsNullOrEmpty(dir)) System.IO.Directory.CreateDirectory(dir);
            bmp.Save(outPath, ImageFormat.Png);
        }

        capFont.Dispose(); hdrFont.Dispose(); mono.Dispose();
        monoSmall.Dispose(); monoBold.Dispose(); monoLog.Dispose();
    }
}
'@

Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Imaging;
using System.Runtime.InteropServices;

public static class TrustShotNative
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
    $shot = [TrustShotNative]::Capture($Class, $FillR, $FillG, $FillB)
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
$proc = $null
$demoRoot = $null
$createdDemoRoot = $false
$capDir = $null
$createdCapDir = $false

try {
    # demo files: a lying name outside trusted roots + a real file inside one
    $demoRoot = 'C:\TypeBox-Shot'
    if (Test-Path -LiteralPath $demoRoot) {
        $demoRoot = 'C:\TypeBox-Shot-' + (Get-Random -Maximum 9999)
    }
    New-Item -ItemType Directory -Path $demoRoot | Out-Null
    $createdDemoRoot = $true
    $dl = Join-Path $demoRoot 'Downloads'
    $trusted = Join-Path $demoRoot 'Trusted'
    $missing = Join-Path $demoRoot 'Missing'
    New-Item -ItemType Directory -Path $dl | Out-Null
    New-Item -ItemType Directory -Path $trusted | Out-Null
    $lying = Join-Path $dl 'report.pdf.exe'
    Copy-Item -LiteralPath (Join-Path $env:windir 'System32\cmd.exe') -Destination $lying
    $trustedFile = Join-Path $trusted 'run.cmd'
    [System.IO.File]::WriteAllText($trustedFile, "@echo off`r`necho trusted demo`r`n",
                                   (New-Object System.Text.UTF8Encoding($false)))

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

    # demo INI: 960x150 console (scaled 1.56x in the composite = legible text
    # and lamp), English labels, no tray noise
    $iniSeed = @"
[UI]
Language=en
[Show]
Width=960
Height=150
ShowConsoleOnStart=1
TrayIcon=0
BalloonTips=0
[Security]
Hygiene=1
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
    function Type-Line {
        param([string]$Text)
        if ($Text.Length -lt 1) { throw 'empty line' }
        $head = $Text.Substring(0, $Text.Length - 1)
        $c = [string]$Text[$Text.Length - 1]
        # WM_KEYDOWN carries a virtual-key code: letters are uppercase VK codes
        # (a lowercase ASCII byte is a numpad VK, not the letter).
        if ($c -match '[a-z]') { $vk = [int][char]($c.ToUpperInvariant()) }
        elseif ($c -match '[A-Z0-9]') { $vk = [int][char]$c }
        else { throw ('Type-Line: last char has no plain VK: ' + $c) }
        Tb $tb @('setmain', $head) | Out-Null
        Tb $tb @('mainkey', "$vk") | Out-Null
        Start-Sleep -Milliseconds 400
        $mt = (Tb $tb @('maintext')).Lines -join "`n"
        if ($mt -notmatch '(?s)maintext=\[(.*)\] r=\d+ gle=') {
            throw ('maintext parse failed: ' + $mt)
        }
        if ($Matches[1] -cne $Text) {
            # keydown may insert the other letter case; keep the panel text exact
            Tb $tb @('setmain', $Text) | Out-Null
            Start-Sleep -Milliseconds 200
        }
    }

    # ---- panel 1: lying name typed (console visible, anchor classified)
    Ensure-Visible
    Type-Line $lying
    Start-Sleep -Milliseconds 900
    $con1 = Join-Path $capDir 'console1.png'
    [void](Capture-Window -Class 'TypeBoxMain' -Path $con1 -FillR 43 -FillG 38 -FillB 34)

    # ---- blocked Enter (headless = IDNO + logged anatomy; nothing launches)
    $guardBefore = Get-GuardPids
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    if (-not (Wait-LogLine $box 'security: blocked hygiene doubleext:' 4000)) {
        throw 'blocked-hygiene log line did not appear'
    }
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    if ($newCmd.Count -ne 0) { throw 'a real cmd process started during the shot' }

    # ---- probes: hygiene verdicts + danger list
    Tb $tb @('hygiene', $lying) | Out-Null
    Tb $tb @('hygienerlo', 'C:\Users\public\downloads\invoice') | Out-Null
    Tb $tb @('dangercheck') | Out-Null
    if (-not (Wait-LogLine $box 'danger: v39 bcd=1 nsh=1 rgim=1 msix=1 evt=1 ben=0' 4000)) {
        throw 'dangercheck verdict line did not appear'
    }

    # ---- panel 4: Settings > Execution with Trusted filled (2 roots)
    # Open via the real Settings search ("trusted"): the list shows the page
    # that is actually on screen (Execution), then the probe fills the field.
    Tb $tb @('setsearch', 'trusted') | Out-Null
    if (-not (Wait-LogLine $box 'setsearch: \d+ pages \(top=Execution\)' 4000)) {
        throw 'setsearch did not land on the Execution page'
    }
    $rootsArg = $trusted + ';' + $missing
    Tb $tb @('trustedit', $rootsArg) | Out-Null
    Start-Sleep -Milliseconds 900
    $setPng = Join-Path $capDir 'settings.png'
    [void](Capture-Window -Class 'TypeBoxSettings' -Path $setPng -FillR 240 -FillG 240 -FillB 240)
    Tb $tb @('okclick') | Out-Null
    if (-not (Wait-LogLine $box 'security: trusted list saved \(2 roots\)' 4000)) {
        throw 'trusted-list save log line did not appear'
    }
    $iniNow = Get-Content -LiteralPath (Join-Path $box 'TypeBox.ini') -Raw
    if ($iniNow -notmatch 'Trusted=[^\r\n]*;') { throw 'INI Trusted list not written with ;' }

    # ---- /reread refreshes the live roots
    Ensure-Visible
    Tb $tb @('setmain', '/reread') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Ensure-Visible

    # ---- panel 3: trusted file typed -> green lamp + probe line
    Type-Line $trustedFile
    Start-Sleep -Milliseconds 900
    Tb $tb @('trustlamp') | Out-Null
    if (-not (Wait-LogLine $box 'trust: roots=2 anchor=trusted' 4000)) {
        throw 'trustlamp anchor=trusted line did not appear'
    }
    $con3 = Join-Path $capDir 'console3.png'
    [void](Capture-Window -Class 'TypeBoxMain' -Path $con3 -FillR 43 -FillG 38 -FillB 34)

    # ---- /checkconfig answer (panel 5)
    Ensure-Visible
    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    if (-not (Wait-LogLine $box ('checkconfig: trusted path missing: ' + [regex]::Escape($missing)) 4000)) {
        throw 'checkconfig missing-trusted-path line did not appear'
    }
    $mt = Tb $tb @('maintext')
    $mtText = ($mt.Lines -join "`n")
    if ($mtText -notmatch '(?s)maintext=\[(.*)\] r=\d+ gle=') {
        throw ('maintext parse failed: ' + $mtText)
    }
    $ccAnswer = $Matches[1]
    if ($ccAnswer -notmatch 'trusted 2 \(1 missing, 0 broad\) \| hygiene on') {
        throw ('checkconfig answer did not carry the expected tail: ' + $ccAnswer)
    }
    if ($ccAnswer -notmatch 'trusted \d+ \(\d+ missing, \d+ broad\) \| hygiene \w+') {
        throw 'checkconfig tail regex failed'
    }
    $ccTail = $Matches[0]

    # ---- gather real log lines (timestamps stripped)
    $raw = @(Read-BoxLog $box)
    $clean = @()
    foreach ($ln in $raw) {
        $clean += ($ln -replace '^\[\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}\] \[[A-Z]+\] ', '')
    }
    function First-Line {
        param([string]$Regex)
        foreach ($c in $clean) { if ($c -match $Regex) { return $c } }
        throw ("log line not found: " + $Regex)
    }
    $blockedLine = First-Line '^security: blocked hygiene doubleext: '
    $missingLine = First-Line ('^checkconfig: trusted path missing: ' + [regex]::Escape($missing))
    $trustedProbeLine = First-Line '^trust: roots=2 anchor=trusted'

    $want = @(
        '^\[headless\] dialog suppressed: \[TypeBox\]',
        '^hygiene: risk=doubleext trusted=no ',
        '^hygiene: risk=bidi trusted=no ',
        '^security: blocked hygiene doubleext: ',
        '^security: trusted list saved \(2 roots\)',
        '^trust: roots=2 anchor=trusted',
        '^danger: v39 ',
        '^checkconfig: trusted path missing: '
    )
    $logLines = @()
    foreach ($w in $want) {
        $logLines += (First-Line $w)
    }

    Stop-Box $proc
    $proc = $null
    $logSrc = Join-Path $box 'TypeBox.log'
    if (Test-Path -LiteralPath $logSrc) {
        Copy-Item -LiteralPath $logSrc -Destination (Join-Path $capDir 'shot-box.log') -Force
    }

    [TrustShotComposer]::Compose(
        $con1, $setPng, $con3, $Out, $lying,
        'The last extension is the one Windows obeys - this name LOOKS like a document but its real type is executable.',
        'Run it anyway?',
        $blockedLine, $ccAnswer, $ccTail, $missingLine, $trustedProbeLine, $logLines)

    if (-not (Test-Path -LiteralPath $Out)) { throw ('composite not written: ' + $Out) }
    $size = (Get-Item -LiteralPath $Out).Length
    if ($size -lt 60000) { throw ('composite suspiciously small: ' + $size) }
    Write-Host ("trust shot written: " + $Out + " (" + $size + " bytes)")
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
    if ($createdDemoRoot -and $demoRoot -and (Test-Path -LiteralPath $demoRoot)) {
        Remove-Item -LiteralPath $demoRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($createdCapDir -and $capDir -and (Test-Path -LiteralPath $capDir)) {
        Remove-Item -LiteralPath $capDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}

