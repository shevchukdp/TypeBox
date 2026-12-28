# gate-v0480.ps1 - v0.48.0 "uia-provider" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0480.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.48.0 started;
#   2. roster law         Plugins\*.dll count    ->  24 (skeleton not in zip;
#                         the v0.48 wave adds NO plugin) and all five sidecar
#                         manifests (cron/httpcode/cleantemp/du/port) shipped;
#   3. carried laws       fresh box writes no TypeBox.ini; dd-title contract;
#                         /plugdebug prefix; /checkconfig prefix; headless
#                         dialog suppression; timer `would run`; registry
#                         off-law; drag payload proof; zero-new-PID guard;
#   4. uia probes         BOTH probe boxes run AFTER the gate-3 main box stops
#                         (the v0.46 L12 lesson: TypeBox_SingleInstance is a
#                         GLOBAL mutex - a second start forwards to the first
#                         instance and exits after its first log line):
#                         L12 GUI read-through on the release bytes: the
#                         provider answers WM_GETOBJECT, the main root carries
#                         the typed line as Name, the dd root is a List with
#                         the rows, and Select moves the highlight;
#                         L13 headless dormancy + refusal: the default window
#                         provider answers instead (Name = window title), and
#                         the WM_APP+43 path logs 'would run' and runs nothing;
#   5. wave suite         tests\suites\test-v0480.ps1 (the uia-provider
#                         suite) runs on the downloaded bytes.
# Exit 0 only when everything is green. Archive the release bytes forever in
# TypeBox-releases\v0.48.0\ afterwards (RELEASE.md).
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

# «日本語» = the CJK tail of the seeded alias name (UTF-16 units, ASCII-safe)
$cjkNihon = -join @([char]0x65E5, [char]0x672C, [char]0x8A9E)

function Write-UiaIni {
    param([string]$BoxDir)
    # UTF-16LE+BOM: the alias name carries CJK and GetPrivateProfile* only
    # reads ANSI or UTF-16 INI files.
    $ini = "[UI]`r`nLanguage=en`r`n[Aliases]`r`nnihon " + $cjkNihon +
           " = notepad.exe`r`nnihome = calc.exe`r`n"
    [System.IO.File]::WriteAllText((Join-Path $BoxDir 'TypeBox.ini'), $ini,
        [System.Text.Encoding]::Unicode)
}

function Start-GUIBox {
    # v0.48 law flip: the UIA provider exists ONLY in GUI mode - the probe
    # box must NOT see TYPEBOX_HEADLESS. TB_QUIET=1 stays.
    param([string]$BoxDir, [int]$TimeoutSec = 25)
    if (Test-Path Env:TYPEBOX_HEADLESS) { Remove-Item Env:TYPEBOX_HEADLESS }
    $env:TB_QUIET = '1'
    $tb = Join-Path $BoxDir 'tbtest.exe'
    $p = Start-Process -FilePath (Join-Path $BoxDir 'TypeBox.exe') -WorkingDirectory $BoxDir -PassThru
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if ($p.HasExited) { return $null }
        & $tb visible *> $null
        if ($LASTEXITCODE -ne 2) { return $p }
        Start-Sleep -Milliseconds 300
    }
    Stop-Box $p
    return $null
}

function Type-Nih {
    # last-char trick (v0.39 law): WM_SETTEXT does not fire EN_CHANGE, so the
    # drop-down only updates on a real keystroke; both seeded aliases match
    # the prefix 'nih'.
    param([string]$TbTestPath)
    Tb $TbTestPath @('setmain', 'ni') | Out-Null
    Tb $TbTestPath @('mainkey', '104') | Out-Null
    Start-Sleep -Milliseconds 1200
}

function Parse-UiaRoot {
    param([string[]]$Lines)
    $ln = @($Lines | Where-Object { $_ -match '^uia root=' }) | Select-Object -First 1
    if (-not $ln) { return $null }
    if ($ln -match '^uia root=\[(.*)\] ct=(\d+) children=(\d+)$') {
        return @{ Name = $Matches[1]; Ct = [int]$Matches[2]; Kids = [int]$Matches[3] }
    }
    return $null
}

function Parse-UiaRows {
    param([string[]]$Lines)
    $rows = @()
    foreach ($ln in $Lines) {
        if ($ln -match '^uia row (\d+)=(.*)\] sel=(-?\d+) ct=(\d+) pat=(\d+)$') {
            $rows += @{ Idx = [int]$Matches[1]; Name = $Matches[2]; Sel = [int]$Matches[3];
                        Ct = [int]$Matches[4]; Pat = [int]$Matches[5] }
        }
    }
    return $rows
}

Write-Host "== gate 1: version pin =="
$verBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $verBox
$vp = Start-Box $verBox
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0480' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.48\.0 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.48\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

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
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0480' }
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
    if (-not $p) { Write-Host 'FAIL: host did not come up (timer law)'; Summarize-Stand 'gate-v0480' }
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

