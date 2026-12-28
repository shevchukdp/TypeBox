# test-v0480.ps1 - v0.48.0 "uia-provider" wave suite (ROADMAP #76 / RI2 #184).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0480.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect ~29/29 asserts green, run TWICE per release law. THE ONE WAVE THAT
# FLIPS THE HEADLESS LAW ON PURPOSE: the UIA provider exists ONLY in GUI mode
# (3.1: no provider calls under TYPEBOX_HEADLESS=1), so phase 1 runs a real
# GUI box (TB_QUIET=1, scratch box, one GUI run at a time, NO Enter ever -
# the zero-new-PID guard still watches cmd/notepad) and phases 2-3 prove the
# headless dormancy + the 'would run' refusal on headless boxes. Pure ASCII
# on purpose (PS 5.1 reads non-BOM .ps1 as ANSI); the CJK alias is built from
# UTF-16 units and the box INI is written UTF-16LE+BOM. Row identity is
# cross-checked through the ddrows log dump (UTF-8 file read); the UIA dump
# asserts stay ASCII (names, counts, control types, selection, patterns).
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

# «日本語» = the CJK tail of the seeded alias name (UTF-16 units, ASCII-safe)
$cjkNihon = -join @([char]0x65E5, [char]0x672C, [char]0x8A9E)

