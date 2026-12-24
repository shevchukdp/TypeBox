# test-v0400.ps1 - v0.40.0 "cron" wave suite (plugin ladder wave 1).
#
# Run on a Windows box with the built host + full 20-plugin roster:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0400.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: all asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch box, no real program launched.
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI).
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
$plugDir = Join-Path $ExeDir 'Plugins'
if (-not (Test-Path -LiteralPath $plugDir)) {
    Write-Host "FAIL: no Plugins dir under $ExeDir (the suite needs the full roster)"; exit 2
}
$expectPlugins = 20
$actualPlugins = @(Get-ChildItem -LiteralPath $plugDir -Filter *.dll).Count
Assert-Ok ($actualPlugins -eq $expectPlugins) 'roster_20_dlls' ('got: ' + $actualPlugins)

# one GUI run at a time: refuse to start if any TypeBoxMain exists
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) {
    Write-Host "FAIL: another TypeBox instance is running - one GUI run at a time"; exit 2
}

function Get-MainAnswer {
    param([string]$TbTestPath, [string]$Regex, [int]$Tries = 8, [int]$SleepMs = 500)
    $raw = Get-BoxText $TbTestPath $Regex $Tries $SleepMs
    $m = [regex]::Match($raw, '(?s)maintext=\[(.*)\] r=\d+ gle=\d+')
    if ($m.Success) { return $m.Groups[1].Value }
    return ''
}
function Run-MainLine {
    param([string]$TbTestPath, [string]$Line)
    Tb $TbTestPath @('setmain', $Line) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
}

Write-Host "== phase 1: manifest, roster, ET and cron outputs =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'test-v0400' }

try {
    # fresh headless box writes no TypeBox.ini
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'fresh_no_ini'

    # cron manifest is accepted and the full roster loads without faults
    Assert-LogWait $box 'plugin manifest: cron ok \(words=1\)' 'manifest_cron_ok' 8000
    Write-Host ('LOGSNAP manifest lines: ' + (@(Read-BoxLog $box | Where-Object { $_ -match 'manifest|plugin load|cron|FAULT' }) -join ' || '))
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'no_fault_manifest' -Absent

    # ET templates are live in the dropdown while typing the cron word prefix
    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Clear-BoxLog $box
    Tb $tb @('setmain', 'c') | Out-Null
    Tb $tb @('mainkey', '82') | Out-Null      # type 'r' => prefix 'cr'
    Start-Sleep -Milliseconds 1200
    Tb $tb @('ddrows') | Out-Null
    Assert-LogWait $box 'ddrow\[\d+\].*cron 0 3 \* \* 1' 'et_row_cron_03' 4000
    Assert-Log $box 'ddrow\[\d+\].*cron next 5 0 3 \* \* 1' 'et_row_cron_next'

    # /plugdebug carries the full 20-plugin roster prefix and cron ET counters
    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box ('plugdebug: ' + $expectPlugins + ' \|') 'plugdebug_roster_20'
    Assert-Log $box 'cron ok \d+/\d+ms et [1-9]\d*/\d+ms c\d+' 'plugdebug_cron_et_calls'

    # human-readable descriptions + next runs
    Run-MainLine $tb 'cron 0 3 * * 1'
    $a1 = Get-MainAnswer $tb 'cron: Mondays 03:00'
    Assert-Ok ($a1 -match '^cron: Mondays 03:00 \| next 5: mon \d{4}-\d{2}-\d{2} 03:00(, mon \d{4}-\d{2}-\d{2} 03:00){4}$') 'cron_monday_0300' $a1

    Run-MainLine $tb 'cron next 3 0 3 * * 7'
    $a2 = Get-MainAnswer $tb 'cron: Sundays 03:00'
    Assert-Ok ($a2 -match '^cron: Sundays 03:00 \| next 3: sun \d{4}-\d{2}-\d{2} 03:00(, sun \d{4}-\d{2}-\d{2} 03:00){2}$') 'cron_sunday_0300' $a2

    Run-MainLine $tb 'cron */15 * * * *'
    $a3 = Get-MainAnswer $tb 'cron: every 15 minutes'
    Assert-Ok ($a3 -match '^cron: every 15 minutes \| next 5: [a-z]{3} \d{4}-\d{2}-\d{2} \d{2}:\d{2}(, [a-z]{3} \d{4}-\d{2}-\d{2} \d{2}:\d{2}){4}$') 'cron_step_15m' $a3

    Run-MainLine $tb 'cron 30 8 * * 1-5'
    $a4 = Get-MainAnswer $tb 'cron: Monday-Friday 08:30'
    Assert-Ok ($a4 -match '^cron: Monday-Friday 08:30 \| next 5: ') 'cron_weekdays_range' $a4

    Run-MainLine $tb 'cron 15 14 1 * *'
    $a5 = Get-MainAnswer $tb 'cron: day 1 14:15'
    Assert-Ok ($a5 -match '^cron: day 1 14:15 \| next 5: ') 'cron_dom_single' $a5

    Run-MainLine $tb 'cron 0 3 * jan mon'
    $a6 = Get-MainAnswer $tb 'cron: Mondays in January 03:00'
    Assert-Ok ($a6 -match '^cron: Mondays in January 03:00 \| next 5: mon \d{4}-01-\d{2} 03:00') 'cron_names_month_dow' $a6

    Run-MainLine $tb 'cron 99 3 * * 1'
    $e1 = Get-MainAnswer $tb 'cron: minute: invalid value'
    Assert-Ok ($e1 -eq 'cron: minute: invalid value') 'cron_bad_minute' $e1

    Run-MainLine $tb 'cron 0 3 * * 9'
    $e2 = Get-MainAnswer $tb 'cron: day-of-week: invalid value'
    Assert-Ok ($e2 -eq 'cron: day-of-week: invalid value') 'cron_bad_dow' $e2

    Run-MainLine $tb 'cron next 0 0 3 * * 1'
    $e3 = Get-MainAnswer $tb 'cron: next count must be 1-10'
    Assert-Ok ($e3 -eq 'cron: next count must be 1-10') 'cron_bad_next_count' $e3

    Run-MainLine $tb 'cron'
    $e4 = Get-MainAnswer $tb 'cron: usage:'
    Assert-Ok ($e4 -match '^cron: usage: cron <min> <hour> <dom> <month> <dow>') 'cron_usage' $e4

    # probes never launch real programs
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

    Assert-Log $box 'FAULTED' 'no_faulted_run' -Absent
}
finally {
    Stop-Box $p
}

Summarize-Stand 'test-v0400'
