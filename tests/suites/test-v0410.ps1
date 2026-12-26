# test-v0410.ps1 - v0.41.0 "httpcode" wave suite (plugin ladder wave 2).
#
# Run on a Windows box with the built host + full 21-plugin roster:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0410.ps1 `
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
$expectPlugins = 21
$actualPlugins = @(Get-ChildItem -LiteralPath $plugDir -Filter *.dll).Count
Assert-Ok ($actualPlugins -eq $expectPlugins) 'roster_21_dlls' ('got: ' + $actualPlugins)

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

Write-Host "== phase 1: manifest, roster, ET and httpcode outputs =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'test-v0410' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'fresh_no_ini'

    Assert-LogWait $box 'plugin manifest: httpcode ok \(words=1[ )]' 'manifest_httpcode_ok' 8000
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'no_fault_manifest' -Absent

    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Clear-BoxLog $box
    Tb $tb @('setmain', 'h') | Out-Null
    Tb $tb @('mainkey', '84') | Out-Null      # type 't' => prefix 'ht'
    Start-Sleep -Milliseconds 1200
    Tb $tb @('ddrows') | Out-Null
    Assert-LogWait $box 'ddrow\[\d+\].*httpcode 404' 'et_row_httpcode_404' 4000
    Assert-Log $box 'ddrow\[\d+\].*httpcode bad gateway' 'et_row_httpcode_bad_gateway'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box ('plugdebug: ' + $expectPlugins + ' \|') 'plugdebug_roster_21'
    Assert-Log $box 'httpcode ok \d+/\d+ms et [1-9]\d*/\d+ms c\d+' 'plugdebug_httpcode_et_calls'

    Run-MainLine $tb 'httpcode 404'
    $a1 = Get-MainAnswer $tb 'httpcode: 404 Not Found'
    Assert-Ok ($a1 -match '^httpcode: 404 Not Found - the requested resource could not be found$') 'httpcode_404' $a1

    Run-MainLine $tb 'httpcode 503'
    $a2 = Get-MainAnswer $tb 'httpcode: 503 Service Unavailable'
    Assert-Ok ($a2 -match '^httpcode: 503 Service Unavailable - ') 'httpcode_503' $a2

    Run-MainLine $tb 'httpcode not found'
    $a3 = Get-MainAnswer $tb 'httpcode: 404 Not Found'
    Assert-Ok ($a3 -match '^httpcode: 404 Not Found - ') 'httpcode_words_not_found' $a3

    Run-MainLine $tb 'httpcode bad gateway'
    $a4 = Get-MainAnswer $tb 'httpcode: 502 Bad Gateway'
    Assert-Ok ($a4 -match '^httpcode: 502 Bad Gateway - ') 'httpcode_words_bad_gateway' $a4

    Run-MainLine $tb 'httpcode 500'
    $a5 = Get-MainAnswer $tb 'httpcode: 500 Internal Server Error'
    Assert-Ok ($a5 -match '^httpcode: 500 Internal Server Error - ') 'httpcode_500' $a5

    Run-MainLine $tb 'httpcode 999'
    $e1 = Get-MainAnswer $tb 'httpcode: code must be'
    Assert-Ok ($e1 -eq 'httpcode: code must be a 4xx or 5xx HTTP status') 'httpcode_bad_code_range' $e1

    Run-MainLine $tb 'httpcode abc'
    $e2 = Get-MainAnswer $tb 'httpcode: no match'
    Assert-Ok ($e2 -match "^httpcode: no match for 'abc' in offline 4xx/5xx table$") 'httpcode_unknown_words' $e2

    Run-MainLine $tb 'httpcode'
    $e3 = Get-MainAnswer $tb 'httpcode: usage:'
    Assert-Ok ($e3 -eq 'httpcode: usage: httpcode <code> | httpcode <words>') 'httpcode_usage' $e3

    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

    Assert-Log $box 'FAULTED' 'no_faulted_run' -Absent
}
finally {
    Stop-Box $p
}

Summarize-Stand 'test-v0410'
