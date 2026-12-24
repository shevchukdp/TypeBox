# regress.ps1 - full regression v0.17.0 ... v0.38.0 contracts on the final exe.
#
#   powershell -ExecutionPolicy Bypass -File tests\regress\regress.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# HONESTY NOTE (read this): the per-version suite files test-v0170.ps1 ...
# test-v0380.ps1 lived only in C:\temp\opencode and were lost in the
# 2026-11-29 workspace wipe (HANDOFF S1.2/S3). This script therefore does NOT
# pretend to re-run them. It re-runs, serially and headless, the INVARIABLE
# CONTRACTS those suites protected (HANDOFF S3 list), which is what the
# release law actually cares about: every older promise still holds on the
# final exe. The documented baseline of the lost suites is printed as INFO:
#   - age-pinned version literals t_version / a1_version / f3_reread FAIL on
#     newer exes BY DESIGN (they pinned the wave's own version string);
#   - env-dependent v0230 / v0280 / v0290 had documented environment fails;
#   - v0170-0220 reported "(no summary line)" for the old summary format.
# Those are expected-baseline facts, not regressions; nothing here re-asserts
# a lost literal.
param(
    [string]$ExeDir,
    [string]$TbTest,
    [int]$ExpectedPlugins = 19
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
    Write-Host "FAIL: no TypeBox.exe under $ExeDir"; exit 2
}
if (-not (Test-Path -LiteralPath $TbTest)) {
    Write-Host "FAIL: no tbtest.exe at $TbTest"; exit 2
}

Write-Host '== documented baseline of the LOST suites (INFO, not asserts) =='
Write-Host '  age-pin  : t_version / a1_version / f3_reread fail on newer exes by design'
Write-Host '  env      : v0230 / v0280 / v0290 documented environment fails'
Write-Host '  summary  : v0170-0220 "(no summary line)" for the old summary format'
Write-Host ''

$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }

$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'regress' }

try {
    Write-Host '== carried laws (must PASS on every newer exe) =='

    # L1 fresh headless box writes no TypeBox.ini
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    # L2 dd-title: TypeBoxDropDown|count|sel|top|row (+ |s=N headless)
    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|\d+\|') 'L2_dd_title'

    # L3 /plugdebug: N | <key> ok <hits>/<avg>ms et <et>/<etavg>ms c<n>
    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box 'plugdebug: \d+ \| .+ (ok|idle|FAULT) \d+/\d+ms et \d+/\d+ms c\d+' 'L3_plugdebug'

    # L4 /checkconfig prefix (append-only tail OK)
    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig: ini '
    Assert-Ok ($cc -match 'checkconfig: ini (found|MISSING)') 'L4_checkconfig'

    # L5 headless dialogs are suppressed, never blocking
    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox' 'L5_dialog_law'

    # L6 power/timer/registry never execute headless: `would run/send/write`
    $due = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 3
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    [System.IO.File]::WriteAllText((Join-Path $box 'Timers.dat'),
        "1`t0`t$due`t$now`techo hello`n",
        (New-Object System.Text.UTF8Encoding($false)))
    Stop-Box $p
    $p = Start-Box $box
    if (-not $p) { Write-Host 'FAIL: host did not come up (L6)'; Summarize-Stand 'regress' }
    Start-Sleep -Milliseconds 5000
    Assert-LogWait $box 'scheduled: \[headless\] would run #1: echo hello' 'L6_timer_wouldrun'
    Tb $tb @('setmain', 'autostart on') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $ao = Get-BoxText $tb '\[headless\].*HKCU Run'
    Assert-Ok ($ao -match '\[headless\].*HKCU Run') 'L7_offlaw_registry'

    # L8 drags log `would drag:` only / payload proof headless
    Clear-BoxLog $box
    Tb $tb @('dragself') | Out-Null
    Assert-LogWait $box 'dragout: data ok' 'L8_drag_payload'

    # L9 probes never launch real programs (zero-new-PID guard)
    Tb $tb @('hygiene', (Join-Path $env:windir 'System32\calc.exe')) | Out-Null
    Tb $tb @('trustlamp') | Out-Null
    Tb $tb @('dangercheck') | Out-Null
    Start-Sleep -Milliseconds 800
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'L9_zero_new_pid'

    # L10 roster law: expected shipped plugin dlls for this wave
    $dlls = @(Get-ChildItem -LiteralPath (Join-Path $ExeDir 'Plugins') -Filter *.dll -ErrorAction SilentlyContinue)
    Assert-Ok ($dlls.Count -eq $ExpectedPlugins) 'L10_roster' ('expected ' + $ExpectedPlugins + ', got: ' + $dlls.Count)
}
finally {
    Stop-Box $p
}

Summarize-Stand 'regress'
