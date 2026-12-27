# test-v0460.ps1 - v0.46.0 "lang-console" wave suite ([Language] Console=, RI3 #222).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0460.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: 19/19 asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch boxes, no real program launched.
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI); the Russian
# literals are built from UTF-16 units.
param(
    [string]$ExeDir,
    [string]$TbTest
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\lib\common.ps1')

if (-not $ExeDir) {
    $ExeDir = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) 'build'
}
if (-not $TbTest) {
    $TbTest = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) 'tests\harness\tbtest.exe'
}
if (-not (Test-Path -LiteralPath (Join-Path $ExeDir 'TypeBox.exe'))) {
    Write-Host "FAIL: no TypeBox.exe under $ExeDir (build it first - RELEASE.md S1)"; exit 2
}
if (-not (Test-Path -LiteralPath $TbTest)) {
    Write-Host "FAIL: no tbtest.exe at $TbTest (build tests\harness\tbtest.c first)"; exit 2
}
if (-not (Test-Path -LiteralPath (Join-Path $ExeDir 'Plugins'))) {
    Write-Host "FAIL: no Plugins dir under $ExeDir"; exit 2
}

$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) {
    Write-Host "FAIL: another TypeBox instance is running - one GUI run at a time"; exit 2
}

# Settings GWLP_ID (aliases-browse suite): IDB_AL_BROWSE=127 - the Aliases-page
# Browse button, an EN/RU-localized SETTINGS surface that must NOT follow the
# console page language.
$idBrowse = 127

# RU literals from the i18n packs (UTF-16 units, ASCII-safe script):
#  «Внутренние команды:» = RU help_head (the /help console answer head)
$ruHelpHead = -join @([char]0x0412, [char]0x043D, [char]0x0443, [char]0x0442,
    [char]0x0440, [char]0x0435, [char]0x043D, [char]0x043D, [char]0x0438,
    [char]0x0435, [char]0x0020, [char]0x043A, [char]0x043E, [char]0x043C,
    [char]0x0430, [char]0x043D, [char]0x0434, [char]0x044B, [char]0x003A)
#  «Обзор» = RU Browse button label (settings surface)
$ruObzor = -join @([char]0x041E, [char]0x0431, [char]0x0437, [char]0x043E, [char]0x0440)

function Start-TypingLine {
    param([string]$TbTestPath)
    $v = Tb $TbTestPath @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $TbTestPath @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
}

function Run-MainLine {
    param([string]$TbTestPath, [string]$Line)
    Tb $TbTestPath @('setmain', $Line) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
}

function Wait-Settings {
    param([string]$TbTestPath, [int]$TimeoutMs = 4000)
    $deadline = (Get-Date).AddMilliseconds($TimeoutMs)
    while ((Get-Date) -lt $deadline) {
        $s = Tb $TbTestPath @('settings')
        if (($s.Lines -join '') -match 'settings=1') { return $true }
        Start-Sleep -Milliseconds 150
    }
    return $false
}

function Get-TbTextById {
    # .NET redirect with explicit UTF-8 decoding avoids PS 5.1 console encoding
    # turning Cyrillic into mojibake.
    param([string]$TbTestPath, [int]$Id)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $TbTestPath
    $psi.Arguments = 'gettextid ' + "$Id"
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.StandardOutputEncoding = New-Object System.Text.UTF8Encoding($false)
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()
    $line = $proc.StandardOutput.ReadToEnd().Trim()
    $proc.WaitForExit()
    if ($proc.ExitCode -ne 0) { return '' }
    if ($line -match '^textid=\[(.*)\] r=\d+$') { return $Matches[1] }
    return ''
}

