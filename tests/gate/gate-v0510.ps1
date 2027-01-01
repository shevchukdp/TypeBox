# gate-v0510.ps1 - v0.51.0 "perf" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0510.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.51.0 started;
#   2. roster law         Plugins\*.dll count -> 26; audit-words exit 0;
#                         clean startup log (no host word/collision/fault);
#   3. carried laws       fresh box no TypeBox.ini; clean boot; dd-title;
#                         /plugdebug prefix (26); /checkconfig prefix;
#                         headless dialog suppression;
#   4. perf laws          --perf stdout card: exit 0, header, 8 metric lines
#                         parseable, verdict 6/6 gates passed; threshold
#                         cross-check; --perf log verdict + no launches;
#                         /perf typed headless box: maintext perf/gates passed,
#                         "/perf: " log, no launches;
#   5. guards             zero-launch log grep + zero-new-PID guard;
#   6. no new files       snapshot before/after probes (History/Usage and
#                         fixtures excluded; release dir covered);
#   7. wave suite         tests\suites\test-v0510.ps1 on the downloaded bytes.
# Exit 0 only when everything is green.
param(
    [Parameter(Mandatory = $true)][string]$ReleaseDir,
    [string]$TbTest
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent | Split-Path -Parent
. (Join-Path $PSScriptRoot '..\lib\common.ps1')

if (-not $TbTest) {
    $TbTest = Join-Path $repoRoot 'tests\harness\tbtest.exe'
}
$exe = Join-Path $ReleaseDir 'TypeBox.exe'
if (-not (Test-Path -LiteralPath $exe)) { Write-Host "FAIL: no TypeBox.exe in $ReleaseDir"; exit 2 }
if (-not (Test-Path -LiteralPath $TbTest)) { Write-Host "FAIL: no tbtest.exe at $TbTest"; exit 2 }

Write-Host "== gate 1: version pin =="
$verBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $verBox
$vp = Start-Box $verBox
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0510' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.51\.0 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.51\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 26) 'v2_roster_26' ('got: ' + $dlls.Count)

# audit-words: no word collisions across the roster + host words (26 plugins,
# 52 words; no new command word in this wave - /perf is internal only).
$aw = Join-Path $repoRoot 'tools\audit-words.ps1'
$awOut = & powershell -ExecutionPolicy Bypass -File $aw -RepoRoot $repoRoot
Assert-Ok ($LASTEXITCODE -eq 0) 'v2_audit_words_ok' (($awOut | Select-Object -First 1))

# clean startup log: no host-word collision, no manifest collision, no fault.
Assert-Log $verBox 'is a host word|collides|FAULTED|plugin load failed' 'v2_clean_boot' -Absent

Write-Host "== gate 3: carried laws =="
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }
$box = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0510' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'L11_clean_boot' -Absent

    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|') 'L2_dd_title'

    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box 'plugdebug: 26 \| .+ (ok|idle|FAULT) \d+/\d+ms et \d+/\d+ms' 'L3_plugdebug_prefix'

    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig: ini '
    Assert-Ok ($cc -match 'checkconfig: ini (found|MISSING)') 'L4_checkconfig_prefix'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox' 'L5_dialog_law'
}
finally {
    Stop-Box $p
}
Write-Host "== gate 4: perf laws =="
# snapshot ReleaseDir BEFORE the --perf run (gate 6 no-new-files); --perf is
# itself a headless boot and its own TypeBox.log is the one expected artifact.
$relFilesBefore = @(Get-ChildItem -LiteralPath $ReleaseDir -Recurse -File -ErrorAction SilentlyContinue |
    ForEach-Object { $_.FullName })
$fixtureFiles = @()

