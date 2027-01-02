# test-v0570.ps1 - v0.57.0 "console menu + Settings buttons + autostart UI" suite.
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0570.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Proves three user-reported fixes under TYPEBOX_HEADLESS=1:
#   1) WM_CONTEXTMENU on the main EDIT is intercepted by EditProc (not the stock
#      Windows Edit menu) and reaches ShowConsoleMenu; IDCT_ALIAS_FROM_LINE
#      dispatch creates an alias draft and OK saves it to TypeBox.ini.
#   2) Settings OK/Apply/Cancel are below the page container, hit-test to the
#      button itself, are visible + WS_TABSTOP, and BM_CLICK reaches their ids.
#   3) Appearance page has the autostart checkbox (GWLP_ID 130): loaded from the
#      registry, Apply under headless logs would-write/would-delete and NEVER
#      mutates HKCU Run.
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 files as ANSI).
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
if (-not (Test-Path -LiteralPath (Join-Path $ExeDir 'Plugins'))) {
    Write-Host "FAIL: no Plugins dir under $ExeDir"; exit 2
}

$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) {
    Write-Host "FAIL: another TypeBox instance is running - one GUI run at a time"; exit 2
}

function Run-MainLine {
    param([string]$TbTestPath, [string]$Line, [int]$SleepMs = 1200)
    Tb $TbTestPath @('setmain', $Line) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds $SleepMs
}

function Wait-Settings {
    param([string]$TbTestPath, [string]$Want)
    for ($i = 0; $i -lt 20; $i++) {
        $s = ($(Tb $TbTestPath @('settings')).Lines -join '')
        if ($s -match ('settings=' + $Want)) { return $true }
        Start-Sleep -Milliseconds 200
    }
    return $false
}

function Make-Visible {
    param([string]$TbTestPath)
    $v = (Tb $TbTestPath @('visible')).Lines -join ''
    if ($v -match 'visible=0') {
        Tb $TbTestPath @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
}

function Get-RunTypeBox {
    $rp = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
    if ($rp -and ($rp.PSObject.Properties.Name -contains 'TypeBox')) {
        return [string]$rp.TypeBox
    }
    return $null
}

$guardBefore = Get-GuardPids
$exeDirBefore = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$boxPids = @()
$boxes = @()

Write-Host "== phase 0: clean headless boot =="
$box0 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box0
$tb0 = Join-Path $box0 'tbtest.exe'
$p0 = Start-Box $box0
if (-not $p0) { Write-Host 'FAIL: host did not come up (phase 0)'; Summarize-Stand 'test-v0570' }
$boxPids += [int]$p0.Id
$boxes += $box0
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box0 'FAULTED' 'p0_startup_no_fault' -Absent
    Assert-LogWait $box0 'TypeBox \d+\.\d+\.\d+ started;' 'p0_host_started' 8000
}
finally {
    Stop-Box $p0
}

