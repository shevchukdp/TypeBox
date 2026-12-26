# test-v0440.ps1 - v0.44.0 "port" wave suite (plugin ladder wave 5).
#
# Run on a Windows box with the built host + full 24-plugin roster:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0440.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: all asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch box, no real program launched.
# The suite opens a loopback TCP listener in its own PowerShell process (same
# PID) on an ephemeral port, proves `port <N>` finds that PID through
# GetExtendedTcpTable, proves `port kill <N>` needs the two-press confirm and
# that headless answers `would kill` without touching the listener. A second
# scratch box sets [Port] Confirm=0 and proves the direct headless path.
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
$expectPlugins = 24
$actualPlugins = @(Get-ChildItem -LiteralPath $plugDir -Filter *.dll).Count
Assert-Ok ($actualPlugins -eq $expectPlugins) 'roster_24_dlls' ('got: ' + $actualPlugins)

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
function Start-LoopbackListener {
    $ip = [System.Net.IPAddress]::Loopback
    $l = New-Object System.Net.Sockets.TcpListener($ip, 0)
    $l.Start()
    return $l
}

Write-Host "== phase 1: manifest, roster, ET rows, lookup, confirm + headless kill =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'

$listener = Start-LoopbackListener
$listenerPort = [int]$listener.LocalEndpoint.Port
$freeProbe = Start-LoopbackListener
$freePort = [int]$freeProbe.LocalEndpoint.Port
$freeProbe.Stop()

