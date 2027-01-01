# gate-v0530.ps1 - v0.53.0 "keep-open mode" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0530.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.53.0 started;
#   2. roster law         Plugins\*.dll count -> 26; audit-words exit 0;
#                         clean startup log (no host word/collision/fault);
#   3. carried laws       fresh box no TypeBox.ini; clean boot; dd-title;
#                         /plugdebug prefix (26); /checkconfig prefix;
#                         headless dialog suppression;
#   4. keep-open laws     probe box with [Aliases] qaopen=notepad: plain Enter
#                         clears the edit and hides the console ('would run'
#                         alias-suppressed log); Ctrl+Enter keeps the console
#                         visible ('Ctrl+Enter: keep-open mode (console stays
#                         visible)' log + the run's 'would run' log); no launch
#                         signatures after both runs;
#   5. guards             zero-launch log grep + zero-new-PID guard;
#   6. no new files       snapshot before/after probes (History/Usage and
#                         fixtures excluded; release dir covered);
#   7. wave suite         tests\suites\test-v0530.ps1 on the downloaded bytes.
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
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0530' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.53\.0 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.53\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 26) 'v2_roster_26' ('got: ' + $dlls.Count)

# audit-words: no word collisions across the roster + host words (26 plugins,
# 52 words; the v0.52 hotkeys word stays in the audit hostWords roster).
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
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0530' }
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
Write-Host "== gate 4: keep-open laws =="
# snapshot ReleaseDir BEFORE the probe boxes (gate 6 no-new-files); the probe
# boxes are scratch copies, so the release dir gets no new artifacts.
$relFilesBefore = @(Get-ChildItem -LiteralPath $ReleaseDir -Recurse -File -ErrorAction SilentlyContinue |
    ForEach-Object { $_.FullName })
$fixtureFiles = @()

# K1/K2: probe box launched from the release bytes (template proven box
# pattern: scratch copy of TypeBox.exe + Plugins from $ReleaseDir), with the
# alias fixture TypeBox.ini ([Aliases] qaopen=notepad) written BEFORE boot.
$boxH = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxH
$tbH = Join-Path $boxH 'tbtest.exe'
Set-Content -LiteralPath (Join-Path $boxH 'TypeBox.ini') -Value @('[Aliases]', 'qaopen=notepad') -Encoding ASCII
$pH = Start-Box $boxH
if (-not $pH) { Write-Host 'FAIL: host did not come up (keep-open probe box)'; Summarize-Stand 'gate-v0530' }
try {
    Start-Sleep -Milliseconds 2500
    $filesBefore = @(Get-ChildItem -LiteralPath $boxH -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })

    # the box may boot hidden: ensure visible=1 BEFORE the plain Enter run
    # (toggle pattern proven in tests/shot-hotkeys.ps1).
    $v = Tb $tbH @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tbH @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }

    # K1: plain Enter on the alias clears the edit and HIDES the console
    # (the hide path is alive on release bytes).
    Tb $tbH @('setmain', 'qaopen') | Out-Null
    Tb $tbH @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $boxH 'headless: would run \(alias suppressed\)' 'K1_plain_enter_would_run'
    $v1 = Tb $tbH @('visible')
    Assert-Ok (($v1.Lines -join '') -match 'visible=0') 'K1_plain_enter_hides' ($v1.Lines -join '')

    # K2: re-show (toggle pattern), ensure visible=1 BEFORE the keep-open run.
    $v = Tb $tbH @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tbH @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    $vPre = Tb $tbH @('visible')
    if (($vPre.Lines -join '') -match 'visible=0') {
        Tb $tbH @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }

    # Ctrl+Enter: the line runs exactly like Enter (alias log still appears)
    # and the console STAYS VISIBLE (Submit skips HideBox).
    $wrBefore2 = @(Read-BoxLog $boxH | Where-Object { $_ -match 'headless: would run \(alias suppressed\)' }).Count
    Tb $tbH @('setmain', 'qaopen') | Out-Null
    Tb $tbH @('mainkey', '13', 'ctrl') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $boxH 'Ctrl\+Enter: keep-open mode \(console stays visible\)' 'K2_ctrlenter_keepopen_log'
    $v2 = Tb $tbH @('visible')
    Assert-Ok (($v2.Lines -join '') -match 'visible=1') 'K2_ctrlenter_visible' ($v2.Lines -join '')
    $wrAfter2 = @(Read-BoxLog $boxH | Where-Object { $_ -match 'headless: would run \(alias suppressed\)' }).Count
    $wrDeadline2 = (Get-Date).AddMilliseconds(4000)
    while (((Get-Date) -lt $wrDeadline2) -and ($wrAfter2 -lt ($wrBefore2 + 1))) {
        $wrAfter2 = @(Read-BoxLog $boxH | Where-Object { $_ -match 'headless: would run \(alias suppressed\)' }).Count
        if ($wrAfter2 -lt ($wrBefore2 + 1)) { Start-Sleep -Milliseconds 200 }
    }
    Assert-Ok ($wrAfter2 -ge ($wrBefore2 + 1)) 'K2_ctrlenter_would_run' ('hits: ' + $wrAfter2 + ' before: ' + $wrBefore2)

    # K3: zero launch signatures after both runs (template guard set).
    Assert-Log $boxH 'alias started|alias failed|sysalias failed|url started|url failed|email started|email failed|file started|file failed|path started|path start failed|script started|script start failed|websearch: .* ->' 'K3_keepopen_no_launch_log' -Absent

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
$suite = Join-Path $repoRoot 'tests\suites\test-v0530.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v5_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Summarize-Stand 'gate-v0530'
