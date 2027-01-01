# test-v0510.ps1 - v0.51.0 "perf" wave suite (--perf self-test + /perf command).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0510.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Proves the v0.51.0 perf report card: `TypeBox.exe --perf` boots headless,
# prints the 10-line card to stdout and exits 0 iff all 6 gates pass; `/perf`
# in a headless box answers the flattened card and logs "/perf: ..."; neither
# surface launches anything. Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1
# files as ANSI).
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

function Get-PerfMetricNum {
    # parsed integer metric from the --perf stdout card; missing/n/a -> $null
    param([hashtable]$Map, [string]$Key)
    if (-not $Map.ContainsKey($Key)) { return $null }
    $v = [string]$Map[$Key]
    if ($v -eq '' -or $v -eq 'n/a') { return $null }
    if ($v -match '^-?\d+$') { return [int]$v }
    return $null
}

$guardBefore = Get-GuardPids
# snapshot -ExeDir before any run so phase 6 can prove nothing was created there
$exeDirBefore = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$boxPids = @()
$boxes = @()

# repo VERSION pin: template computes the repo root with Split-Path PSScriptRoot;
# the template has no VERSION read, so this is a fallback cross-check next to the
# generic regex header pin (mirrors the template started-line pin style).
$repoRoot = Split-Path $PSScriptRoot -Parent | Split-Path -Parent
$repoVersion = ''
$verPath = Join-Path $repoRoot 'VERSION'
if (Test-Path -LiteralPath $verPath) {
    $verLines = @(Get-Content -LiteralPath $verPath -Encoding UTF8 -TotalCount 1)
    if ($verLines.Count -gt 0) { $repoVersion = ([string]$verLines[0]).Trim() }
}

Write-Host "== phase 0: clean headless boot =="
$box0 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box0
$tb0 = Join-Path $box0 'tbtest.exe'
$p0 = Start-Box $box0      # common.ps1: TYPEBOX_HEADLESS=1 + TB_QUIET=1
if (-not $p0) { Write-Host 'FAIL: host did not come up (phase 0)'; Summarize-Stand 'test-v0510' }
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

Write-Host "== phase 1: --perf self-test stdout + gates =="
$boxPerf = New-ScratchBox $ExeDir
$perfOut = Join-Path $boxPerf 'qa-perf-stdout.txt'
$perfErr = Join-Path $boxPerf 'qa-perf-stderr.txt'
# TYPEBOX_HEADLESS=1 + TB_QUIET=1 mirror Start-Box env inheritance. The template
# only launches boxes through Start-Box; --perf needs the stdout card and exit
# code, so this minimal Start-Process pattern redirects stdout/stderr and waits.
$env:TYPEBOX_HEADLESS = '1'
$env:TB_QUIET = '1'
$pPerf = $null
try {
    $pPerf = Start-Process -FilePath (Join-Path $boxPerf 'TypeBox.exe') `
        -ArgumentList @('--perf') -WorkingDirectory $boxPerf `
        -PassThru -Wait -RedirectStandardOutput $perfOut -RedirectStandardError $perfErr
} catch {
    Write-Host ('START-Process --perf failed: ' + $_.Exception.Message)
}
$perfCode = -999
if ($pPerf -and ($pPerf.ExitCode -ne $null)) { $perfCode = [int]$pPerf.ExitCode }
Assert-Ok ($perfCode -eq 0) 'p1_perf_exit_zero' ('exitCode=' + $perfCode)

$stdoutExists = Test-Path -LiteralPath $perfOut
Assert-Ok $stdoutExists 'p1_perf_stdout_exists' ('path=' + $perfOut)

$perfLines = @()
if ($stdoutExists) { $perfLines = @(Get-Content -LiteralPath $perfOut -Encoding UTF8) }
$headerLine = ''
if ($perfLines.Count -gt 0) { $headerLine = [string]$perfLines[0] }

