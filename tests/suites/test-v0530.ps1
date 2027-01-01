# test-v0530.ps1 - v0.53.0 Ctrl+Enter keep-open mode suite.
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0530.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Proves the v0.53.0 contract: Ctrl+Enter runs the typed line exactly like
# Enter, but the console STAYS VISIBLE (HideBox skipped) and logs
# "Ctrl+Enter: keep-open mode (console stays visible)"; plain Enter still clears
# the edit and HIDES the console (IsWindowVisible -> 0); plugin answers
# (EXC_PLUGIN, e.g. the hotkeys line) leave the console open regardless and log
# NO keep-open line; under headless the alias launch only logs
# "headless: would run (alias suppressed)" and nothing launches. Pure ASCII on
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

$guardBefore = Get-GuardPids
# snapshot -ExeDir before any run so phase 5 can prove nothing was created there
$exeDirBefore = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$boxPids = @()
$boxes = @()

Write-Host "== phase 0: clean headless boot =="
$box0 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box0
$tb0 = Join-Path $box0 'tbtest.exe'
$p0 = Start-Box $box0      # common.ps1: TYPEBOX_HEADLESS=1 + TB_QUIET=1
if (-not $p0) { Write-Host 'FAIL: host did not come up (phase 0)'; Summarize-Stand 'test-v0530' }
$boxPids += [int]$p0.Id
$boxes += $box0
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box0 'FAULTED' 'p0_startup_no_fault' -Absent
    Assert-LogWait $box0 'TypeBox \d+\.\d+\.\d+ started;' 'p0_host_started' 8000
}
finally {
    Stop-Box $p0
}

Write-Host "== phase 1: alias fixture + plain Enter hide path =="
$box1 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box1
$tb1 = Join-Path $box1 'tbtest.exe'
# carried from test-v0501 p1: [Aliases] qaopen=notepad => alias suppression.
# The probe launches nothing under TYPEBOX_HEADLESS=1.
$ini1 = @(
    '[Aliases]',
    'qaopen=notepad'
)
Set-Content -LiteralPath (Join-Path $box1 'TypeBox.ini') -Value $ini1 -Encoding ASCII
$p1 = Start-Box $box1
if (-not $p1) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0530' }
$boxPids += [int]$p1.Id
$boxes += $box1
try {
    Clear-BoxLog $box1
    # the box may boot hidden: make sure visible=1 before the plain-Enter run
    $v = Tb $tb1 @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb1 @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Run-MainLine $tb1 'qaopen'
    Assert-LogWait $box1 'headless: would run \(alias suppressed\)' 'p1_headless_alias_suppressed' 4000
    # plain Enter clears the edit and hides the console (HideBox)
    $v = Tb $tb1 @('visible')
    Assert-Ok (($v.Lines -join '') -match 'visible=0') 'p1_plain_enter_hides'
    Assert-Log $box1 'FAULTED' 'p1_no_fault_run' -Absent

    Write-Host "== phase 2: Ctrl+Enter keep-open mode (same box) =="
    Clear-BoxLog $box1
    # after plain Enter the console is hidden: re-show it first
    $v = Tb $tb1 @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb1 @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Tb $tb1 @('setmain', 'qaopen') | Out-Null
    Tb $tb1 @('mainkey', '13', 'ctrl') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-LogWait $box1 'Ctrl\+Enter: keep-open mode \(console stays visible\)' 'p2_keep_open_log' 4000
    $v = Tb $tb1 @('visible')
    Assert-Ok (($v.Lines -join '') -match 'visible=1') 'p2_keep_open_visible'
    Assert-LogWait $box1 'headless: would run \(alias suppressed\)' 'p2_keep_open_alias_suppressed' 4000

    Write-Host "== phase 3: plugin answer + Ctrl+Enter (EXC_PLUGIN, no keep-open log) =="
    Clear-BoxLog $box1
    Tb $tb1 @('setmain', 'hotkeys') | Out-Null
    Tb $tb1 @('mainkey', '13', 'ctrl') | Out-Null
    Start-Sleep -Milliseconds 900
    $ans = Get-MainAnswer $tb1 'hotkeys: summon'
    $fragsPlugin = @('summon F2', 'Ctrl+Enter keep-open')
    $badPlugin = @($fragsPlugin | Where-Object { -not $ans.Contains($_) })
    Assert-Ok ($badPlugin.Count -eq 0) 'p3_plugin_keep_open_cheatsheet' `
        ('missing=' + ($badPlugin -join ',') + ' maintext=[' + $ans + ']')
    Assert-Log $box1 'Ctrl\+Enter: keep-open' 'p3_plugin_no_keep_open_log' -Absent
    $v = Tb $tb1 @('visible')
    Assert-Ok (($v.Lines -join '') -match 'visible=1') 'p3_plugin_stays_visible'
}
finally {
    Stop-Box $p1
}

Write-Host "== phase 4: headless law after all runs =="
# launch signatures only - the boot line "websearch: 3 keywords" is harmless
# info, NOT a launch record (same guard as test-v0501 phase 6).
$launchHits = @((Read-BoxLog $box1) | Where-Object {
    $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
Assert-Ok ($launchHits.Count -eq 0) 'p4_headless_zero_launch_log' `
    ('launch evidence: ' + ($launchHits -join ' || '))

Write-Host "== phase 5: guards =="
# zero-launch-log guard: no launch evidence in ANY box log (clean boot,
# alias hide-path run, keep-open run, hotkeys plugin answer). The websearch
# signature is the launch form "<name> -> <url>"; the boot line
# "websearch: 3 keywords" is harmless info.
$allLaunchHits = @()
foreach ($b in $boxes) {
    $allLaunchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
}
Assert-Ok ($allLaunchHits.Count -eq 0) 'p5_zero_launch_log' ('launch evidence: ' + ($allLaunchHits -join ' || '))

# zero-new-PID guard: settle 2.5 s, then count only SURVIVING new PIDs.
# A real violation - the host or a plugin launching cmd/notepad - has a box PID
# as parent or the box path in its command line; that FAILS. Runner noise (dead
# parent, unrelated command line) is reported as a note and does not break the build.
Start-Sleep -Milliseconds 2500
$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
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
Assert-Ok ($violations.Count -eq 0) 'p5_zero_new_pid' `
    ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))

# no new files in -ExeDir after all runs (snapshot taken before phase 0)
$exeDirAfter = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$newExeFiles = @($exeDirAfter | Where-Object { $exeDirBefore -notcontains $_ })
Assert-Ok ($newExeFiles.Count -eq 0) 'p5_no_new_files' `
    ('newFiles: ' + ($newExeFiles -join ','))

Summarize-Stand 'test-v0530'