function Start-GUIBox {
    # v0.48 law flip: the UIA provider exists ONLY in GUI mode, so this wave's
    # box must NOT see TYPEBOX_HEADLESS. TB_QUIET=1 stays (no console
    # chatter). tbtest's own PluginInjectGuard sets the var in ITS
    # environment only - the host process inherits THIS shell's environment,
    # which we clean here. Waits for the TypeBoxMain class like Start-Box.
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

function Start-TypingLine {
    param([string]$TbTestPath)
    $v = Tb $TbTestPath @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $TbTestPath @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
}

# The last-char trick (v0.39 law): WM_SETTEXT does not fire EN_CHANGE, so the
# drop-down only updates on a real keystroke. 'ni' plus the 'h' key is typed
# through the edit; BOTH seeded aliases (nihon..., nihome...) match the prefix
# 'nih' -> two rows, so the suite can prove Select moves the highlight.
# 'h' is VK_H = 0x48 = 72. (v0.48 CI lesson: the suite passed 104 - 'h's
# *character* code in Latin-1 (0x68) - but tbtest's mainkey takes a VK code, and
# 104 = 0x68 = VK_NUMPAD8, so the edit became 'ni8' (numpad 8), which fuzzy-
# matches nothing and fell back to the plugin-word rows. VK 78 = VK_N typed 'n'
# correctly in the v0.47 baseline, so VK 72 = VK_H types 'h' the same way.)
function Type-Nih {
    param([string]$TbTestPath)
    Tb $TbTestPath @('setmain', 'ni') | Out-Null
    Tb $TbTestPath @('mainkey', '72') | Out-Null
    Start-Sleep -Milliseconds 1200
}

function Parse-UiaRoot {
    # 'uia root=[name] ct=N children=N' -> hashtable (name may be empty)
    param([string[]]$Lines)
    $ln = @($Lines | Where-Object { $_ -match '^uia root=' }) | Select-Object -First 1
    if (-not $ln) { return $null }
    if ($ln -match '^uia root=\[(.*)\] ct=(\d+) children=(\d+)$') {
        return @{ Name = $Matches[1]; Ct = [int]$Matches[2]; Kids = [int]$Matches[3] }
    }
    return $null
}

function Parse-UiaRows {
    # 'uia row N=[name] sel=N ct=N pat=N' -> array of hashtables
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

function Dump-BoxTail {
    # v0.47 debug carry: the last log lines go into the FAIL detail so a dead
    # host leaves evidence in the CI log (where exactly it stopped).
    param([string]$BoxDir, [int]$N = 40)
    $lines = @(Read-BoxLog $BoxDir)
    return (($lines | Select-Object -Last $N) -join ' || ')
}

$guardBefore = Get-GuardPids

# v0.48 CI diagnostic: the host logs the UIA snapshot truth (open/items/sel/hdr)
# at every WM_GETOBJECT hand-out, so a row-count mismatch is self-explaining
# from the box log alone. Headless boxes never answer WM_GETOBJECT, so phases
# 2-3 stay silent either way.
$env:TYPEBOX_UIA_DBG = '1'

# The seeded box: two aliases sharing the 'nih' prefix, one with a CJK tail.
function Write-UiaIni {
    param([string]$BoxDir)
    # UTF-16LE+BOM: the alias name carries CJK and GetPrivateProfile* only
    # reads ANSI or UTF-16 INI files.
    $ini = "[UI]`r`nLanguage=en`r`n[Aliases]`r`nnihon " + $cjkNihon +
           " = notepad.exe`r`nnihome = calc.exe`r`n"
    [System.IO.File]::WriteAllText((Join-Path $BoxDir 'TypeBox.ini'), $ini,
        [System.Text.Encoding]::Unicode)
}

Write-Host "== phase 1: GUI box - the provider reads the drop-down =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
Write-UiaIni $box
$p = Start-GUIBox $box
if (-not $p) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0480' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box 'FAULTED' 'p1_startup_no_fault' -Absent
    Assert-LogWait $box 'TypeBox 0\.48\.0 started;' 'p1_host_started' 8000
    Start-TypingLine $tb
    Type-Nih $tb
    $dd = Tb $tb @('dd')
    $ddTxt = ($dd.Lines -join '')
    Assert-Ok ($ddTxt -match 'dd=vis=1') 'p1_dd_opens' `
        ($ddTxt + ' | box log tail: ' + (Dump-BoxTail $box))

    # the main-window root: Name = the typed line, ControlType Window, and
    # the open drop-down's rows are its children
    $u = Tb $tb @('uia')
    $root = Parse-UiaRoot $u.Lines
    Assert-Ok ($null -ne $root) 'p1_uia_root_parsed' (($u.Lines -join ' | '))
    if ($root) {
        Assert-Ok ($root.Name -eq 'nih') 'p1_main_root_name_is_line' ('name=[' + $root.Name + ']')
        Assert-Ok ($root.Ct -eq 50032) 'p1_main_root_ct_window' ('ct=' + $root.Ct)
        Assert-Ok ($root.Kids -ge 2) 'p1_main_root_children' ('kids=' + $root.Kids)
    }

    # the dd root: ControlType List, rows are ListItems, data rows carry the
    # Invoke pattern (pat=1); nothing is selected yet (the dd opens sel=-1)
    $u2 = Tb $tb @('uia', 'dd')
    $root2 = Parse-UiaRoot $u2.Lines
    Assert-Ok ($null -ne $root2) 'p1_uia_dd_root_parsed' (($u2.Lines -join ' | '))
    if ($root2) {
        Assert-Ok ($root2.Ct -eq 50008) 'p1_dd_root_ct_list' ('ct=' + $root2.Ct)
        Assert-Ok ($root2.Kids -ge 2) 'p1_dd_root_children' `
            ('kids=' + $root2.Kids + ' | raw: ' + ($u2.Lines -join ' | ') +
             ' | box: ' + (Dump-BoxTail $box 60))
    }
    $rows = @(Parse-UiaRows $u2.Lines)
    Assert-Ok ($rows.Count -ge 2) 'p1_rows_parsed' ('rows=' + $rows.Count + ' | raw: ' + ($u2.Lines -join ' | '))
    $patRows = @($rows | Where-Object { $_.Pat -eq 1 })
    Assert-Ok ($patRows.Count -ge 1) 'p1_invoke_pattern_present' `
        ('pat1=' + $patRows.Count + ' | raw: ' + ($u2.Lines -join ' | ') +
         ' | box: ' + (Dump-BoxTail $box 60))
    $selRows = @($rows | Where-Object { $_.Sel -eq 1 })
    Assert-Ok ($selRows.Count -eq 0) 'p1_no_selection_initially' ('selrows=' + $selRows.Count)

    # row identity through the proven ddrows log dump (UTF-8 file read): the
    # CJK alias is one of the rows the provider exposes
    [void](Tb $tb @('ddrows'))
    Assert-LogWait $box 'ddrow\[0\]' 'p1_ddrow_logged'
    $rowLogs = @(Read-BoxLog $box | Where-Object { $_ -match 'ddrow\[' })
    Assert-Ok (@($rowLogs | Where-Object { $_ -like ("*" + $cjkNihon + "*") }).Count -gt 0) `
        'p1_cjk_row_in_list' ($rowLogs -join ' | ')

    # Select moves the highlight (SelectionItem pattern) and runs nothing
    $a = Tb $tb @('uiselect', '1')
    Assert-Ok ($a.Code -eq 0) 'p1_uiselect_ok' `
        (($a.Lines -join ' ') + ' exit=' + $a.Code + ' | box: ' + (Dump-BoxTail $box 60))
    Start-Sleep -Milliseconds 600
    $u3 = Tb $tb @('uia', 'dd')
    $rows3 = @(Parse-UiaRows $u3.Lines)
    $sel3 = @($rows3 | Where-Object { $_.Sel -eq 1 })
    Assert-Ok ($sel3.Count -eq 1 -and $sel3[0].Idx -eq 1) 'p1_select_moved_to_row1' `
        ('selrows=' + (($sel3 | ForEach-Object { $_.Idx }) -join ',') +
         ' | raw: ' + ($u3.Lines -join ' | ') + ' | box: ' + (Dump-BoxTail $box 60))
    Assert-Log $box 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p
}