# header regex mirrors the template version-pin style; the optional VERSION
# cross-check uses the suite's own repo root (same Split-Path expression the
# template uses for its default paths).
$headerRegex = '^TypeBox 0\.\d+\.\d+ perf report$'
$headerBad = @()
if ($headerLine -notmatch $headerRegex) { $headerBad += 'header regex' }
if ($repoVersion -and ($headerLine -ne ('TypeBox ' + $repoVersion + ' perf report'))) {
    $headerBad += ('repo VERSION ' + $repoVersion)
}
Assert-Ok ($headerBad.Count -eq 0) 'p1_perf_header' `
    ('header=[' + $headerLine + '] bad=' + ($headerBad -join ','))

# parse all 8 metric lines independently of the [ok]/[FAIL] tags. The card
# prints "n/a" (no unit) for a not-measurable metric; integer values carry ms/MB.
$metricKeys = @('cold_start', 'hot_start', 'plugins_load', 'working_set_warm',
    'working_set_growth', 'et_p50', 'et_p95', 'dropdown_redraw')
$metricVals = @{}
foreach ($ln in $perfLines) {
    if ($ln -match '^(cold_start|hot_start): (-?\d+) ms$') {
        $metricVals[$Matches[1]] = [string]$Matches[2]
    }
    elseif ($ln -match '^(cold_start|hot_start): n/a$') {
        $metricVals[$Matches[1]] = 'n/a'
    }
    elseif ($ln -match '^(plugins_load|working_set_warm|working_set_growth|et_p50|et_p95|dropdown_redraw): n/a \[(ok|FAIL)\]$') {
        $metricVals[$Matches[1]] = 'n/a'
    }
    elseif ($ln -match '^(plugins_load|working_set_warm|working_set_growth|et_p50|et_p95|dropdown_redraw): (-?\d+) (ms|MB) \[(ok|FAIL)\]$') {
        $metricVals[$Matches[1]] = [string]$Matches[2]
    }
}
$metricMissing = @($metricKeys | Where-Object { -not $metricVals.ContainsKey($_) })
Assert-Ok (($metricVals.Count -eq 8) -and ($metricMissing.Count -eq 0)) `
    'p1_perf_metrics_parseable' `
    ('missing=' + ($metricMissing -join ',') + ' count=' + $metricVals.Count)

# every gated line must carry the OK tag (exactly the six gated metrics)
$gatedLines = @($perfLines | Where-Object {
    $_ -match '^(plugins_load|working_set_warm|working_set_growth|et_p50|et_p95|dropdown_redraw): ' })
$gatedBad = @($gatedLines | Where-Object { $_ -notmatch ' \[ok\]$' })
Assert-Ok (($gatedLines.Count -eq 6) -and ($gatedBad.Count -eq 0)) `
    'p1_perf_gated_all_ok' ('gated=' + $gatedLines.Count + ' bad=' + ($gatedBad -join ' || '))

# verdict line
$verdictHit = @($perfLines | Where-Object { $_ -match '^perf: 6/6 gates passed$' })
Assert-Ok ($verdictHit.Count -eq 1) 'p1_perf_verdict_6_6' `
    ('verdictLines=' + $verdictHit.Count)

# hard thresholds re-verified from the PARSED numbers, not the [ok] tags:
# plugins_load <= 100 ms; working_set_warm < 40 MB; working_set_growth < 2 MB
# (negative passes); et_p50 measurable (>= 0, not n/a); et_p95 <= 16 ms;
# dropdown_redraw <= 5 ms.
$pluginsLoad = Get-PerfMetricNum $metricVals 'plugins_load'
Assert-Ok (($pluginsLoad -ne $null) -and ($pluginsLoad -le 100)) `
    'p1_threshold_plugins_load' ('plugins_load=' + $pluginsLoad)

$wsWarm = Get-PerfMetricNum $metricVals 'working_set_warm'
Assert-Ok (($wsWarm -ne $null) -and ($wsWarm -lt 40)) `
    'p1_threshold_ws_warm' ('working_set_warm=' + $wsWarm)

$wsGrowth = Get-PerfMetricNum $metricVals 'working_set_growth'
Assert-Ok (($wsGrowth -ne $null) -and ($wsGrowth -lt 2)) `
    'p1_threshold_ws_growth' ('working_set_growth=' + $wsGrowth)

$etP50 = Get-PerfMetricNum $metricVals 'et_p50'
Assert-Ok (($etP50 -ne $null) -and ($etP50 -ge 0)) `
    'p1_threshold_et_p50' ('et_p50=' + $etP50)

$etP95 = Get-PerfMetricNum $metricVals 'et_p95'
Assert-Ok (($etP95 -ne $null) -and ($etP95 -le 16)) `
    'p1_threshold_et_p95' ('et_p95=' + $etP95)

