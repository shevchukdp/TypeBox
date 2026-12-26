# gate-v0420.ps1 - v0.42.0 "cleantemp" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0420.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.42.0 started;
#   2. roster law         Plugins\*.dll count    ->  22 (skeleton not in zip)
#                         and cleantemp.tbplugin.json sidecar shipped;
#   3. carried laws       fresh box writes no TypeBox.ini; dd-title contract;
#                         /plugdebug prefix; /checkconfig prefix; headless
#                         dialog suppression; timer `would run`; registry
#                         off-law; drag payload proof; zero-new-PID guard;
#                         cleantemp manifest accepted (words=1), no FAULTED;
#   4. wave suite         tests\suites\test-v0420.ps1 runs on the downloaded
#                         bytes (manifest, roster 22, ET rows, cleantemp answers,
#                         cleantemp errors, zero-new-PID guard).
# Exit 0 only when everything is green. Archive the release bytes forever in
# TypeBox-releases\v0.42.0\ afterwards (RELEASE.md).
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
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0420' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.42\.0 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.42\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 22) 'v2_roster_22' ('got: ' + $dlls.Count)
Assert-Ok (Test-Path -LiteralPath (Join-Path $plug 'cleantemp.tbplugin.json')) 'v2_manifest_cleantemp'

Write-Host "== gate 3: carried laws =="
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }
$box = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0420' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    Assert-LogWait $box 'plugin manifest: cleantemp ok \(words=1[ )]' 'L10_manifest_cleantemp' 8000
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
    Assert-Log $box 'plugdebug: 22 \| .+ (ok|idle|FAULT) \d+/\d+ms et \d+/\d+ms' 'L3_plugdebug_prefix'
    Assert-Log $box 'cleantemp ok \d+/\d+ms et \d+/\d+ms c\d+' 'L3_cleantemp_roster_line'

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
    if (-not $p) { Write-Host 'FAIL: host did not come up (timer law)'; Summarize-Stand 'gate-v0420' }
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

Write-Host "== gate 4: wave suite on the downloaded bytes =="
$suite = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) 'tests\suites\test-v0420.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v3_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Write-Host ''
Write-Host 'Archive the release bytes forever: TypeBox-releases\v0.42.0\ (RELEASE.md).'
Summarize-Stand 'gate-v0420'