Write-Host "== phase 1: Edit WM_CONTEXTMENU interception + menu alias dispatch =="
$box1 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box1
$tb1 = Join-Path $box1 'tbtest.exe'
$p1 = Start-Box $box1
if (-not $p1) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0570' }
$boxPids += [int]$p1.Id
$boxes += $box1
try {
    Start-Sleep -Milliseconds 2500
    Make-Visible $tb1
    Clear-BoxLog $box1
    $ec = Tb $tb1 @('editctx')
    Assert-Ok ((($ec.Lines -join ' ')) -match 'editctx ok=1 r=0') 'p1_editctx_handled_zero' (($ec.Lines -join ' '))
    Assert-Log $box1 'ctxmenu: edit right-click handled' 'p1_editctx_handler'
    Assert-LogWait $box1 'ctxmenu: headless popup suppressed' 'p1_ctxmenu_built' 3000

    Clear-BoxLog $box1
    Tb $tb1 @('setmain', 'C:\Windows\System32\notepad.exe') | Out-Null
    $cm = Tb $tb1 @('ctxid', '9117')
    Assert-Ok ((($cm.Lines -join ' ')) -match 'ctxid id=9117 ok=1') 'p1_alias_from_line_dispatch' (($cm.Lines -join ' '))
    Assert-Ok (Wait-Settings $tb1 '1') 'p1_alias_open_settings'
    $cl = Tb $tb1 @('clickid', '101')
    Assert-Ok ((($cl.Lines -join ' ')) -match 'clicked=101') 'p1_alias_ok_clicked' (($cl.Lines -join ' '))
    Assert-Ok (Wait-Settings $tb1 '0') 'p1_alias_settings_closed'
    Start-Sleep -Milliseconds 600
    $ini1 = Join-Path $box1 'TypeBox.ini'
    $iniRaw = if (Test-Path -LiteralPath $ini1) { Get-Content -LiteralPath $ini1 -Raw } else { '' }
    Assert-Ok ($iniRaw -match 'notepad=C:\\Windows\\System32\\notepad\.exe') 'p1_alias_saved_to_ini'
    Assert-Log $box1 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p1
}

