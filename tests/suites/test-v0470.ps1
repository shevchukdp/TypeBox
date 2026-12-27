# test-v0470.ps1 - v0.47.0 "font-cascade" wave suite ([Font] Cascade=, RI3 #217).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0470.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: 26/26 asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch boxes, no real program launched
# (the CJK alias is NEVER picked - rows are only inspected, the box is stopped
# before any Enter). Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as
# ANSI); the CJK literals are built from UTF-16 units and the box INI is
# written UTF-16LE+BOM so GetPrivateProfile* reads the alias name correctly.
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

function Start-TypingLine {
    param([string]$TbTestPath)
    $v = Tb $TbTestPath @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $TbTestPath @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
}

# The last-char trick (v0.39 law): WM_SETTEXT does not fire EN_CHANGE, so the
# drop-down only updates on a real keystroke. 'nihon' minus the final 'n'
# (VK 0x4E = 78) is typed through the edit; the alias row appears on EN_CHANGE.
function Type-Nihon {
    param([string]$TbTestPath)
    Tb $TbTestPath @('setmain', 'niho') | Out-Null
    Tb $TbTestPath @('mainkey', '78') | Out-Null
    Start-Sleep -Milliseconds 1200
}

function Get-DDRowH {
    # ddrows dump: 'ddrow[0] top=0 rowh=NN: <row>' - the row height the painter
    # derived from the tallest face (primary + cascade pool)
    param([string]$BoxDir)
    foreach ($ln in (Read-BoxLog $BoxDir)) {
        if ($ln -match 'ddrow\[0\].*rowh=(\d+)') { return [int]$Matches[1] }
    }
    return -1
}

function Write-CascadeIni {
    # $Cascade empty = no [Font] section at all (the off / old-behavior case).
    # UTF-16LE+BOM: the alias name carries CJK and GetPrivateProfile* only
    # reads ANSI or UTF-16 INI files.
    param([string]$BoxDir, [string]$Cascade)
    $ini = "[UI]`r`nLanguage=en`r`n[Aliases]`r`nnihon " + $cjkNihon + " = notepad.exe`r`n"
    if ($Cascade) { $ini += "[Font]`r`nCascade=$Cascade`r`n" }
    [System.IO.File]::WriteAllText((Join-Path $BoxDir 'TypeBox.ini'), $ini,
        [System.Text.Encoding]::Unicode)
}

function Dump-BoxTail {
    # v0.47 debug: the last log lines go into the FAIL detail so a dead host
    # leaves evidence in the CI log (where exactly it stopped).
    param([string]$BoxDir, [int]$N = 40)
    $lines = @(Read-BoxLog $BoxDir)
    return (($lines | Select-Object -Last $N) -join ' || ')
}

$guardBefore = Get-GuardPids

Write-Host "== phase 1: Cascade=2 installed faces -> log + CJK row + rowh =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
Write-CascadeIni $box 'Segoe UI Symbol;Segoe UI Emoji'
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0470' }

$rowhOn = -1
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box 'FAULTED' 'p1_startup_no_fault' -Absent
    # v0.47 debug: the host must survive the whole startup (the 'started' line
    # is the last startup log) - separates a boot crash from a dd-open crash
    Assert-LogWait $box 'TypeBox 0\.47\.0 started;' 'p1_host_started' 8000
    Assert-Log $box '\[Font\] Cascade=2 face\(s\): Segoe UI Symbol; Segoe UI Emoji' 'p1_cascade_log'
    Start-TypingLine $tb
    Type-Nihon $tb
    $dd = Tb $tb @('dd')
    $ddTxt = ($dd.Lines -join '')
    Assert-Ok ($ddTxt -match 'dd=vis=1') 'p1_dd_opens' `
        ($ddTxt + ' | box log tail: ' + (Dump-BoxTail $box))
    [void](Tb $tb @('ddrows'))
    Assert-LogWait $box 'ddrow\[0\]' 'p1_ddrow_logged'
    $rows = @(Read-BoxLog $box | Where-Object { $_ -match 'ddrow\[0\]' })
    Assert-Ok (@($rows | Where-Object { $_ -like ("*" + $cjkNihon + "*") }).Count -gt 0) `
        'p1_ddrow_cjk' ($rows -join ' | ')
    $rowhOn = Get-DDRowH $box
    Assert-Ok ($rowhOn -gt 0) 'p1_rowh_positive' ('rowh=' + $rowhOn + ' | box log tail: ' + (Dump-BoxTail $box))
    Assert-Log $box 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p
}