# v0.48 uia probe 1 (GUI read-through on the RELEASE bytes). Runs while NO
# other TypeBox instance is alive (v0.46 L12 lesson - GLOBAL single-instance
# mutex). The provider must answer WM_GETOBJECT: main root Name = the typed
# line + Window control type, dd root = List, rows = ListItems with the Invoke
# pattern, and Select moves the highlight without running anything.
Write-Host "== probe L12: GUI read-through on the downloaded bytes =="
$boxL = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxL
Write-UiaIni $boxL
$pL = Start-GUIBox $boxL
if (-not $pL) { Write-Host 'FAIL: host did not come up (uia GUI probe)'; Summarize-Stand 'gate-v0480' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $boxL 'FAULTED' 'L12_startup_no_fault' -Absent
    $tbL = Join-Path $boxL 'tbtest.exe'
    $v = Tb $tbL @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tbL @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Type-Nih $tbL
    $ddL = Tb $tbL @('dd')
    Assert-Ok (($ddL.Lines -join '') -match 'dd=vis=1') 'L12_dd_opens' (($ddL.Lines -join ''))
    $u = Tb $tbL @('uia')
    $root = Parse-UiaRoot $u.Lines
    Assert-Ok ($null -ne $root) 'L12_uia_root_parsed' (($u.Lines -join ' | '))
    if ($root) {
        Assert-Ok ($root.Name -eq 'nih') 'L12_main_root_name_is_line' ('name=[' + $root.Name + ']')
        Assert-Ok ($root.Ct -eq 50032) 'L12_main_root_ct_window' ('ct=' + $root.Ct)
        Assert-Ok ($root.Kids -ge 2) 'L12_main_root_children' ('kids=' + $root.Kids)
    }
    $u2 = Tb $tbL @('uia', 'dd')
    $root2 = Parse-UiaRoot $u2.Lines
    Assert-Ok ($null -ne $root2 -and $root2.Ct -eq 50008) 'L12_dd_root_ct_list' `
        (($u2.Lines | Select-Object -First 1))
    $rows = Parse-UiaRows $u2.Lines
    $patRows = @($rows | Where-Object { $_.Pat -eq 1 })
    Assert-Ok ($patRows.Count -ge 1) 'L12_invoke_pattern_present' ('pat1=' + $patRows.Count)
    $a = Tb $tbL @('uiselect', '1')
    Assert-Ok ($a.Code -eq 0) 'L12_uiselect_ok' (($a.Lines -join ' ') + ' exit=' + $a.Code)
    Start-Sleep -Milliseconds 600
    $u3 = Tb $tbL @('uia', 'dd')
    $rows3 = Parse-UiaRows $u3.Lines
    $sel3 = @($rows3 | Where-Object { $_.Sel -eq 1 })
    Assert-Ok ($sel3.Count -eq 1 -and $sel3[0].Idx -eq 1) 'L12_select_moved_to_row1' `
        ('selrows=' + (($sel3 | ForEach-Object { $_.Idx }) -join ','))
    Assert-Log $boxL 'FAULTED' 'L12_no_fault_run' -Absent
}
finally {
    Stop-Box $pL
}

# v0.48 uia probe 2 (headless dormancy + refusal): with TYPEBOX_HEADLESS=1 the
# host must NOT answer WM_GETOBJECT - the default window provider shows up
# instead (Name = the window title) - and the WM_APP+43 Invoke path must log
# 'would run row 0' and run nothing.
Write-Host "== probe L13: headless dormancy + refusal on the downloaded bytes =="
$boxM = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxM
Write-UiaIni $boxM
$pM = Start-Box $boxM
if (-not $pM) { Write-Host 'FAIL: host did not come up (uia headless probe)'; Summarize-Stand 'gate-v0480' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $boxM 'FAULTED' 'L13_startup_no_fault' -Absent
    $tbM = Join-Path $boxM 'tbtest.exe'
    $v = Tb $tbM @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tbM @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Type-Nih $tbM
    $u = Tb $tbM @('uia')
    $root = Parse-UiaRoot $u.Lines
    Assert-Ok ($null -ne $root) 'L13_uia_root_parsed' (($u.Lines -join ' | '))
    if ($root) {
        Assert-Ok ($root.Name -eq 'TypeBox') 'L13_main_root_is_default_provider' `
            ('name=[' + $root.Name + ']')
    }
    $u2 = Tb $tbM @('uia', 'dd')
    $root2 = Parse-UiaRoot $u2.Lines
    Assert-Ok ($null -ne $root2 -and $root2.Name -like 'TypeBoxDropDown|*') 'L13_dd_root_is_default_provider' `
        (($u2.Lines | Select-Object -First 1))
    Clear-BoxLog $boxM
    [void](Tb $tbM @('uia43', '0'))
    Assert-LogWait $boxM 'uia invoke: would run row 0' 'L13_would_run_logged' 5000
    Assert-Log $boxM 'FAULTED' 'L13_no_fault_run' -Absent
}
finally {
    Stop-Box $pM
}

Write-Host "== gate 5: wave suite on the downloaded bytes =="
$suite = Join-Path (Split-Path $PSScriptRoot -Parent | Split-Path -Parent) 'tests\suites\test-v0480.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v3_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Write-Host ''
Write-Host 'Archive the release bytes forever: TypeBox-releases\v0.48.0\ (RELEASE.md).'
Summarize-Stand 'gate-v0480'