# P1: run the RELEASE TypeBox.exe with --perf; capture stdout + exit code.
$env:TYPEBOX_HEADLESS = '1'
$env:TB_QUIET = '1'
$perfOut = Join-Path $env:TEMP ('tb-perf-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + (Get-Random -Maximum 9999) + '.out')
$perfProc = Start-Process -FilePath $exe -ArgumentList '--perf' -WorkingDirectory $ReleaseDir `
    -PassThru -Wait -RedirectStandardOutput $perfOut
Assert-Ok ($perfProc.ExitCode -eq 0) 'P1_perf_exit0' ('exit: ' + $perfProc.ExitCode)

# P2: parse the stdout block - header, 8 metric lines, verdict.
$perfLines = @(Get-Content -LiteralPath $perfOut -Encoding UTF8 -ErrorAction SilentlyContinue)
$headerHit = @($perfLines | Where-Object { $_ -eq 'TypeBox 0.51.0 perf report' })
Assert-Ok ($headerHit.Count -gt 0) 'P2_report_header' ('got: ' + ($perfLines | Select-Object -First 1))

$perfRaw = @{}
$perfNum = @{}
foreach ($m in @('cold_start', 'hot_start', 'plugins_load', 'working_set_warm',
                 'working_set_growth', 'et_p50', 'et_p95', 'dropdown_redraw')) {
    $ml = @($perfLines | Where-Object { $_ -match ('^' + $m + ': ') } | Select-Object -First 1)
    $raw = ''
    $num = $null
    $lineHit = $false
    if ($ml.Count -gt 0) {
        $lm = [regex]::Match($ml[0], '^' + $m + ': (n/a|-?\d+)(?: ms| MB)(?: \[(ok|FAIL)\])?$')
        if ($lm.Success) {
            $raw = $lm.Groups[1].Value
            if ($raw -eq 'n/a') { $num = $null } else { $num = [long]$raw }
            $lineHit = $true
        }
    }
    $perfRaw[$m] = $raw
    $perfNum[$m] = $num
    Assert-Ok $lineHit ('P2_' + $m) ('got: ' + ($ml -join ''))
}
$verdictHit = @($perfLines | Where-Object { $_ -match '^perf: 6/6 gates passed$' })
Assert-Ok ($verdictHit.Count -gt 0) 'P2_perf_verdict' ('lines: ' + ($perfLines -join ' || '))

# P3: threshold cross-check on parsed numbers (independent of [ok] tags).
$pd = $perfNum['plugins_load']
Assert-Ok (($null -ne $pd) -and ($pd -le 100)) 'P3_plugins_load_le100' ('got: ' + $perfRaw['plugins_load'])
$pw = $perfNum['working_set_warm']
Assert-Ok (($null -ne $pw) -and ($pw -lt 40)) 'P3_working_set_warm_lt40' ('got: ' + $perfRaw['working_set_warm'])
$pg = $perfNum['working_set_growth']
Assert-Ok (($null -ne $pg) -and ($pg -lt 2)) 'P3_working_set_growth_lt2' ('got: ' + $perfRaw['working_set_growth'])
$p50 = $perfNum['et_p50']
Assert-Ok ($null -ne $p50) 'P3_et_p50_measurable' ('got: ' + $perfRaw['et_p50'])
$p95 = $perfNum['et_p95']
Assert-Ok (($null -ne $p95) -and ($p95 -le 16)) 'P3_et_p95_le16' ('got: ' + $perfRaw['et_p95'])
$dd = $perfNum['dropdown_redraw']
Assert-Ok (($null -ne $dd) -and ($dd -le 5)) 'P3_dropdown_redraw_le5' ('got: ' + $perfRaw['dropdown_redraw'])

# every gated line carries " [ok]" and no gated line carries " [FAIL]".
$badTag = @()
foreach ($m in @('plugins_load', 'working_set_warm', 'working_set_growth',
                 'et_p50', 'et_p95', 'dropdown_redraw')) {
    $ml = @($perfLines | Where-Object { $_ -match ('^' + $m + ': ') } | Select-Object -First 1)
    $tagOk = $false
    if (($ml.Count -gt 0) -and ($ml[0] -match ' \[ok\]$')) { $tagOk = $true }
    if (-not $tagOk) { $badTag += ($m + '=' + ($ml -join '')) }
}
$failTag = @($perfLines | Where-Object { $_ -match ' \[FAIL\]' })
Assert-Ok (($badTag.Count -eq 0) -and ($failTag.Count -eq 0)) 'P3_all_gated_ok' `
    ('bad: ' + ($badTag -join ' || ') + ' fail: ' + ($failTag -join ' || '))

# P4: the --perf TypeBox.log verdict and no launch signatures.
Assert-Log $ReleaseDir '--perf: 6/6 gates passed' 'P4_perf_log_verdict'
Assert-Log $ReleaseDir 'alias started|alias failed|sysalias failed|url started|url failed|email started|email failed|file started|file failed|path started|path start failed|script started|script start failed|websearch: .* ->' 'P4_perf_no_launch_log' -Absent

# P5: type /perf in a headless box launched from the release bytes (template
# proven box pattern: scratch copy of TypeBox.exe + Plugins from $ReleaseDir).
$boxH = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxH
$tbH = Join-Path $boxH 'tbtest.exe'
$pH = Start-Box $boxH
if (-not $pH) { Write-Host 'FAIL: host did not come up (perf probe box)'; Summarize-Stand 'gate-v0510' }
try {
    Start-Sleep -Milliseconds 2500
    $filesBefore = @(Get-ChildItem -LiteralPath $boxH -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })

    Tb $tbH @('setmain', '/perf') | Out-Null
    Tb $tbH @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    $pTxt = Get-BoxText $tbH 'perf: '
    Assert-Ok (($pTxt -match 'perf:') -and ($pTxt -match 'gates passed')) 'P5_perf_maintext' $pTxt
    Assert-Log $boxH '/perf: ' 'P5_perf_log_prefix'

    # P6: no launch signatures after the /perf box (template guards).
    Assert-Log $boxH 'alias started|alias failed|sysalias failed|url started|url failed|email started|email failed|file started|file failed|path started|path start failed|script started|script start failed|websearch: .* ->' 'P6_perf_no_launch_log' -Absent

    Write-Host "== gate 5: zero-launch + zero-new-PID guards =="
    $launchHits = @()
    foreach ($b in @($box, $boxH)) {
        $launchHits += @((Read-BoxLog $b) | Where-Object {
            $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
    }
    Assert-Ok ($launchHits.Count -eq 0) 'L8_zero_launch_log' ('launch evidence: ' + ($launchHits -join ' || '))

    Start-Sleep -Milliseconds 2500
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    $boxPids = @()
    if ($p)  { $boxPids += [int]$p.Id }
    if ($pH) { $boxPids += [int]$pH.Id }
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
    Assert-Ok ($violations.Count -eq 0) 'L9_zero_new_pid' `
        ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))

    Write-Host "== gate 6: no new files =="
    $filesAfter = @(Get-ChildItem -LiteralPath $boxH -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })
    $newFiles = @($filesAfter | Where-Object {
        $filesBefore -notcontains $_ -and $_ -notmatch '\\(History|Usage)\.dat$' -and
        $fixtureFiles -notcontains $_ })
    $relFilesAfter = @(Get-ChildItem -LiteralPath $ReleaseDir -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })
    $relNewFiles = @($relFilesAfter | Where-Object {
        $relFilesBefore -notcontains $_ -and $_ -notmatch '\\(History|Usage)\.dat$' -and
        $_ -notmatch '\\TypeBox\.log$' })
    Assert-Ok (($newFiles.Count -eq 0) -and ($relNewFiles.Count -eq 0)) 'HL_no_new_files' `
        ('new: ' + ($newFiles -join ',') + ' rel: ' + ($relNewFiles -join ','))
}
finally {
    Stop-Box $pH
}

Write-Host "== gate 7: wave suite on the downloaded bytes =="
$suite = Join-Path $repoRoot 'tests\suites\test-v0510.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v5_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Write-Host "== baseline (informational) =="
# always print the current card values (trend data; also seeds baseline.perf
# for future waves - the gate never fails on any of these lines)
foreach ($m in @('plugins_load', 'working_set_warm', 'working_set_growth',
                 'et_p50', 'et_p95', 'dropdown_redraw')) {
    $cur = $perfRaw[$m]
    if ($cur -eq '') { $cur = 'n/a' }
    Write-Host ('card: ' + $m + '=' + $cur)
}
$baselinePath = Join-Path $PSScriptRoot 'baseline.perf'
if (Test-Path -LiteralPath $baselinePath) {
    try {
        $baseVals = @{}
        foreach ($ln in @(Get-Content -LiteralPath $baselinePath -Encoding UTF8 -ErrorAction SilentlyContinue)) {
            $t = ([string]$ln).Trim()
            if ($t -match '^([A-Za-z0-9_]+)=(-?\d+)$') {
                $baseVals[$Matches[1]] = [long]$Matches[2]
            }
        }
        foreach ($m in @('plugins_load', 'working_set_warm', 'working_set_growth',
                         'et_p50', 'et_p95', 'dropdown_redraw')) {
            $cur = $perfRaw[$m]
            if ($cur -eq '') { $cur = 'n/a' }
            $delta = 'n/a'
            if (($perfNum[$m] -ne $null) -and $baseVals.ContainsKey($m)) {
                $delta = [string]([long]$perfNum[$m] - [long]$baseVals[$m])
            }
            Write-Host ('baseline: ' + $m + ' current=' + $cur + ' delta=' + $delta)
        }
    } catch {
        Write-Host ('baseline: skipped (' + $_.Exception.Message + ')')
    }
}

Summarize-Stand 'gate-v0510'
