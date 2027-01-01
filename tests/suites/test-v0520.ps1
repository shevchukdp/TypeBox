# test-v0520.ps1 - v0.52.0 "hotkeys" cheat-sheet suite (`hotkeys` utility word).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0520.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Proves the v0.52.0 contract: typing `hotkeys` in a headless scratch box puts
# ONE cheat-sheet line in the console edit (ShowAnswer, EXC_PLUGIN) and logs
# "hotkeys: cheat sheet shown"; extra words are ignored (same line); the word
# is a host word (host-word roster in tools/audit-words.ps1); neither run launches
# anything. Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 files as ANSI).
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
if (-not $p0) { Write-Host 'FAIL: host did not come up (phase 0)'; Summarize-Stand 'test-v0520' }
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

Write-Host "== phase 1: hotkeys typed line in fresh headless box =="
$box1 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box1
$tb1 = Join-Path $box1 'tbtest.exe'
$p1 = Start-Box $box1
if (-not $p1) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0520' }
$boxPids += [int]$p1.Id
$boxes += $box1
try {
    Clear-BoxLog $box1
    # hotkeys sets the console edit text to the single cheat-sheet line and logs
    # the same under "hotkeys: cheat sheet shown". Fresh box has no INI: the
    # hotkey falls back to the built-in default VK_F2 (no modifiers), and
    # headless mode never registers an OS hotkey.
    Run-MainLine $tb1 'hotkeys'
    $ans = Get-MainAnswer $tb1 'hotkeys: summon'

    # compound fragment asserts (4 groups covering all 12 expected fragments)
    $fragsSummon = @('hotkeys: summon F2', '[headless: not registered]')
    $badSummon = @($fragsSummon | Where-Object { -not $ans.Contains($_) })
    Assert-Ok ($badSummon.Count -eq 0) 'p1_hotkeys_summon_prefix' `
        ('missing=' + ($badSummon -join ',') + ' maintext=[' + $ans + ']')

    $fragsList = @('Alt+1..9 pick row', 'Enter run, Shift+Enter kills last alias',
        'Tab accept row / complete', 'Esc close list, then hide')
    $badList = @($fragsList | Where-Object { -not $ans.Contains($_) })
    Assert-Ok ($badList.Count -eq 0) 'p1_hotkeys_list_keys' `
        ('missing=' + ($badList -join ',') + ' maintext=[' + $ans + ']')

    $fragsRows = @('Up/Down rows or history', 'Home/End first/last row',
        'End or Right accept ghost')
    $badRows = @($fragsRows | Where-Object { -not $ans.Contains($_) })
    Assert-Ok ($badRows.Count -eq 0) 'p1_hotkeys_rows_keys' `
        ('missing=' + ($badRows -join ',') + ' maintext=[' + $ans + ']')

    $fragsCtrl = @('Ctrl+S star row', 'Ctrl+R history search (Esc leaves)',
        'full list: /help')
    $badCtrl = @($fragsCtrl | Where-Object { -not $ans.Contains($_) })
    Assert-Ok ($badCtrl.Count -eq 0) 'p1_hotkeys_ctrl_and_help' `
        ('missing=' + ($badCtrl -join ',') + ' maintext=[' + $ans + ']')

    Assert-LogWait $box1 'hotkeys: cheat sheet shown' 'p1_hotkeys_log_line' 4000
    Assert-Log $box1 'FAULTED' 'p1_no_fault_run' -Absent

    Write-Host "== phase 2: hotkeys foo bar (extra words ignored) =="
    # extra words after the word are ignored: the answer line stays the same
    Run-MainLine $tb1 'hotkeys foo bar'
    $ans2 = Get-MainAnswer $tb1 'hotkeys: summon'
    Assert-Ok ($ans2 -match 'hotkeys: summon') 'p2_extra_words_maintext' `
        ('maintext=[' + $ans2 + ']')
    Assert-Ok ($ans2.Contains('summon F2')) 'p2_extra_words_summon_f2' `
        ('maintext=[' + $ans2 + ']')
    Assert-Log $box1 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p1
}

Write-Host "== phase 3: hotkeys headless law after both runs =="
# launch signatures only - the boot line "websearch: 3 keywords" is harmless
# info, NOT a launch record (same guard as test-v0501 phase 6).
$hotkeysLaunchHits = @((Read-BoxLog $box1) | Where-Object {
    $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
Assert-Ok ($hotkeysLaunchHits.Count -eq 0) 'p3_hotkeys_zero_launch_log' `
    ('launch evidence: ' + ($hotkeysLaunchHits -join ' || '))

Write-Host "== phase 4: carried headless spot-probe =="
$box4 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box4
$tb4 = Join-Path $box4 'tbtest.exe'
# carried from test-v0501 p1: [Aliases] qaopen=notepad => alias suppression.
# The probe launches nothing under TYPEBOX_HEADLESS=1.
$ini4 = @(
    '[Aliases]',
    'qaopen=notepad'
)
Set-Content -LiteralPath (Join-Path $box4 'TypeBox.ini') -Value $ini4 -Encoding ASCII
$p4 = Start-Box $box4
if (-not $p4) { Write-Host 'FAIL: host did not come up (phase 4)'; Summarize-Stand 'test-v0520' }
$boxPids += [int]$p4.Id
$boxes += $box4
try {
    Clear-BoxLog $box4
    Run-MainLine $tb4 'qaopen'
    Assert-LogWait $box4 'headless: would run \(alias suppressed\)' 'p4_headless_alias_suppressed' 4000
    Assert-Log $box4 'alias started' 'p4_alias_started_absent' -Absent
    Assert-Log $box4 'FAULTED' 'p4_no_fault_run' -Absent
}
finally {
    Stop-Box $p4
}

Write-Host "== phase 5: guards =="
# zero-launch-log guard: no launch evidence in ANY box log (clean boot,
# hotkeys runs, probe). The websearch signature is the launch form "<name> -> <url>";
# the boot line "websearch: 3 keywords" is harmless info.
$launchHits = @()
foreach ($b in $boxes) {
    $launchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
}
Assert-Ok ($launchHits.Count -eq 0) 'p5_zero_launch_log' ('launch evidence: ' + ($launchHits -join ' || '))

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

Summarize-Stand 'test-v0520'
