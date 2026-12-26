# test-v0420.ps1 - v0.42.0 "cleantemp" wave suite (plugin ladder wave 3).
#
# Run on a Windows box with the built host + full 22-plugin roster:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0420.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: all asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch box, no real program launched.
# The wipe side effect is exercised against a private TEMP folder in the
# scratch box; headless must answer `would clean` and leave the files intact.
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
$expectPlugins = 22
$actualPlugins = @(Get-ChildItem -LiteralPath $plugDir -Filter *.dll).Count
Assert-Ok ($actualPlugins -eq $expectPlugins) 'roster_22_dlls' ('got: ' + $actualPlugins)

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
function Write-BytesFile {
    param([string]$Path, [string]$Text)
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

Write-Host "== phase 1: manifest, roster, ET rows, confirm + headless wipe =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$tmpDir = Join-Path $box 'tmpclean'
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null
Write-BytesFile (Join-Path $tmpDir 'a.tmp') '1234567'
Write-BytesFile (Join-Path $tmpDir 'b.log') '12345'
$oldTemp = $env:TEMP
$oldTmp = $env:TMP
$env:TEMP = $tmpDir
$env:TMP = $tmpDir
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'test-v0420' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'fresh_no_ini'
    Assert-LogWait $box 'plugin manifest: cleantemp ok \(words=1[ )]' 'manifest_cleantemp_ok' 8000
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'no_fault_manifest' -Absent

    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Clear-BoxLog $box
    Tb $tb @('setmain', 'cleant') | Out-Null
    Tb $tb @('mainkey', '69') | Out-Null      # type 'e' => prefix 'cleante'
    Start-Sleep -Milliseconds 1200
    Tb $tb @('ddrows') | Out-Null
    Assert-LogWait $box 'ddrow\[\d+\].*cleantemp list' 'et_row_cleantemp_list' 4000
    Assert-Log $box 'ddrow\[\d+\].*cleantemp wipe' 'et_row_cleantemp_wipe'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box ('plugdebug: ' + $expectPlugins + ' \|') 'plugdebug_roster_22'
    Assert-Log $box 'cleantemp ok \d+/\d+ms et [1-9]\d*/\d+ms c\d+' 'plugdebug_cleantemp_et_calls'

    Run-MainLine $tb 'cleantemp list'
    $a1 = Get-MainAnswer $tb 'cleantemp: temp inventory'
    Assert-Ok ($a1 -eq 'cleantemp: temp inventory: 2 file(s), 12 byte(s)') 'cleantemp_inventory' $a1

    Run-MainLine $tb 'cleantemp wipe'
    $w1 = Get-MainAnswer $tb 'press again within'
    Assert-Ok ($w1 -eq 'cleantemp: press again within 60 s: cleantemp wipe') 'cleantemp_wipe_confirm' $w1

    Run-MainLine $tb 'cleantemp wipe'
    $w2 = Get-MainAnswer $tb '\[headless\] would clean'
    Assert-Ok ($w2 -eq 'cleantemp: [headless] would clean 2 file(s), 12 byte(s)') 'cleantemp_wipe_headless' $w2

    $keepA = Test-Path -LiteralPath (Join-Path $tmpDir 'a.tmp')
    $keepB = Test-Path -LiteralPath (Join-Path $tmpDir 'b.log')
    $keepBytes = 0
    if ($keepA) { $keepBytes += (Get-Item -LiteralPath (Join-Path $tmpDir 'a.tmp')).Length }
    if ($keepB) { $keepBytes += (Get-Item -LiteralPath (Join-Path $tmpDir 'b.log')).Length }
    Assert-Ok ($keepA -and $keepB -and ($keepBytes -eq 12)) 'cleantemp_files_untouched' ('bytes: ' + $keepBytes)

    Run-MainLine $tb 'cleantemp cancel'
    $c1 = Get-MainAnswer $tb 'confirmation cleared'
    Assert-Ok ($c1 -eq 'cleantemp: confirmation cleared - nothing was wiped') 'cleantemp_cancel' $c1

    Run-MainLine $tb 'cleantemp bogus'
    $u1 = Get-MainAnswer $tb 'cleantemp: usage:'
    Assert-Ok ($u1 -eq 'cleantemp: usage: cleantemp [list|wipe|cancel]') 'cleantemp_usage' $u1

    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

    Assert-Log $box 'FAULTED' 'no_faulted_run' -Absent
}
finally {
    Stop-Box $p
    $env:TEMP = $oldTemp
    $env:TMP = $oldTmp
}

Write-Host "== phase 2: Confirm=0 skips the two-strike gate, headless still dry-run =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
$tmp2 = Join-Path $box2 'tmpclean2'
New-Item -ItemType Directory -Path $tmp2 -Force | Out-Null
Write-BytesFile (Join-Path $tmp2 'c.tmp') '123'
Write-BytesFile (Join-Path $tmp2 'd.tmp') '1234'
[System.IO.File]::WriteAllText((Join-Path $box2 'TypeBox.ini'), "[CleanTemp]`r`nConfirm=0`r`n", (New-Object System.Text.UTF8Encoding($false)))
$oldTemp2 = $env:TEMP
$oldTmp2 = $env:TMP
$env:TEMP = $tmp2
$env:TMP = $tmp2
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0420' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-LogWait $box2 'plugin manifest: cleantemp ok \(words=1[ )]' 'cleantemp_phase2_manifest' 8000
    Run-MainLine $tb2 'cleantemp wipe'
    $w3 = Get-MainAnswer $tb2 '\[headless\] would clean'
    Assert-Ok ($w3 -eq 'cleantemp: [headless] would clean 2 file(s), 7 byte(s)') 'cleantemp_confirm_off_headless' $w3
    $keepC = Test-Path -LiteralPath (Join-Path $tmp2 'c.tmp')
    $keepD = Test-Path -LiteralPath (Join-Path $tmp2 'd.tmp')
    Assert-Ok ($keepC -and $keepD) 'cleantemp_confirm_off_files_untouched'
    Assert-Log $box2 'FAULTED' 'no_faulted_phase2' -Absent
}
finally {
    Stop-Box $p2
    $env:TEMP = $oldTemp2
    $env:TMP = $oldTmp2
}

Summarize-Stand 'test-v0420'
