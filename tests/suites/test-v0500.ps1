# test-v0500.ps1 - v0.50.0 "color" wave suite (plugin: color screen picker).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0500.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect ~15/15 asserts green, run TWICE per release law. Phase 1 runs a GUI
# box so `color` can read the pixel under the cursor; phase 2 runs
# TYPEBOX_HEADLESS=1 and proves color logs nothing to the network and creates
# no files. Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 files as ANSI).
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
    # GUI box (no TYPEBOX_HEADLESS) so color can read the pixel under cursor.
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

Write-Host "== phase 1: GUI box - cursor pixel + hex chip + ET rows =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$p = Start-GUIBox $box
if (-not $p) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0500' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box 'FAULTED' 'p1_startup_no_fault' -Absent
    Assert-LogWait $box 'TypeBox 0\.50\.0 started;' 'p1_host_started' 8000

    # color with invalid hex -> help: 'color: usage: color | color #RRGGBB'
    Run-MainLine $tb 'color #ZZZZZZ'
    $aHelp = Get-MainAnswer $tb 'color:'
    Assert-Ok (($aHelp -match 'color:') -and ($aHelp -match 'usage')) 'p1_color_help' $aHelp

    # color (no args) -> 'color: #RRGGBB (R,G,B) at X,Y'
    Run-MainLine $tb 'color'
    $aCursor = Get-MainAnswer $tb 'color:'
    Assert-Ok ($aCursor -match 'color: #[0-9A-F]{6} \(\d+,\d+,\d+\) at \d+,\d+') 'p1_color_cursor' $aCursor

    # color #FF0000 -> 'color #FF0000: RGB(255,0,0)'
    Run-MainLine $tb 'color #FF0000'
    $aHex = Get-MainAnswer $tb 'color #FF0000:'
    Assert-Ok ($aHex -eq 'color #FF0000: RGB(255,0,0)') 'p1_color_hex' $aHex

    # offline-first: no network records in the box log after color in GUI
    # (the manifest line "plugin manifest: httpcode ok" is NOT a network record
    # - the bare 'http' substring must not match; same narrowing as
    # test-v0490 p1_shot_no_network)
    Assert-Log $box '(?i)WinHttp|WinInet|socket\b|connect\b|send\b|recv\b|https?://|ftp://' 'p1_color_no_network' -Absent

    # ET templates: typing the 'color ' prefix offers the 'color #RRGGBB' row
    Clear-BoxLog $box
    Tb $tb @('setmain', 'color') | Out-Null
    Tb $tb @('mainkey', '32') | Out-Null   # VK_SPACE -> 'color ' prefix
    Start-Sleep -Milliseconds 1200
    [void](Tb $tb @('ddrows'))
    Assert-LogWait $box 'ddrow\[\d+\].*color' 'p1_color_et_rows' 5000

    Assert-Log $box 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p
}

Write-Host "== phase 2: headless box - color logs nothing, creates no files =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
$p2 = Start-Box $box2      # common.ps1: TYPEBOX_HEADLESS=1 + TB_QUIET=1
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0500' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box2 'FAULTED' 'p2_startup_no_fault' -Absent
    Assert-LogWait $box2 'TypeBox 0\.50\.0 started;' 'p2_host_started' 8000

    # file snapshot before the color probes: headless color must create nothing
    $filesBefore = @(Get-ChildItem -LiteralPath $box2 -Recurse |
        Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })

    Clear-BoxLog $box2
    Run-MainLine $tb2 'color'
    Run-MainLine $tb2 'color #FF0000'

    # v0.50 headless law (host side): the shell-mode fallback must log
    # "would run (shell mode suppressed)" instead of executing cmd.exe /c
    Assert-LogWait $box2 'headless: would run \(shell mode suppressed\)' 'p2_headless_shell_suppressed' 4000

    # headless color: no network records, no new files (plugin returns TbNoRun
    # under TYPEBOX_HEADLESS=1 and never touches the screen or the disk).
    # History.dat / Usage.dat are the host's OWN usage bookkeeping (SaveHistory/
    # SaveUsage write them whenever a line is submitted) - not plugin output.
    $netHits = @((Read-BoxLog $box2) | Where-Object { $_ -match '(?i)WinHttp|WinInet|socket\b|connect\b|send\b|recv\b|https?://|ftp://' })
    $filesAfter = @(Get-ChildItem -LiteralPath $box2 -Recurse |
        Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
    $newFiles = @($filesAfter | Where-Object {
        $filesBefore -notcontains $_ -and $_ -notmatch '\\(History|Usage)\.dat$' })
    Assert-Ok (($netHits.Count -eq 0) -and ($newFiles.Count -eq 0)) 'p2_color_no_fault' `
        ('netHits: ' + ($netHits -join ',') + ' newFiles: ' + ($newFiles -join ','))

    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

# v0.50 zero-launch law, precise part: the host logs EVERY launch it performs
# (alias started / path started / script started / websearch). The color probes
# must leave none of those lines in the box logs. (The machine-wide PID scan
# below is the blunt belt-and-suspenders part; the GitHub runner emits
# unattributable cmd.exe housekeeping that died the strict guard - tag runs
# 52998931818 and 53010444166 each saw one surviving cmd per suite run with a
# dead parent and no connection to the box.)
$launchHits = @()
foreach ($b in @($box, $box2)) {
    $launchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch:' })
}
Assert-Ok ($launchHits.Count -eq 0) 'zero_launch_log' ('launch evidence: ' + ($launchHits -join ' || '))

# v0.50 guard refinement: settle 2.5 s, then count only SURVIVING new PIDs.
# A real violation - the host or a plugin launching cmd/notepad - has the box
# (TypeBox.exe, PID recorded below) as parent or the box path in its command
# line; that FAILS. Runner noise (dead parent, unrelated command line) is
# reported as a note and does not break the build.
Start-Sleep -Milliseconds 2500
$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
$boxPids = @()
if ($p)  { $boxPids += [int]$p.Id }
if ($p2) { $boxPids += [int]$p2.Id }
$violations = @()
$notes = @()
foreach ($procId in (@($newCmd) + @($newNotepad))) {
    $alive = @(Get-Process -Id $procId -ErrorAction SilentlyContinue)
    if ($alive.Count -eq 0) { continue }
    $cli = ''; $ppid = 0
    try {
        $w = Get-WmiObject Win32_Process -Filter "ProcessId=$procId" -ErrorAction SilentlyContinue
        if ($w) { $cli = [string]$w.CommandLine; $ppid = [int]$w.ParentProcessId }
    } catch { }
    $detail = ('pid=' + $procId + ' cmd=[' + $cli + '] parent=' + $ppid)
    if (($boxPids -contains $ppid) -or ($cli -match 'tb-qa-|TypeBox|tbtest')) {
        $violations += $detail
    } else {
        $notes += $detail
        Write-Host ('GUARD-NOTE (unattributable process, runner noise?): ' + $detail)
    }
}
Assert-Ok ($violations.Count -eq 0) 'zero_new_pid' `
    ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))

Summarize-Stand 'test-v0500'
