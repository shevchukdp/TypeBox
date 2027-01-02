# test-v0550.ps1 - v0.55.0 "jumpto + quicksearch" headless-safety suite.
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0550.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Proves the v0.55.0 contract: the jumpto dialog fill and --add= alias writer must NEVER write or touch another process under TYPEBOX_HEADLESS=1; the /quicksearch command is a pure read. Legacy v0.54 contract: the new frequent-path alias suggestion
# (TrackPathUse) must NEVER fire under TYPEBOX_HEADLESS=1. The suite types a
# path-like line five times and asserts the log shows NO "alias suggestion"
# line, while the line WAS processed and suppressed (headless: would run).
# Plus the standard headless guards: zero launch evidence in any box log,
# zero new cmd/notepad PIDs attributable to the boxes, no new files in
# -ExeDir. Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 files as ANSI).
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

$guardBefore = Get-GuardPids
# snapshot -ExeDir before any run so the no-new-files guard can prove nothing was created there
$exeDirBefore = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$boxPids = @()
$boxes = @()

Write-Host "== phase 0: clean headless boot =="
$box0 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box0
$tb0 = Join-Path $box0 'tbtest.exe'
$p0 = Start-Box $box0      # common.ps1: TYPEBOX_HEADLESS=1 + TB_QUIET=1
if (-not $p0) { Write-Host 'FAIL: host did not come up (phase 0)'; Summarize-Stand 'test-v0550' }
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

Write-Host "== phase 1: TrackPathUse headless no-op (v0.54 law) =="
$box1 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box1
$tb1 = Join-Path $box1 'tbtest.exe'
$p1 = Start-Box $box1
if (-not $p1) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0550' }
$boxPids += [int]$p1.Id
$boxes += $box1
try {
    Clear-BoxLog $box1
    # the box may boot hidden: make sure visible=1 before the path-line runs
    $v = Tb $tb1 @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb1 @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    # type the same path-like line five times: the frequent-path tracker must
    # stay a no-op under headless and never log an alias suggestion
    for ($i = 1; $i -le 5; $i++) {
        Tb $tb1 @('setmain', 'C:\Windows\System32\notepad.exe') | Out-Null
        Tb $tb1 @('mainkey', '13') | Out-Null
        Start-Sleep -Milliseconds 900
    }
    Assert-Log $box1 'alias suggestion' 'p1_trackpathuse_headless_noop' -Absent
    # poll: the 5th run's suppression line is written async after its mainkey
    Assert-LogWait $box1 'headless: would run' 'p1_path_line_suppressed' 4000
    Assert-Log $box1 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p1
}


Write-Host "== phase 2: v0.55 jumpto / quicksearch / --add= headless laws =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0550' }
$boxPids += [int]$p2.Id
$boxes += $box2
try {
    Start-Sleep -Milliseconds 2500
    Clear-BoxLog $box2
    # jumpto <path>: must dry-run ("would fill"), never enumerate windows / WM_SETTEXT
    Tb $tb2 @('setmain', 'jumpto C:\Windows\System32\notepad.exe') | Out-Null
    Tb $tb2 @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $box2 'headless: would fill C:\\Windows\\System32\\notepad\.exe' 'p2_jumpto_would_fill'
    Assert-Log $box2 'jumpto: filled' 'p2_jumpto_no_cross_process' -Absent

    # --add=<target>: must dry-run ("would add"), never write TypeBox.ini
    Tb $tb2 @('setmain', '--add=C:\Windows\System32\notepad.exe') | Out-Null
    Tb $tb2 @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $box2 'add: \[headless\] would add alias' 'p2_add_would_add'
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box2 'TypeBox.ini'))) 'p2_add_no_ini_write'

    # /quicksearch <text>: pure read, answers in the console line
    Tb $tb2 @('setmain', '/quicksearch cal') | Out-Null
    Tb $tb2 @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $box2 'quicksearch: cal ->' 'p2_quicksearch_read_only'
    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: guards =="

# zero-launch-log guard: no launch evidence in ANY box log (clean boot,
# five path-line runs). The websearch signature is the launch form
# "<name> -> <url>"; the boot line "websearch: 3 keywords" is harmless info.
$allLaunchHits = @()
foreach ($b in $boxes) {
    $allLaunchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
}
Assert-Ok ($allLaunchHits.Count -eq 0) 'p2_zero_launch_log' ('launch evidence: ' + ($allLaunchHits -join ' || '))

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
Assert-Ok ($violations.Count -eq 0) 'p2_zero_new_pid' `
    ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))

# no new files in -ExeDir after all runs (snapshot taken before phase 0)
$exeDirAfter = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$newExeFiles = @($exeDirAfter | Where-Object { $exeDirBefore -notcontains $_ })
Assert-Ok ($newExeFiles.Count -eq 0) 'p2_no_new_files' `
    ('newFiles: ' + ($newExeFiles -join ','))

Summarize-Stand 'test-v0550'