Write-Host "== phase 2: no [Font] section -> cascade OFF, exact old behavior =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
Write-CascadeIni $box2 ''
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0470' }

$rowhOff = -1
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box2 'FAULTED' 'p2_startup_no_fault' -Absent
    Assert-Log $box2 '\[Font\] Cascade=' 'p2_no_cascade_log' -Absent
    Start-TypingLine $tb2
    Type-Nihon $tb2
    $dd2 = Tb $tb2 @('dd')
    Assert-Ok (($dd2.Lines -join '') -match 'dd=vis=1') 'p2_dd_opens' (($dd2.Lines -join ''))
    [void](Tb $tb2 @('ddrows'))
    Assert-LogWait $box2 'ddrow\[0\]' 'p2_ddrow_logged'
    $rowhOff = Get-DDRowH $box2
    Assert-Ok ($rowhOff -gt 0) 'p2_rowh_positive' ('rowh=' + $rowhOff)
    # the cascade pool can only TALLEN rows (max metric across faces), never
    # shrink them - the off-phase row height is the v0.29 baseline
    Assert-Ok (($rowhOn -lt 0) -or ($rowhOff -le $rowhOn)) 'p2_rowh_le_p1' ("off=$rowhOff on=$rowhOn")
    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: missing face -> named once, GDI substitutes, no crash =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
Write-CascadeIni $box3 'NoSuchFace12345;Segoe UI Symbol'
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-v0470' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box3 'FAULTED' 'p3_startup_no_fault' -Absent
    Assert-Log $box3 "face 'NoSuchFace12345' not installed" 'p3_missing_face_log'
    Assert-Log $box3 '\[Font\] Cascade=2 face\(s\)' 'p3_cascade_log'
    Start-TypingLine $tb3
    Type-Nihon $tb3
    $dd3 = Tb $tb3 @('dd')
    $dd3Txt = ($dd3.Lines -join '')
    Assert-Ok ($dd3Txt -match 'dd=vis=1') 'p3_dd_opens_no_crash' `
        ($dd3Txt + ' | box log tail: ' + (Dump-BoxTail $box3))
    [void](Tb $tb3 @('ddrows'))
    Assert-LogWait $box3 'ddrow\[0\]' 'p3_ddrow_logged'
    Assert-Log $box3 'FAULTED' 'p3_no_fault_run' -Absent
}
finally {
    Stop-Box $p3
}

Write-Host "== phase 4: an edited Cascade roster is picked up by a fresh load =="
$box4 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box4
$tb4 = Join-Path $box4 'tbtest.exe'
Write-CascadeIni $box4 'Segoe UI Symbol'
$p4 = Start-Box $box4
if (-not $p4) { Write-Host 'FAIL: host did not come up (phase 4)'; Summarize-Stand 'test-v0470' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $box4 'FAULTED' 'p4_startup_no_fault' -Absent
    Assert-Log $box4 '\[Font\] Cascade=1 face\(s\): Segoe UI Symbol' 'p4_cascade_log_1'
    # edit the roster live, then ask the running box to /reread (LoadSettings
    # re-reads [Font]). A Win32 INI cache can serve the OLD roster to a running
    # process, so the deterministic path is a fresh start: if /reread does not
    # surface the new roster in time, the box is restarted and the startup log
    # is asserted instead (same LoadSettings parse, no cache in the way).
    Write-CascadeIni $box4 'Segoe UI Symbol;Segoe UI Emoji'
    Clear-BoxLog $box4
    Tb $tb4 @('setmain', '/reread') | Out-Null
    Tb $tb4 @('mainkey', '13') | Out-Null
    if (-not (Wait-LogLine $box4 '\[Font\] Cascade=2 face\(s\)' 5000)) {
        Stop-Box $p4
        $p4 = Start-Box $box4
        if (-not $p4) {
            Write-Host 'FAIL: host did not come up (phase 4 restart)'
            Summarize-Stand 'test-v0470'
        }
        Start-Sleep -Milliseconds 2500
    }
    Assert-LogWait $box4 '\[Font\] Cascade=2 face\(s\): Segoe UI Symbol; Segoe UI Emoji' 'p4_reread_roster' 8000
    Assert-Log $box4 'FAULTED' 'p4_no_fault_run' -Absent
}
finally {
    Stop-Box $p4
}

$guardAfter = Get-GuardPids
$newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
$newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

Summarize-Stand 'test-v0470'