Write-Host "== phase 2: headless box - the provider never answers (3.1 law) =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
Write-UiaIni $box2
$p2 = Start-Box $box2      # common.ps1: TYPEBOX_HEADLESS=1 + TB_QUIET=1
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0480' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box2 'FAULTED' 'p2_startup_no_fault' -Absent
    Start-TypingLine $tb2
    Type-Nih $tb2
    $dd2 = Tb $tb2 @('dd')
    Assert-Ok (($dd2.Lines -join '') -match 'dd=vis=1') 'p2_dd_opens_headless' `
        (($dd2.Lines -join ''))

    # NO provider headless: ElementFromHandle falls through to the default
    # window provider, whose Name is the WINDOW TITLE - never the typed line.
    $u = Tb $tb2 @('uia')
    $root = Parse-UiaRoot $u.Lines
    Assert-Ok ($null -ne $root) 'p2_uia_root_parsed' (($u.Lines -join ' | '))
    if ($root) {
        Assert-Ok ($root.Name -eq 'TypeBox') 'p2_main_root_is_default_provider' `
            ('name=[' + $root.Name + ']')
    }
    # the dd root tells it even harder: our provider would report an EMPTY
    # name; the default provider reports the dd window title 'TypeBoxDropDown|...'.
    $u2 = Tb $tb2 @('uia', 'dd')
    $root2 = Parse-UiaRoot $u2.Lines
    Assert-Ok ($null -ne $root2) 'p2_uia_dd_root_parsed' (($u2.Lines -join ' | '))
    if ($root2) {
        Assert-Ok ($root2.Name -like 'TypeBoxDropDown|*') 'p2_dd_root_is_default_provider' `
            ('name=[' + $root2.Name + ']')
    }
    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: headless refusal - WM_APP+43 logs 'would run', runs nothing =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
Write-UiaIni $box3
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-v0480' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box3 'FAULTED' 'p3_startup_no_fault' -Absent
    Start-TypingLine $tb3
    Type-Nih $tb3
    # the provider's Invoke path, posted directly (a headless box has no
    # provider to call): the handler must refuse and log, never run
    Clear-BoxLog $box3
    $a = Tb $tb3 @('uia43', '0')
    Assert-Ok (($a.Lines -join '') -match 'uia43') 'p3_uia43_posted' (($a.Lines -join ''))
    Assert-LogWait $box3 'uia invoke: would run row 0' 'p3_would_run_logged' 5000
    Assert-Log $box3 'FAULTED' 'p3_no_fault_run' -Absent
}
finally {
    Stop-Box $p3
}

$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' `
    ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

Summarize-Stand 'test-v0480'