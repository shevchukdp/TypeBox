# test-v0430.ps1 - v0.43.0 "du" wave suite (plugin ladder wave 4).
#
# Run on a Windows box with the built host + full 23-plugin roster:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0430.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: all asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch box, no real program launched.
# du is read-only: the suite builds a private tree in the scratch box and
# asserts totals, top-N entries, quoted paths, validation errors and that the
# files stay untouched.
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
$expectPlugins = 23
$actualPlugins = @(Get-ChildItem -LiteralPath $plugDir -Filter *.dll).Count
Assert-Ok ($actualPlugins -eq $expectPlugins) 'roster_23_dlls' ('got: ' + $actualPlugins)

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
function Run-MainHex {
    param([string]$TbTestPath, [string]$Line)
    $bytes = [System.Text.Encoding]::Unicode.GetBytes($Line)
    $hex = -join ($bytes | ForEach-Object { $_.ToString('x2') })
    Tb $TbTestPath @('setmainhex', $hex) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
}
function Write-BytesFile {
    param([string]$Path, [string]$Text)
    [System.IO.File]::WriteAllText($Path, $Text, (New-Object System.Text.UTF8Encoding($false)))
}

Write-Host "== phase 1: manifest, roster, ET rows, du totals, top-N and validation =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'

$treeDir = Join-Path $box 'du-tree'
$subDir = Join-Path $treeDir 'sub'
$deepDir = Join-Path $subDir 'deep'
New-Item -ItemType Directory -Path $deepDir -Force | Out-Null
Write-BytesFile (Join-Path $treeDir 'a.txt') '1234567'
Write-BytesFile (Join-Path $subDir 'b.txt') '12345'
Write-BytesFile (Join-Path $subDir 'c.txt') '123'
Write-BytesFile (Join-Path $deepDir 'd.txt') '1'

$spaceDir = Join-Path $box 'du space'
New-Item -ItemType Directory -Path $spaceDir -Force | Out-Null
Write-BytesFile (Join-Path $spaceDir 'x.txt') '1234'

$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'test-v0430' }

try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'fresh_no_ini'
    Assert-LogWait $box 'plugin manifest: du ok \(words=1[ )]' 'manifest_du_ok' 8000
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'no_fault_manifest' -Absent

    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Clear-BoxLog $box
    Tb $tb @('setmain', 'd') | Out-Null
    Tb $tb @('mainkey', '85') | Out-Null      # type 'u' => prefix 'du'
    Start-Sleep -Milliseconds 1200
    Tb $tb @('ddrows') | Out-Null
    Assert-LogWait $box 'ddrow\[\d+\].*: du \.$' 'et_row_du_dot' 4000
    Assert-Log $box 'ddrow\[\d+\].*: du \. 1$' 'et_row_du_dot_1'
    Assert-Log $box 'ddrow\[\d+\].*: du Plugins 1$' 'et_row_du_plugins_1'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box ('plugdebug: ' + $expectPlugins + ' \|') 'plugdebug_roster_23'
    Assert-Log $box 'du ok \d+/\d+ms et [1-9]\d*/\d+ms c\d+' 'plugdebug_du_et_calls'

    Run-MainLine $tb ('du "' + $treeDir + '" 1')
    $a1 = Get-MainAnswer $tb 'du: 4 file\(s\)'
    Assert-Ok ($a1 -eq 'du: 4 file(s), 16 byte(s) | top 2: sub 9, a.txt 7') 'du_depth1_top_entries' $a1

    Run-MainLine $tb ('du "' + $treeDir + '" 2')
    $a2 = Get-MainAnswer $tb 'du: 4 file\(s\)'
    Assert-Ok ($a2 -eq 'du: 4 file(s), 16 byte(s) | top 5: sub 9, a.txt 7, sub/b.txt 5, sub/c.txt 3, sub/deep 1') 'du_depth2_nested_entries' $a2

    Run-MainHex $tb ('du "' + $spaceDir + '" 1')
    $a3 = Get-MainAnswer $tb 'du: 1 file\(s\)'
    Assert-Ok ($a3 -eq 'du: 1 file(s), 4 byte(s) | top 1: x.txt 4') 'du_quoted_path_with_space' $a3

    $missing = Join-Path $box 'du-missing'
    Run-MainLine $tb ('du "' + $missing + '" 1')
    $e1 = Get-MainAnswer $tb 'du: path not found'
    Assert-Ok ($e1 -eq ('du: path not found: ' + $missing)) 'du_path_not_found' $e1

    $afile = Join-Path $treeDir 'a.txt'
    Run-MainLine $tb ('du "' + $afile + '" 1')
    $e2 = Get-MainAnswer $tb 'du: not a directory'
    Assert-Ok ($e2 -eq ('du: not a directory: ' + $afile)) 'du_not_directory' $e2

    Run-MainLine $tb ('du "' + $treeDir + '" 0')
    $e3 = Get-MainAnswer $tb 'du: depth must be'
    Assert-Ok ($e3 -eq 'du: depth must be 1-6') 'du_bad_depth_zero' $e3

    Run-MainLine $tb ('du "' + $treeDir + '" 7')
    $e4 = Get-MainAnswer $tb 'du: depth must be'
    Assert-Ok ($e4 -eq 'du: depth must be 1-6') 'du_bad_depth_seven' $e4

    Run-MainLine $tb ('du "' + $treeDir + '" abc')
    $e5 = Get-MainAnswer $tb 'du: depth must be'
    Assert-Ok ($e5 -eq 'du: depth must be 1-6') 'du_bad_depth_text' $e5

    Run-MainLine $tb 'du'
    $e6 = Get-MainAnswer $tb 'du: usage:'
    Assert-Ok ($e6 -eq 'du: usage: du <dir> [depth]') 'du_usage' $e6

    $keepA = Test-Path -LiteralPath (Join-Path $treeDir 'a.txt')
    $keepB = Test-Path -LiteralPath (Join-Path $subDir 'b.txt')
    $keepC = Test-Path -LiteralPath (Join-Path $subDir 'c.txt')
    $keepD = Test-Path -LiteralPath (Join-Path $deepDir 'd.txt')
    $keepBytes = 0
    if ($keepA) { $keepBytes += (Get-Item -LiteralPath (Join-Path $treeDir 'a.txt')).Length }
    if ($keepB) { $keepBytes += (Get-Item -LiteralPath (Join-Path $subDir 'b.txt')).Length }
    if ($keepC) { $keepBytes += (Get-Item -LiteralPath (Join-Path $subDir 'c.txt')).Length }
    if ($keepD) { $keepBytes += (Get-Item -LiteralPath (Join-Path $deepDir 'd.txt')).Length }
    Assert-Ok ($keepA -and $keepB -and $keepC -and $keepD -and ($keepBytes -eq 16)) 'du_files_untouched' ('bytes: ' + $keepBytes)

    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'zero_new_pid' ('cmd: ' + ($newCmd -join ',') + ' notepad: ' + ($newNotepad -join ','))

    Assert-Log $box 'FAULTED' 'no_faulted_run' -Absent
}
finally {
    Stop-Box $p
}

Summarize-Stand 'test-v0430'
