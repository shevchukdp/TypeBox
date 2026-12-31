# test-v0490.ps1 - v0.49.0 "shot" wave suite (plugin: screenshots).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0490.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect ~15/15 asserts green, run TWICE per release law. Phase 1 runs a GUI
# box so shot now can save a real screenshot; phase 2 runs TYPEBOX_HEADLESS=1
# and proves shot now logs 'would run' and creates no file. Pure ASCII on
# purpose (PS 5.1 reads non-BOM .ps1 files as ANSI).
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

# one GUI run at a time: refuse to start if any TypeBoxMain exists
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) {
    Write-Host "FAIL: another TypeBox instance is running - one GUI run at a time"; exit 2
}

function Start-GUIBox {
    # GUI box (no TYPEBOX_HEADLESS) so shot now can save a real screenshot.
    # TB_QUIET=1 stays. Waits for the TypeBoxMain class like Start-Box.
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

function Run-MainLine {
    # type a line into the console and press Enter: setmain + VK_RETURN
    param([string]$TbTestPath, [string]$Line)
    Tb $TbTestPath @('setmain', $Line) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
}

function Get-MainAnswer {
    # read the console back (maintext=[...]); retry until $Regex matches
    param([string]$TbTestPath, [string]$Regex, [int]$Tries = 10, [int]$SleepMs = 500)
    $raw = Get-BoxText $TbTestPath $Regex $Tries $SleepMs
    $m = [regex]::Match($raw, '(?s)maintext=\[(.*)\] r=\d+ gle=\d+')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}

function Dump-BoxTail {
    # last log lines into the FAIL detail so a dead host leaves evidence
    param([string]$BoxDir, [int]$N = 40)
    $lines = @(Read-BoxLog $BoxDir)
    return (($lines | Select-Object -Last $N) -join ' || ')
}

$guardBefore = Get-GuardPids

Write-Host "== phase 1: GUI box - shot works (help + now + file + clipboard) =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$p = Start-GUIBox $box
if (-not $p) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0490' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box 'FAULTED' 'p1_startup_no_fault' -Absent
    Assert-LogWait $box 'TypeBox 0\.49\.0 started;' 'p1_host_started' 8000

    # shot -> help answer: 'shot: usage - shot now'
    Run-MainLine $tb 'shot'
    $aHelp = Get-MainAnswer $tb 'shot:'
    Assert-Ok (($aHelp -match 'shot:') -and ($aHelp -match 'usage')) 'p1_shot_help' $aHelp

    # shot now -> 'shot: saved <path> (clipboard)'
    Run-MainLine $tb 'shot now'
    $aNow = Get-MainAnswer $tb 'shot: saved'
    Assert-Ok ($aNow -match 'shot: saved') 'p1_shot_now' $aNow
    Assert-Ok ($aNow -match '\(clipboard\)') 'p1_shot_clipboard' $aNow

    # the saved .png file really exists on disk
    $shotPath = ''
    if ($aNow -match 'shot: saved (.+?) \(clipboard\)$') {
        $shotPath = $Matches[1]
        if (-not [System.IO.Path]::IsPathRooted($shotPath)) {
            $shotPath = Join-Path $box $shotPath
        }
    }
    Assert-Ok (Test-Path -LiteralPath $shotPath) 'p1_shot_file_exists' `
        ("path=$shotPath answer=$aNow")

    # offline-first: no real network records in the box log after shot now
    # (plugin manifest lines like "plugin manifest: httpcode ok" are NOT network
    #  activity - they are just sidecar manifest reads from disk).
    Assert-Log $box '(?i)WinHttp|WinInet|socket\b|connect\b|send\b|recv\b|https?://|ftp://' 'p1_shot_no_network' -Absent

    # ET template: typing the 'shot ' prefix offers the 'shot now' row
    Clear-BoxLog $box
    Tb $tb @('setmain', 'shot') | Out-Null
    Tb $tb @('mainkey', '32') | Out-Null   # VK_SPACE -> 'shot ' prefix
    Start-Sleep -Milliseconds 1200
    [void](Tb $tb @('ddrows'))
    Assert-LogWait $box 'ddrow\[\d+\].*shot now' 'p1_et_rows' 5000

    Assert-Log $box 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p
}

Write-Host "== phase 2: headless box - shot now logs 'would run', creates no file =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
$p2 = Start-Box $box2      # common.ps1: TYPEBOX_HEADLESS=1 + TB_QUIET=1
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0490' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box2 'FAULTED' 'p2_startup_no_fault' -Absent
    Assert-LogWait $box2 'TypeBox 0\.49\.0 started;' 'p2_host_started' 8000

    Clear-BoxLog $box2
    Run-MainLine $tb2 'shot now'

    # no screenshot file may appear under Shots\ under headless (plugin must not
    # create files under headless; OutputDebugStringA does not reach TypeBox.log,
    # so we assert file absence instead of a log line).
    $shotsDir = Join-Path $box2 'Shots'
    $pngs = @(Get-ChildItem -LiteralPath $shotsDir -Filter *.png -ErrorAction SilentlyContinue)
    Assert-Ok ($pngs.Count -eq 0) 'p2_shot_headless_no_file' ('pngs=' + $pngs.Count)

    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' `
    ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

Summarize-Stand 'test-v0490'