function Get-MainTextUtf8 {
    # maintext via .NET redirect with explicit UTF-8 decoding: PS 5.1 decodes
    # native-command output with the console code page, which would mangle the
    # Cyrillic RU answer (same lesson as the v0.45 Get-TbTextById).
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

function Get-MainAnswerUtf8 {
    param([string]$TbTestPath, [string]$Regex, [int]$Tries = 8, [int]$SleepMs = 500)
    for ($i = 0; $i -lt $Tries; $i++) {
        $t = Get-MainTextUtf8 $TbTestPath
        if ($t -match $Regex) { return $t }
        Start-Sleep -Milliseconds $SleepMs
    }
    return (Get-MainTextUtf8 $TbTestPath)
}

function Write-LangIni {
    # $ConsoleLang empty = no [Language] section at all (the inherit case)
    param([string]$BoxDir, [string]$UiLang, [string]$ConsoleLang = '')
    $ini = "[UI]`r`nLanguage=$UiLang`r`n"
    if ($ConsoleLang) { $ini += "[Language]`r`nConsole=$ConsoleLang`r`n" }
    [System.IO.File]::WriteAllText((Join-Path $BoxDir 'TypeBox.ini'), $ini,
        (New-Object System.Text.UTF8Encoding($false)))
}

$guardBefore = Get-GuardPids

Write-Host "== phase 1: UI=en + Console=ru -> console page RU, settings stay EN =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
Write-LangIni $box 'en' 'ru'
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0460' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box 'FAULTED' 'p1_startup_no_fault' -Absent
    Start-TypingLine $tb
    Run-MainLine $tb '/help'
    $ans = Get-MainAnswerUtf8 $tb ([regex]::Escape($ruHelpHead))
    Assert-Ok ($ans -match [regex]::Escape($ruHelpHead)) 'p1_console_ru' $ans
    Run-MainLine $tb '/config'
    Assert-Ok (Wait-Settings $tb) 'p1_settings_open' 'TypeBoxSettings window missing'
    $label = Get-TbTextById $tb $idBrowse
    Assert-Ok ($label -eq 'Browse') 'p1_settings_label_en' $label
    Assert-Log $box 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p
}

Write-Host "== phase 2: UI=ru, no [Language] section -> everything inherits RU =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
Write-LangIni $box2 'ru'
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0460' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box2 'FAULTED' 'p2_startup_no_fault' -Absent
    Start-TypingLine $tb2
    Run-MainLine $tb2 '/help'
    $ans2 = Get-MainAnswerUtf8 $tb2 ([regex]::Escape($ruHelpHead))
    Assert-Ok ($ans2 -match [regex]::Escape($ruHelpHead)) 'p2_console_inherits_ru' $ans2
    Run-MainLine $tb2 '/config'
    Assert-Ok (Wait-Settings $tb2) 'p2_settings_open' 'TypeBoxSettings window missing'
    $label2 = Get-TbTextById $tb2 $idBrowse
    Assert-Ok ($label2 -eq $ruObzor) 'p2_settings_label_ru' $label2
    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: UI=en + Console=xx (unknown code) -> console EN + log-once =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
Write-LangIni $box3 'en' 'xx'
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-v0460' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box3 'FAULTED' 'p3_startup_no_fault' -Absent
    Assert-Log $box3 '\[Language\] Console=xx unknown code, inherited global language' 'p3_unknown_log_once'
    Start-TypingLine $tb3
    Run-MainLine $tb3 '/help'
    $ans3 = Get-MainAnswerUtf8 $tb3 'Internal commands:'
    Assert-Ok ($ans3 -match 'Internal commands:') 'p3_console_en_fallback' $ans3
    Assert-Log $box3 'FAULTED' 'p3_no_fault_run' -Absent
}
finally {
    Stop-Box $p3
}

Write-Host "== phase 4: UI=ru + Console=ru -> RU everywhere, no unknown-code log =="
$box4 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box4
$tb4 = Join-Path $box4 'tbtest.exe'
Write-LangIni $box4 'ru' 'ru'
$p4 = Start-Box $box4
if (-not $p4) { Write-Host 'FAIL: host did not come up (phase 4)'; Summarize-Stand 'test-v0460' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box4 'FAULTED' 'p4_startup_no_fault' -Absent
    Start-TypingLine $tb4
    Run-MainLine $tb4 '/help'
    $ans4 = Get-MainAnswerUtf8 $tb4 ([regex]::Escape($ruHelpHead))
    Assert-Ok ($ans4 -match [regex]::Escape($ruHelpHead)) 'p4_console_ru_explicit' $ans4
    Assert-Log $box4 'unknown code, inherited global language' 'p4_no_unknown_log' -Absent
    Assert-Log $box4 'FAULTED' 'p4_no_fault_run' -Absent
}
finally {
    Stop-Box $p4
}

$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

Summarize-Stand 'test-v0460'