$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'test-v0440' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'fresh_no_ini'
    Assert-LogWait $box 'plugin manifest: port ok \(words=1[ )]' 'manifest_port_ok' 8000
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'no_fault_manifest' -Absent

    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Clear-BoxLog $box
    Tb $tb @('setmain', 'p') | Out-Null
    Tb $tb @('mainkey', '79') | Out-Null      # type 'o' => prefix 'po'
    Start-Sleep -Milliseconds 1200
    Tb $tb @('ddrows') | Out-Null
    Assert-LogWait $box 'ddrow\[\d+\].*: port 80$' 'et_row_port_80' 4000
    Assert-Log $box 'ddrow\[\d+\].*: port kill 80$' 'et_row_port_kill_80'
    Assert-Log $box 'ddrow\[\d+\].*: port cancel$' 'et_row_port_cancel'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box ('plugdebug: ' + $expectPlugins + ' \|') 'plugdebug_roster_24'
    Assert-Log $box 'port ok \d+/\d+ms et [1-9]\d*/\d+ms c\d+' 'plugdebug_port_et_calls'

    Run-MainLine $tb 'port'
    $a0 = Get-MainAnswer $tb 'port: [0-9]+ socket\(s\)'
    Assert-Ok ($a0 -match '^port: [0-9]+ socket\(s\): ') 'port_list_inventory' $a0

    Run-MainLine $tb ('port ' + $listenerPort)
    $a1 = Get-MainAnswer $tb ('port: ' + $listenerPort + ' TCP pid=')
    Assert-Ok ($a1 -match ('^port: ' + $listenerPort + ' TCP pid=' + $PID + '(, .*)?$')) 'port_lookup_tcp_pid' $a1

    Run-MainLine $tb ('port ' + $freePort)
    $a2 = Get-MainAnswer $tb ('port: no listener on port ' + $freePort)
    Assert-Ok ($a2 -eq ('port: no listener on port ' + $freePort)) 'port_free_no_listener' $a2

    Run-MainLine $tb ('port kill ' + $listenerPort)
    $w1 = Get-MainAnswer $tb 'press again within'
    Assert-Ok ($w1 -eq ('port: press again within 60 s: port kill ' + $listenerPort)) 'port_kill_confirm' $w1

    Run-MainLine $tb ('port kill ' + $listenerPort)
    $w2 = Get-MainAnswer $tb ('\[headless\] would kill pid=' + $PID)
    Assert-Ok ($w2 -match ('^port: \[headless\] would kill pid=' + $PID + '(, pid=[0-9]+)* on port ' + $listenerPort + '$')) 'port_kill_headless' $w2

    Assert-Ok ($listener.Server.IsBound) 'port_kill_headless_listener_alive'

    Run-MainLine $tb 'port cancel'
    $c1 = Get-MainAnswer $tb 'confirmation cleared'
    Assert-Ok ($c1 -eq 'port: confirmation cleared - nothing was killed') 'port_cancel' $c1

    Run-MainLine $tb 'port 0'
    $e1 = Get-MainAnswer $tb 'port must be 1-65535'
    Assert-Ok ($e1 -eq 'port: port must be 1-65535') 'port_bad_zero' $e1

    Run-MainLine $tb 'port 65536'
    $e2 = Get-MainAnswer $tb 'port must be 1-65535'
    Assert-Ok ($e2 -eq 'port: port must be 1-65535') 'port_bad_high' $e2

    Run-MainLine $tb 'port abc'
    $e3 = Get-MainAnswer $tb 'port must be 1-65535'
    Assert-Ok ($e3 -eq 'port: port must be 1-65535') 'port_bad_text' $e3

    Run-MainLine $tb 'port kill abc'
    $e4 = Get-MainAnswer $tb 'port must be 1-65535'
    Assert-Ok ($e4 -eq 'port: port must be 1-65535') 'port_kill_bad_text' $e4

    Run-MainLine $tb 'port kill 65536'
    $e5 = Get-MainAnswer $tb 'port must be 1-65535'
    Assert-Ok ($e5 -eq 'port: port must be 1-65535') 'port_kill_bad_high' $e5

    Run-MainLine $tb 'port kill'
    $u1 = Get-MainAnswer $tb 'port: usage:'
    Assert-Ok ($u1 -eq 'port: usage: port [N|kill N|cancel]') 'port_kill_missing_usage' $u1

    Run-MainLine $tb ('port kill ' + $freePort)
    $w3 = Get-MainAnswer $tb 'press again within'
    Assert-Ok ($w3 -eq ('port: press again within 60 s: port kill ' + $freePort)) 'port_kill_free_confirm' $w3

    Run-MainLine $tb ('port kill ' + $freePort)
    $w4 = Get-MainAnswer $tb ('port: no listener on port ' + $freePort)
    Assert-Ok ($w4 -eq ('port: no listener on port ' + $freePort)) 'port_kill_free_no_listener' $w4

    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

    Assert-Log $box 'FAULTED' 'no_faulted_run' -Absent
}
finally {
    Stop-Box $p
    try { $listener.Stop() } catch { }
}

Write-Host "== phase 2: Confirm=0 skips the two-strike gate, headless still dry-run =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
[System.IO.File]::WriteAllText((Join-Path $box2 'TypeBox.ini'), "[Port]`r`nConfirm=0`r`n", (New-Object System.Text.UTF8Encoding($false)))
$listener2 = Start-LoopbackListener
$listenerPort2 = [int]$listener2.LocalEndpoint.Port
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0440' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-LogWait $box2 'plugin manifest: port ok \(words=1[ )]' 'port_phase2_manifest' 8000

    Run-MainLine $tb2 ('port kill ' + $listenerPort2)
    $w5 = Get-MainAnswer $tb2 ('\[headless\] would kill pid=' + $PID)
    Assert-Ok ($w5 -match ('^port: \[headless\] would kill pid=' + $PID + '(, pid=[0-9]+)* on port ' + $listenerPort2 + '$')) 'port_confirm_off_headless' $w5
    Assert-Ok ($listener2.Server.IsBound) 'port_confirm_off_listener_alive'
    Assert-Log $box2 'FAULTED' 'no_faulted_phase2' -Absent
}
finally {
    Stop-Box $p2
    try { $listener2.Stop() } catch { }
}

Summarize-Stand 'test-v0440'