Write-Host "== phase 2: Settings buttons hit-test / click / tabstop =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0570' }
$boxPids += [int]$p2.Id
$boxes += $box2
try {
    Start-Sleep -Milliseconds 2500
    Make-Visible $tb2
    Run-MainLine $tb2 '/config'
    Assert-Ok (Wait-Settings $tb2 '1') 'p2_settings_open'

    foreach ($id in @(101, 102, 103)) {
        $bi = Tb $tb2 @('btninfo', "$id")
        $line = ($bi.Lines -join ' ')
        $pat = 'btninfo id=' + $id + ' rect=(-?\d+),(-?\d+),(\d+)x(\d+) client=(\d+)x(\d+) hitid=' + $id + ' hitcls=[Bb]utton vis=1 tab=1'
        $m = [regex]::Match($line, $pat)
        Assert-Ok ($m.Success) ('p2_btn_' + $id + '_hit_visible_tab') $line
        if ($m.Success) {
            $bx = [int]$m.Groups[1].Value
            $by = [int]$m.Groups[2].Value
            $bw = [int]$m.Groups[3].Value
            $bh = [int]$m.Groups[4].Value
            $cw = [int]$m.Groups[5].Value
            $ch = [int]$m.Groups[6].Value
            Assert-Ok ($bx -ge 0 -and $by -ge 0 -and ($bx + $bw) -le $cw -and ($by + $bh) -le $ch) ('p2_btn_' + $id + '_inside_client') $line
        }
    }

    Clear-BoxLog $box2
    $ap = Tb $tb2 @('clickid', '102')
    Assert-Ok ((($ap.Lines -join ' ')) -match 'clicked=102') 'p2_apply_clicked' (($ap.Lines -join ' '))
    Assert-LogWait $box2 'settings applied' 'p2_apply_live' 4000
    Assert-Ok (Wait-Settings $tb2 '1') 'p2_apply_keeps_dialog'

    Clear-BoxLog $box2
    $cn = Tb $tb2 @('clickid', '103')
    Assert-Ok ((($cn.Lines -join ' ')) -match 'clicked=103') 'p2_cancel_clicked' (($cn.Lines -join ' '))
    Assert-Ok (Wait-Settings $tb2 '0') 'p2_cancel_closes_dialog'

    Run-MainLine $tb2 '/config'
    Assert-Ok (Wait-Settings $tb2 '1') 'p2_settings_reopen'
    Clear-BoxLog $box2
    $ok = Tb $tb2 @('clickid', '101')
    Assert-Ok ((($ok.Lines -join ' ')) -match 'clicked=101') 'p2_ok_clicked' (($ok.Lines -join ' '))
    Assert-LogWait $box2 'settings applied' 'p2_ok_live' 4000
    Assert-Ok (Wait-Settings $tb2 '0') 'p2_ok_closes_dialog'
    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: autostart checkbox UI (registry-backed, headless dry-run) =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
$regBefore = Get-RunTypeBox
$regPresent = ($regBefore -ne $null)
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-v0570' }
$boxPids += [int]$p3.Id
$boxes += $box3
try {
    Start-Sleep -Milliseconds 2500
    Make-Visible $tb3
    Run-MainLine $tb3 '/config'
    Assert-Ok (Wait-Settings $tb3 '1') 'p3_settings_open'
    $gc = Tb $tb3 @('getcheck', '130')
    $gcLine = ($gc.Lines -join ' ')
    $wantInit = if ($regPresent) { 1 } else { 0 }
    Assert-Ok ($gcLine -match ('check id=130 state=' + $wantInit)) 'p3_checkbox_reflects_registry' $gcLine

    $want = if ($regPresent) { '0' } else { '1' }
    $sc = Tb $tb3 @('setcheck', '130', $want)
    Assert-Ok ((($sc.Lines -join ' ')) -match ('setcheck id=130 state=' + $want)) 'p3_checkbox_set_opposite' (($sc.Lines -join ' '))
    Clear-BoxLog $box3
    $ap3 = Tb $tb3 @('clickid', '102')
    Assert-Ok ((($ap3.Lines -join ' ')) -match 'clicked=102') 'p3_apply_clicked' (($ap3.Lines -join ' '))
    $kind = if ($want -eq '1') { 'write' } else { 'delete' }
    Assert-LogWait $box3 ('autostart: \[headless\] would ' + $kind + ' HKCU Run') 'p3_autostart_headless_dryrun' 4000

    $regAfter = Get-RunTypeBox
    Assert-Ok ($regAfter -ceq $regBefore) 'p3_registry_unchanged' ('before=[' + $regBefore + '] after=[' + $regAfter + ']')
    $gc2 = Tb $tb3 @('getcheck', '130')
    Assert-Ok ((($gc2.Lines -join ' ')) -match ('check id=130 state=' + $wantInit)) 'p3_checkbox_resync_from_registry' (($gc2.Lines -join ' '))

    $cn3 = Tb $tb3 @('clickid', '103')
    Assert-Ok ((($cn3.Lines -join ' ')) -match 'clicked=103') 'p3_cancel_clicked' (($cn3.Lines -join ' '))
    Assert-Ok (Wait-Settings $tb3 '0') 'p3_cancel_closes_dialog'

    Clear-BoxLog $box3
    Run-MainLine $tb3 'autostart on'
    Assert-LogWait $box3 'autostart: \[headless\] would write HKCU Run' 'p3_autostart_word_dryrun' 3000
    $regAfter2 = Get-RunTypeBox
    Assert-Ok ($regAfter2 -ceq $regBefore) 'p3_registry_unchanged_after_word' ('before=[' + $regBefore + '] after=[' + $regAfter2 + ']')
    Assert-Log $box3 'FAULTED' 'p3_no_fault_run' -Absent
}
finally {
    Stop-Box $p3
}

Write-Host "== phase 4: guards =="
$allLaunchHits = @()
foreach ($b in $boxes) {
    $allLaunchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
}
Assert-Ok ($allLaunchHits.Count -eq 0) 'p4_zero_launch_log' ('launch evidence: ' + ($allLaunchHits -join ' || '))

Start-Sleep -Milliseconds 2500
$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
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
Assert-Ok ($violations.Count -eq 0) 'p4_zero_new_pid' `
    ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))

$exeDirAfter = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$newExeFiles = @($exeDirAfter | Where-Object { $exeDirBefore -notcontains $_ })
Assert-Ok ($newExeFiles.Count -eq 0) 'p4_no_new_files' `
    ('newFiles: ' + ($newExeFiles -join ','))

Summarize-Stand 'test-v0570'
