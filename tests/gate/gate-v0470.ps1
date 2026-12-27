# gate-v0470.ps1 - v0.47.0 "font-cascade" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0470.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.47.0 started;
#   2. roster law         Plugins\*.dll count    ->  24 (skeleton not in zip;
#                         the v0.47 wave adds NO plugin) and all five sidecar
#                         manifests (cron/httpcode/cleantemp/du/port) shipped;
#   3. carried laws       fresh box writes no TypeBox.ini; dd-title contract;
#                         /plugdebug prefix; /checkconfig prefix; headless
#                         dialog suppression; timer `would run`; registry
#                         off-law; drag payload proof; zero-new-PID guard;
#   4. cascade probes     BOTH probe boxes run AFTER the gate-3 main box stops
#                         (the v0.46 L12 lesson: TypeBox_SingleInstance is a
#                         GLOBAL mutex - a second start forwards to the first
#                         instance and exits after its first log line):
#                         L12 Cascade=2 installed faces -> roster log line;
#                         L13 unknown face -> named-once log, no crash;
#   5. wave suite         tests\suites\test-v0470.ps1 (the font-cascade
#                         suite, 26 asserts) runs on the downloaded bytes.
# Exit 0 only when everything is green. Archive the release bytes forever in
# TypeBox-releases\v0.47.0\ afterwards (RELEASE.md).
param(
    [Parameter(Mandatory = $true)][string]$ReleaseDir,
    [string]$TbTest
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\lib\common.ps1')

if (-not $TbTest) {
    $TbTest = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) 'tests\harness\tbtest.exe'
}
$exe = Join-Path $ReleaseDir 'TypeBox.exe'
if (-not (Test-Path -LiteralPath $exe)) { Write-Host "FAIL: no TypeBox.exe in $ReleaseDir"; exit 2 }
if (-not (Test-Path -LiteralPath $TbTest)) { Write-Host "FAIL: no tbtest.exe at $TbTest"; exit 2 }

Write-Host "== gate 1: version pin =="
$verBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $verBox
$vp = Start-Box $verBox
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0470' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.47\.0 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.47\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 24) 'v2_roster_24' ('got: ' + $dlls.Count)
foreach ($w in 'cron', 'httpcode', 'cleantemp', 'du', 'port') {
    Assert-Ok (Test-Path -LiteralPath (Join-Path $plug ($w + '.tbplugin.json'))) ('v2_manifest_' + $w)
}

Write-Host "== gate 3: carried laws =="
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }
$box = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0470' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    Assert-LogWait $box 'plugin manifest: port ok \(words=1[ )]' 'L10_manifest_port' 8000
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'L11_clean_boot' -Absent

    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|') 'L2_dd_title'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box 'plugdebug: 24 \| .+ (ok|idle|FAULT) \d+/\d+ms et \d+/\d+ms' 'L3_plugdebug_prefix'
    Assert-Log $box 'port ok \d+/\d+ms et \d+/\d+ms c\d+' 'L3_port_roster_line'

    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig: ini '
    Assert-Ok ($cc -match 'checkconfig: ini (found|MISSING)') 'L4_checkconfig_prefix'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox' 'L5_dialog_law'

    $due = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 3
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    [System.IO.File]::WriteAllText((Join-Path $box 'Timers.dat'),
        "1`t0`t$due`t$now`techo hello`n",
        (New-Object System.Text.UTF8Encoding($false)))
    Stop-Box $p
    $p = Start-Box $box
    if (-not $p) { Write-Host 'FAIL: host did not come up (timer law)'; Summarize-Stand 'gate-v0470' }
    Start-Sleep -Milliseconds 5000
    Assert-LogWait $box 'scheduled: \[headless\] would run #1: echo hello' 'L6_timer_wouldrun'

    Tb $tb @('setmain', 'autostart on') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $ao = Get-BoxText $tb '\[headless\].*HKCU Run'
    Assert-Ok ($ao -match '\[headless\].*HKCU Run') 'L7_offlaw_registry'

    Clear-BoxLog $box
    Tb $tb @('dragself') | Out-Null
    Assert-LogWait $box 'dragout: data ok' 'L8_drag_payload'

    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'L9_zero_new_pid'
}
finally {
    Stop-Box $p
}

# v0.47 cascade probe 1: a pre-startup ini with an installed-faces roster must
# log the parsed roster (ASCII-safe log assert). The probe box runs while NO
# other TypeBox instance is alive (v0.46 L12 lesson - GLOBAL single-instance
# mutex: a second start forwards to the first and exits after line one).
$boxL = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxL
$ini = "[UI]`r`nLanguage=en`r`n[Font]`r`nCascade=Segoe UI Symbol;Segoe UI Emoji`r`n"
[System.IO.File]::WriteAllText((Join-Path $boxL 'TypeBox.ini'), $ini,
    (New-Object System.Text.UTF8Encoding($false)))
$pL = Start-Box $boxL
if (-not $pL) { Write-Host 'FAIL: host did not come up (cascade probe)'; Summarize-Stand 'gate-v0470' }
try {
    $startedOk = Wait-LogLine $boxL 'TypeBox 0\.47\.0 started;' 30000
    $casOk = if ($startedOk) {
        Wait-LogLine $boxL '\[Font\] Cascade=2 face\(s\): Segoe UI Symbol; Segoe UI Emoji' 10000
    } else { $false }
    if (-not $casOk) {
        $ld = @(Read-BoxLog $boxL)
        Write-Host ('diag startedOk: ' + $startedOk + ' | boxL log lines: ' + $ld.Count)
        foreach ($x in ($ld | Select-Object -Last 40)) { Write-Host ('diag | ' + $x) }
    }
    Assert-Ok $casOk 'L12_cascade_roster_log' 'no line matches the cascade roster log; see diag dump'
    Assert-Log $boxL 'FAULTED' 'L12_cascade_no_fault' -Absent
}
finally {
    Stop-Box $pL
}

# v0.47 cascade probe 2: an UNKNOWN face is named once (GDI substitutes it) and
# the host still boots clean - no crash across the ABI.
$boxM = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxM
$ini = "[UI]`r`nLanguage=en`r`n[Font]`r`nCascade=NoSuchFace12345`r`n"
[System.IO.File]::WriteAllText((Join-Path $boxM 'TypeBox.ini'), $ini,
    (New-Object System.Text.UTF8Encoding($false)))
$pM = Start-Box $boxM
if (-not $pM) { Write-Host 'FAIL: host did not come up (missing-face probe)'; Summarize-Stand 'gate-v0470' }
try {
    $startedOk = Wait-LogLine $boxM 'TypeBox 0\.47\.0 started;' 30000
    $missOk = if ($startedOk) {
        Wait-LogLine $boxM "face 'NoSuchFace12345' not installed" 10000
    } else { $false }
    Assert-Ok $missOk 'L13_missing_face_named' 'no line names the unknown face; see the L12-style dump above'
    Assert-Log $boxM 'FAULTED' 'L13_missing_face_no_fault' -Absent
}
finally {
    Stop-Box $pM
}

Write-Host "== gate 5: wave suite on the downloaded bytes =="
$suite = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) 'tests\suites\test-v0470.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v3_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Write-Host ''
Write-Host 'Archive the release bytes forever: TypeBox-releases\v0.47.0\ (RELEASE.md).'
Summarize-Stand 'gate-v0470'