$ddRedraw = Get-PerfMetricNum $metricVals 'dropdown_redraw'
Assert-Ok (($ddRedraw -ne $null) -and ($ddRedraw -le 5)) `
    'p1_threshold_dropdown_redraw' ('dropdown_redraw=' + $ddRedraw)

Assert-Log $boxPerf 'FAULTED' 'p1_perf_no_fault_run' -Absent
$boxes += $boxPerf

# clean up the tmp stdout/stderr captures (TypeBox.log stays for phase 2)
if (Test-Path -LiteralPath $perfOut) { Remove-Item -LiteralPath $perfOut -Force }
if (Test-Path -LiteralPath $perfErr) { Remove-Item -LiteralPath $perfErr -Force }

Write-Host "== phase 2: --perf headless law =="
# launch signatures only - the boot line "websearch: 3 keywords" is harmless
# info, NOT a launch record (same guard as test-v0501 phase 6).
$perfLaunchHits = @((Read-BoxLog $boxPerf) | Where-Object {
    $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
Assert-Ok ($perfLaunchHits.Count -eq 0) 'p2_perf_zero_launch_log' `
    ('launch evidence: ' + ($perfLaunchHits -join ' || '))
Assert-Log $boxPerf '--perf: 6/6 gates passed' 'p2_perf_log_verdict'

Write-Host "== phase 3: /perf typed line in headless box =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-v0510' }
$boxPids += [int]$p3.Id
$boxes += $box3
try {
    Clear-BoxLog $box3
    # /perf sets the console edit text to the flattened card (newlines replaced
    # by spaces) and logs the same card under the "/perf: " prefix.
    Run-MainLine $tb3 '/perf'
    $ans = Get-MainAnswer $tb3 'gates passed'
    Assert-Ok (($ans -match 'perf:') -and ($ans -match 'gates passed')) `
        'p3_perf_maintext' ('maintext=[' + $ans + ']')
    Assert-LogWait $box3 '/perf: ' 'p3_perf_log_line' 4000
    Assert-Log $box3 'FAULTED' 'p3_no_fault_run' -Absent
}
finally {
    Stop-Box $p3
}

Write-Host "== phase 4: /perf headless law =="
$perfCmdLaunchHits = @((Read-BoxLog $box3) | Where-Object {
    $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
Assert-Ok ($perfCmdLaunchHits.Count -eq 0) 'p4_perf_zero_launch_log' `
    ('launch evidence: ' + ($perfCmdLaunchHits -join ' || '))
Assert-Log $box3 'FAULTED' 'p4_no_fault_run' -Absent

Write-Host "== phase 5: carried headless spot-probes =="
$box5 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box5
$tb5 = Join-Path $box5 'tbtest.exe'
# carried from test-v0501 p1: [Aliases] qaopen=notepad => alias suppression.
# carried from test-v0501 p2: [WebSearch] qaweb=https://... => websearch gate.
# Neither probe launches anything under TYPEBOX_HEADLESS=1.
$ini5 = @(
    '[Aliases]',
    'qaopen=notepad',
    '[WebSearch]',
    'qaweb=https://duckduckgo.com/?q=%s'
)
Set-Content -LiteralPath (Join-Path $box5 'TypeBox.ini') -Value $ini5 -Encoding ASCII
$p5 = Start-Box $box5
if (-not $p5) { Write-Host 'FAIL: host did not come up (phase 5)'; Summarize-Stand 'test-v0510' }
$boxPids += [int]$p5.Id
$boxes += $box5
try {
    Clear-BoxLog $box5
    Run-MainLine $tb5 'qaopen'
    Assert-LogWait $box5 'headless: would run \(alias suppressed\)' 'p5_headless_alias_suppressed' 4000
    Assert-Log $box5 'alias started' 'p5_alias_started_absent' -Absent

    Run-MainLine $tb5 'qaweb kafka'
    Assert-LogWait $box5 'headless: would run \(websearch suppressed\)' 'p5_headless_websearch_suppressed' 4000
    # launch signature only - the boot line "websearch: 3 keywords" (three
    # built-in g/yt/gh rows) is harmless info, NOT a launch record.
    Assert-Log $box5 'websearch: .* ->' 'p5_websearch_log_absent' -Absent
    Assert-Log $box5 'FAULTED' 'p5_no_fault_run' -Absent
}
finally {
    Stop-Box $p5
}

Write-Host "== phase 6: guards =="
# zero-launch-log guard: no launch evidence in ANY box log (clean boot, --perf,
# /perf, probes). The websearch signature is the launch form "<name> -> <url>";
# the boot line "websearch: 3 keywords" is harmless info.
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

# no new files in -ExeDir after all runs (snapshot taken before phase 0)
$exeDirAfter = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$newExeFiles = @($exeDirAfter | Where-Object { $exeDirBefore -notcontains $_ })
Assert-Ok ($newExeFiles.Count -eq 0) 'p6_no_new_files' `
    ('newFiles: ' + ($newExeFiles -join ','))

Summarize-Stand 'test-v0510'
