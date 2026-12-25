# gate-v0390.ps1 - v0.39.0 download gate on RELEASE bytes (HANDOFF S2.5 step 7).
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0390.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate (replaces the lost gate-v0380.ps1):
#   1. version pin        headless startup log -> TypeBox 0.39.0 started;
#   2. roster law         Plugins\*.dll count    ->  19 (skeleton not in zip)
#   3. carried laws       fresh box writes no TypeBox.ini; dd-title contract;
#                         /plugdebug prefix; /checkconfig prefix; headless
#                         dialog suppression; timer `would run`; registry
#                         off-law; drag payload proof; zero-new-PID guard
#   4. wave suite         tests\suites\test-v0390.ps1 runs on the downloaded
#                         bytes (35 asserts: hygiene verdicts, blocked Enter +
#                         zero-new-PID, timer skip, gate-off, dangercheck,
#                         checkconfig segment, trustedit+okclick INI
#                         writeback, old contracts)
# Exit 0 only when everything is green. Archive the release bytes forever in
# TypeBox-releases\v0.39.0\ afterwards (RELEASE.md).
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
# The release exe is GUI-subsystem: `--version` writes through AttachConsole,
# so a PowerShell stdout capture gets nothing. Start it headless in a scratch
# box and read the real startup line from TypeBox.log instead.
$verBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $verBox
$vp = Start-Box $verBox
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0390' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox \d+\.\d+\.\d+ started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
# Generic dispatch for newer tags: old release-gate workflow always invokes
# gate-v0390.ps1, so detect the actual release version from the startup log and
# forward to tests/gate/gate-vNNNN.ps1 (v0.39.0 keeps its original asserts).
$verMatch = [regex]::Match((($verLine) -join ''), 'TypeBox (\d+\.\d+\.\d+) started;')
if ($verMatch.Success -and $verMatch.Groups[1].Value -ne '0.39.0') {
    $relVer = $verMatch.Groups[1].Value
    $wave = 'v' + ($relVer -replace '\.', '')
    $gateFile = Join-Path $PSScriptRoot ('gate-' + $wave + '.ps1')
    if (-not (Test-Path -LiteralPath $gateFile)) {
        Write-Host ('FAIL: no gate script for ' + $relVer + ': ' + $gateFile)
        exit 2
    }
    Write-Host ('dispatch: release version ' + $relVer + ' -> gate-' + $wave + '.ps1')
    $gateOut = & powershell -ExecutionPolicy Bypass -File $gateFile -ReleaseDir $ReleaseDir -TbTest $TbTest
    $gateOut | ForEach-Object { Write-Host $_ }
    exit $LASTEXITCODE
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.39\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 19) 'v2_roster_19' ('got: ' + $dlls.Count)

Write-Host "== gate 3: carried laws =="
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }
$box = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0390' }
try {
    # fresh headless box writes no TypeBox.ini (law)
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    # dd-title contract
    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|') 'L2_dd_title'

    # /plugdebug prefix (ET fields appended, old prefix untouched)
    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box 'plugdebug: \d+ \| .+ ok \d+/\d+ms et \d+/\d+ms' 'L3_plugdebug_prefix'

    # /checkconfig prefix
    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig: ini '
    Assert-Ok ($cc -match 'checkconfig: ini (found|MISSING)') 'L4_checkconfig_prefix'

    # headless dialog suppression law
    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox' 'L5_dialog_law'

    # timer would-run law (benign cmd, headless never executes)
    $due = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 3
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    [System.IO.File]::WriteAllText((Join-Path $box 'Timers.dat'),
        "1`t0`t$due`t$now`techo hello`n",
        (New-Object System.Text.UTF8Encoding($false)))
    Stop-Box $p
    $p = Start-Box $box
    if (-not $p) { Write-Host 'FAIL: host did not come up (timer law)'; Summarize-Stand 'gate-v0390' }
    Start-Sleep -Milliseconds 5000
    Assert-LogWait $box 'scheduled: \[headless\] would run #1: echo hello' 'L6_timer_wouldrun'

    # registry off-law
    Tb $tb @('setmain', 'autostart on') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $ao = Get-BoxText $tb '\[headless\].*HKCU Run'
    Assert-Ok ($ao -match '\[headless\].*HKCU Run') 'L7_offlaw_registry'

    # drag payload proof (DoDragDrop needs a mouse; headless proves the data)
    Clear-BoxLog $box
    Tb $tb @('dragself') | Out-Null
    Assert-LogWait $box 'dragout: data ok' 'L8_drag_payload'

    # probes never launch real programs
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'L9_zero_new_pid'
}
finally {
    Stop-Box $p
}

Write-Host "== gate 4: wave suite on the downloaded bytes =="
$suite = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) 'tests\suites\test-v0390.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v3_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Write-Host ''
Write-Host 'Archive the release bytes forever: TypeBox-releases\v0.39.0\ (RELEASE.md).'
Summarize-Stand 'gate-v0390'
