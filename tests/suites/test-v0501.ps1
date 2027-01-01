# test-v0501.ps1 - v0.50.1 "headless law" wave suite.
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0501.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Proves the v0.50.1 headless law: under TYPEBOX_HEADLESS=1 every launch
# fallback of RunLine logs a strict "headless: would run/send (... suppressed)"
# line instead of starting anything. Pure ASCII on purpose (PS 5.1 reads
# non-BOM .ps1 files as ANSI).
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

function Dump-BoxTail {
    # last log lines into the FAIL detail so a dead host leaves evidence
    param([string]$BoxDir, [int]$N = 40)
    $lines = @(Read-BoxLog $BoxDir)
    return (($lines | Select-Object -Last $N) -join ' || ')
}

$guardBefore = Get-GuardPids
$boxPids = @()
$boxes = @()
$p4NewFiles = @()

Write-Host "== phase 0: clean headless boot =="
$box0 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box0
$tb0 = Join-Path $box0 'tbtest.exe'
$p0 = Start-Box $box0      # common.ps1: TYPEBOX_HEADLESS=1 + TB_QUIET=1
if (-not $p0) { Write-Host 'FAIL: host did not come up (phase 0)'; Summarize-Stand 'test-v0501' }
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

Write-Host "== phase 1: alias + sysalias suppression =="
$box1 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box1
$tb1 = Join-Path $box1 'tbtest.exe'
# [Aliases] syntax from main.cpp LoadAliases (lines 1115-1128): first '='
# splits name / action, both Trimmed; action=value when no legacy '|'.
# Name qaopen cannot collide with shipped plugin words. Action notepad never
# launches thanks to the headless gate.
# ~lock comes from the built-in [SysAliases] default table (main.cpp lines
# 1274-1283: ~lock => rundll32.exe user32.dll,LockWorkStation); no custom
# section is written so the guaranteed default row is used.
$ini1 = @(
    '[Aliases]',
    'qaopen=notepad'
)
Set-Content -LiteralPath (Join-Path $box1 'TypeBox.ini') -Value $ini1 -Encoding ASCII
$p1 = Start-Box $box1
if (-not $p1) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0501' }
$boxPids += [int]$p1.Id
$boxes += $box1
try {
    Clear-BoxLog $box1
    Run-MainLine $tb1 'qaopen'
    Assert-LogWait $box1 'headless: would run \(alias suppressed\)' 'p1_headless_alias_suppressed' 4000
    Assert-Log $box1 'alias started' 'p1_alias_started_absent' -Absent

    Run-MainLine $tb1 '~lock'
    Assert-LogWait $box1 'headless: would run \(sysalias suppressed\)' 'p1_headless_sysalias_suppressed' 4000
    Assert-Log $box1 'sysalias failed' 'p1_sysalias_failed_absent' -Absent
}
finally {
    Stop-Box $p1
}

