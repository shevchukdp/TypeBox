# test-aliases-browse.ps1 - Settings > Aliases Browse button suite.
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-aliases-browse.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: 25/25 asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch boxes, no modal file dialog and
# no real program launched. Pure ASCII on purpose (PS 5.1 reads non-BOM
# .ps1 files as ANSI); the Russian button label is built from UTF-16 units.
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

# Settings GWLP_IDs from src/main.cpp enum (append-only):
# IDB_AL_ADD=104, IDB_AL_BROWSE=127, IDB_OK=101, IDT_AL_NAME=128, IDT_AL_ACTION=129.
$idOk      = 101
$idAlAdd   = 104
$idBrowse  = 127
$idAlName  = 128
$idAlAction = 129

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

function Write-LangIni {
    param([string]$BoxDir, [string]$Lang)
    $ini = "[UI]`r`nLanguage=$Lang`r`n"
    [System.IO.File]::WriteAllText((Join-Path $BoxDir 'TypeBox.ini'), $ini,
        (New-Object System.Text.UTF8Encoding($false)))
}

$guardBefore = Get-GuardPids

Write-Host "== phase 1: RU label, injected path fills Action, Add + OK writes INI =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$validPath = Join-Path $box 'TypeBox.exe'
Write-LangIni $box 'ru'
$env:TYPEBOX_BROWSE_PATH = $validPath
$p = Start-Box $box
Remove-Item Env:TYPEBOX_BROWSE_PATH -ErrorAction SilentlyContinue
if (-not $p) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-aliases-browse' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box 'FAULTED' 'p1_no_faulted_startup' -Absent
    Start-TypingLine $tb
    Run-MainLine $tb '/config'
    Assert-Ok (Wait-Settings $tb) 'p1_settings_open' 'TypeBoxSettings window missing'

    Clear-BoxLog $box
    $obzor = -join @([char]0x041E, [char]0x0431, [char]0x0437, [char]0x043E, [char]0x0440)
    $label = Get-TbTextById $tb $idBrowse
    Assert-Ok ($label -eq $obzor) 'p1_button_label_ru' $label

    $r = Tb $tb @('clickid', "$idBrowse")
    Assert-Ok (($r.Lines -join '') -match 'clicked=127') 'p1_browse_click' (($r.Lines -join ''))
    Assert-Log $box ('browse: picked ' + [regex]::Escape($validPath)) 'p1_browse_log_picked'

    $actionText = Get-TbTextById $tb $idAlAction
    Assert-Ok ($actionText -eq $validPath) 'p1_action_filled' $actionText

    $r = Tb $tb @('settextid', "$idAlName", 'demo')
    Assert-Ok (($r.Lines -join '') -match 'set_id') 'p1_name_set' (($r.Lines -join ''))
    $r = Tb $tb @('clickid', "$idAlAdd")
    Assert-Ok (($r.Lines -join '') -match 'clicked=104') 'p1_add_click' (($r.Lines -join ''))
    $r = Tb $tb @('clickid', "$idOk")
    Assert-Ok (($r.Lines -join '') -match 'clicked=101') 'p1_ok_click' (($r.Lines -join ''))

    $iniRaw = Get-Content -LiteralPath (Join-Path $box 'TypeBox.ini') -Raw -Encoding UTF8
    Assert-Ok ($iniRaw -match ('demo\s*=\s*' + [regex]::Escape($validPath))) 'p1_ini_alias_path'
    Assert-Log $box 'FAULTED' 'p1_no_faulted_run' -Absent
}
finally {
    Remove-Item Env:TYPEBOX_BROWSE_PATH -ErrorAction SilentlyContinue
    Stop-Box $p
}

Write-Host "== phase 2: EN label, invalid injected path rejected, Action untouched =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
$badPath = Join-Path $box2 'missing.exe'
Write-LangIni $box2 'en'
$env:TYPEBOX_BROWSE_PATH = $badPath
$p2 = Start-Box $box2
Remove-Item Env:TYPEBOX_BROWSE_PATH -ErrorAction SilentlyContinue
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-aliases-browse' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box2 'FAULTED' 'p2_no_faulted_startup' -Absent
    Start-TypingLine $tb2
    Run-MainLine $tb2 '/config'
    Assert-Ok (Wait-Settings $tb2) 'p2_settings_open' 'TypeBoxSettings window missing'

    Clear-BoxLog $box2
    $label = Get-TbTextById $tb2 $idBrowse
    Assert-Ok ($label -eq 'Browse') 'p2_button_label_en' $label

    $r = Tb $tb2 @('clickid', "$idBrowse")
    Assert-Ok (($r.Lines -join '') -match 'clicked=127') 'p2_browse_click' (($r.Lines -join ''))
    Assert-Log $box2 ('browse: no file ' + [regex]::Escape($badPath)) 'p2_browse_log_no_file'

    $actionText = Get-TbTextById $tb2 $idAlAction
    Assert-Ok ($actionText -eq '') 'p2_action_untouched' $actionText
    Assert-Log $box2 'FAULTED' 'p2_no_faulted_run' -Absent
}
finally {
    Remove-Item Env:TYPEBOX_BROWSE_PATH -ErrorAction SilentlyContinue
    Stop-Box $p2
}

Write-Host "== phase 3: no env path under headless suppresses dialog =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
Write-LangIni $box3 'en'
Remove-Item Env:TYPEBOX_BROWSE_PATH -ErrorAction SilentlyContinue
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-aliases-browse' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box3 'FAULTED' 'p3_no_faulted_startup' -Absent
    Start-TypingLine $tb3
    Run-MainLine $tb3 '/config'
    Assert-Ok (Wait-Settings $tb3) 'p3_settings_open' 'TypeBoxSettings window missing'

    Clear-BoxLog $box3
    $r = Tb $tb3 @('clickid', "$idBrowse")
    Assert-Ok (($r.Lines -join '') -match 'clicked=127') 'p3_browse_click' (($r.Lines -join ''))
    Assert-Log $box3 'browse: \[headless\] dialog suppressed: \[Browse\] file chooser' 'p3_browse_log_suppressed'

    $actionText = Get-TbTextById $tb3 $idAlAction
    Assert-Ok ($actionText -eq '') 'p3_action_untouched' $actionText
    Assert-Log $box3 'FAULTED' 'p3_no_faulted_run' -Absent
}
finally {
    Remove-Item Env:TYPEBOX_BROWSE_PATH -ErrorAction SilentlyContinue
    Stop-Box $p3
}

$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

Summarize-Stand 'test-aliases-browse'