Write-Host "== phase 2: websearch + snippet suppression =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
# [WebSearch] syntax from main.cpp LoadWebSearch (lines 334-357): Enable
# defaults to 1, row splits at '=', Trim both sides, template MUST start
# http:// or https:// (lines 339-341). qaweb kafka => rest non-empty matches
# the row (lines 3700-3717). The gate sits BEFORE LogInfo("websearch: ...")
# (line 3718), so no bare "websearch:" line may appear.
# [Snippets] syntax from main.cpp LoadSnippets (lines 1148-1169): row splits
# at first '=', name Trimmed, text raw with trailing spaces stripped.
$ini2 = @(
    '[WebSearch]',
    'qaweb=https://duckduckgo.com/?q=%s',
    '[Snippets]',
    'qasnip=qasnip text'
)
Set-Content -LiteralPath (Join-Path $box2 'TypeBox.ini') -Value $ini2 -Encoding ASCII
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0501' }
$boxPids += [int]$p2.Id
$boxes += $box2
try {
    Clear-BoxLog $box2
    Run-MainLine $tb2 'qaweb kafka'
    Assert-LogWait $box2 'headless: would run \(websearch suppressed\)' 'p2_headless_websearch_suppressed' 4000
    # launch signature only - the boot line "websearch: 3 keywords" (three
    # built-in g/yt/gh rows) is harmless info, NOT a launch record.
    Assert-Log $box2 'websearch: .* ->' 'p2_websearch_log_absent' -Absent

    Run-MainLine $tb2 'qasnip'
    Assert-LogWait $box2 'headless: would send \(snippet suppressed\)' 'p2_headless_snippet_suppressed' 4000
    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: url + email suppression =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-v0501' }
$boxPids += [int]$p3.Id
$boxes += $box3
try {
    Clear-BoxLog $box3
    # http://example.com hits LooksLikeUrl (main.cpp lines 720-723: http://,
    # https://, www.) after alias/sysalias/plugin/websearch/snippet miss.
    Run-MainLine $tb3 'http://example.com'
    Assert-LogWait $box3 'headless: would run \(url suppressed\)' 'p3_headless_url_suppressed' 4000

    # WHY qa.user@example.com reliably lands in the email branch: LooksLikeEmail
    # (main.cpp lines 726-729) requires '@' at index > 0, a '.' after '@' and no
    # space/tab; this string satisfies all three. LooksLikeUrl (lines 720-723)
    # rejects it because it has no http://, https:// or www. prefix; there is no
    # ':' so the websearch block (line 3700) is skipped, and no snippet/alias
    # row matches it. Thus the email branch (line 3744) is reached.
    Run-MainLine $tb3 'qa.user@example.com'
    Assert-LogWait $box3 'headless: would run \(email suppressed\)' 'p3_headless_email_suppressed' 4000
    Assert-Log $box3 'FAULTED' 'p3_no_fault_run' -Absent
}
finally {
    Stop-Box $p3
}

Write-Host "== phase 4: file + path + script suppression =="
$box4 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box4
$tb4 = Join-Path $box4 'tbtest.exe'
# [Path] syntax from main.cpp LoadEnvironment (lines 895-910): parseSection
# splits each row at '=' (line 883), key ignored, value Trimmed and split on
# ';' (line 899); a trailing backslash is stripped (line 904). Dir1=<box>\qapath
# makes the path branch (lines 3776-3782) probe <dir>\qatool.exe.
$ini4 = @(
    '[Path]',
    ('Dir1=' + (Join-Path $box4 'qapath'))
)
Set-Content -LiteralPath (Join-Path $box4 'TypeBox.ini') -Value $ini4 -Encoding ASCII

# Fixtures MUST exist before Start-Box: LoadScripts scans ExeDir()+"Scripts\*.*"
# once at startup (main.cpp line 425) and LoadEnvironment reads [Path] at
# startup, so creating the folder after boot would leave g_scripts empty.
$fixtureFile = Join-Path $box4 'qafile.txt'
$fixtureDir = Join-Path $box4 'qapath'
$fixtureTool = Join-Path $fixtureDir 'qatool.exe'
$fixtureScripts = Join-Path $box4 'Scripts'
$fixtureScript = Join-Path $fixtureScripts 'qahello.bat'
New-Item -ItemType Directory -Path $fixtureDir -Force | Out-Null
New-Item -ItemType Directory -Path $fixtureScripts -Force | Out-Null
Set-Content -LiteralPath $fixtureFile -Value 'qa fixture file' -Encoding ASCII
Set-Content -LiteralPath $fixtureTool -Value 'qa fixture exe stub' -Encoding ASCII
# Scripts\ scanning: LoadScripts reads ExeDir()+"Scripts\*.*" (line 425);
# allowed extensions are .bat/.cmd/.ps1/.py/.vbs/.vbe (line 433); command
# name is the file stem (line 437), so Scripts\qahello.bat => qahello.
Set-Content -LiteralPath $fixtureScript -Value '@echo off' -Encoding ASCII
$fixtures = @($fixtureFile, $fixtureTool, $fixtureScript)

$p4 = Start-Box $box4
if (-not $p4) { Write-Host 'FAIL: host did not come up (phase 4)'; Summarize-Stand 'test-v0501' }
$boxPids += [int]$p4.Id
$boxes += $box4
try {
    Assert-LogWait $box4 'TypeBox \d+\.\d+\.\d+ started;' 'p4_host_started' 8000

    # Snapshot after boot/fixtures, before probes: History.dat/Usage.dat and the
    # fixture paths are excluded from the new-file diff in phase 6. TypeBox.log
    # is already present here, so Clear-BoxLog recreating it is not "new".
    $filesBefore = @(Get-ChildItem -LiteralPath $box4 -Recurse |
        Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })

    Clear-BoxLog $box4
    # file branch: GetFileAttributesW(expanded) in main.cpp lines 3755-3756
    Run-MainLine $tb4 'qafile.txt'
    Assert-LogWait $box4 'headless: would run \(file suppressed\)' 'p4_headless_file_suppressed' 4000
    Assert-Log $box4 'file started' 'p4_file_started_absent' -Absent

    # path branch: kExts .exe/.bat/.cmd/.com (line 3778), cand = dir + word + ext
    Run-MainLine $tb4 'qatool'
    Assert-LogWait $box4 'headless: would run \(path suppressed\)' 'p4_headless_path_suppressed' 4000
    Assert-Log $box4 'path started' 'p4_path_started_absent' -Absent

    # script branch: FindScript(word) over Scripts\ (lines 3807-3847)
    Run-MainLine $tb4 'qahello'
    Assert-LogWait $box4 'headless: would run \(script suppressed\)' 'p4_headless_script_suppressed' 4000
    Assert-Log $box4 'script started' 'p4_script_started_absent' -Absent

    $filesAfter = @(Get-ChildItem -LiteralPath $box4 -Recurse |
        Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
    $p4NewFiles = @($filesAfter | Where-Object {
        $filesBefore -notcontains $_ -and
        $_ -notmatch '\\(History|Usage)\.dat$' -and
        $fixtures -notcontains $_ })
    Assert-Log $box4 'FAULTED' 'p4_no_fault_run' -Absent
}
finally {
    Stop-Box $p4
}

Write-Host "== phase 5: shell mode + stayawake suppression =="
$box5 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box5
$tb5 = Join-Path $box5 'tbtest.exe'
$p5 = Start-Box $box5
if (-not $p5) { Write-Host 'FAIL: host did not come up (phase 5)'; Summarize-Stand 'test-v0501' }
$boxPids += [int]$p5.Id
$boxes += $box5
try {
    Clear-BoxLog $box5
    # 'color' is not claimed by any plugin under TYPEBOX_HEADLESS=1, so the
    # host falls through to shell mode; the v0.50 gate (main.cpp lines 3860-3863)
    # must log "would run (shell mode suppressed)".
    Run-MainLine $tb5 'color'
    Assert-LogWait $box5 'headless: would run \(shell mode suppressed\)' 'p5_headless_shell_suppressed' 4000
    Assert-Log $box5 'FAULTED' 'p5_no_fault_run' -Absent

    # v0.50.1 stayawake gate: power command (SetThreadExecutionState) - the
    # host must refuse with a would-run log instead of touching the power
    # state. EXC_NONE lets the line fall through to the shell-mode refusal
    # (a second suppression line is expected there and is harmless); the
    # stayawake line above is the contract this wave owns.
    Run-MainLine $tb5 'stayawake off'
    Assert-LogWait $box5 'headless: would run \(stayawake suppressed\)' 'p5_headless_stayawake_suppressed' 4000
    Assert-Log $box5 'stayawake: on' 'p5_stayawake_state_absent' -Absent
}
finally {
    Stop-Box $p5
}

Write-Host "== phase 6: guards =="
# zero-launch-log guard: no launch evidence in ANY box log. The websearch
# signature is the launch form "<name> -> <url>"; the boot line
# "websearch: 3 keywords" (built-in g/yt/gh rows) is harmless info.
$launchHits = @()
foreach ($b in $boxes) {
    $launchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
}
Assert-Ok ($launchHits.Count -eq 0) 'p6_zero_launch_log' ('launch evidence: ' + ($launchHits -join ' || '))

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
Assert-Ok ($violations.Count -eq 0) 'p6_zero_new_pid' `
    ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))

# no new files in the fixture box beyond History.dat/Usage.dat and our fixtures
Assert-Ok ($p4NewFiles.Count -eq 0) 'p6_no_new_files' `
    ('newFiles: ' + ($p4NewFiles -join ','))

Summarize-Stand 'test-v0501'
