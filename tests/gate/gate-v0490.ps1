# gate-v0490.ps1 - v0.49.0 "shot" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0490.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.49.0 started;
#   2. roster law         Plugins\*.dll count -> 25 (24 shipped + shot);
#                         shot.dll + shot.tbplugin.json present; audit-words
#                         passes and the word "shot" is claimed by no other
#                         plugin or the host;
#   3. carried laws       fresh box writes no TypeBox.ini; dd-title contract;
#                         /plugdebug prefix (25); /checkconfig prefix;
#                         headless dialog suppression; zero-new-PID guard;
#   4. shot probes        `tbtest shot` answers help; `tbtest shot now`
#                         answers `shot: saved ... (clipboard) ... <path>.png`
#                         and the .png really exists on disk; under
#                         TYPEBOX_HEADLESS=1 it answers `would run` and
#                         creates no file;
#   5. wave suite         tests\suites\test-v0490.ps1 on the downloaded bytes.
# Exit 0 only when everything is green.
param(
    [Parameter(Mandatory = $true)][string]$ReleaseDir,
    [string]$TbTest
)
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent | Split-Path -Parent
. (Join-Path $PSScriptRoot '..\lib\common.ps1')

if (-not $TbTest) {
    $TbTest = Join-Path $repoRoot 'tests\harness\tbtest.exe'
}
$exe = Join-Path $ReleaseDir 'TypeBox.exe'
if (-not (Test-Path -LiteralPath $exe)) { Write-Host "FAIL: no TypeBox.exe in $ReleaseDir"; exit 2 }
if (-not (Test-Path -LiteralPath $TbTest)) { Write-Host "FAIL: no tbtest.exe at $TbTest"; exit 2 }

Write-Host "== gate 1: version pin =="
$verBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $verBox
$vp = Start-Box $verBox
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0490' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.49\.0 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.49\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 25) 'v2_roster_25' ('got: ' + $dlls.Count)
Assert-Ok (Test-Path -LiteralPath (Join-Path $plug 'shot.dll')) 'v2_shot_dll'
Assert-Ok (Test-Path -LiteralPath (Join-Path $plug 'shot.tbplugin.json')) 'v2_shot_manifest'

# audit-words: no word collisions across the roster + host words
$aw = Join-Path $repoRoot 'tools\audit-words.ps1'
$awOut = & powershell -ExecutionPolicy Bypass -File $aw -RepoRoot $repoRoot
Assert-Ok ($LASTEXITCODE -eq 0) 'v2_audit_words_ok' (($awOut | Select-Object -First 1))

# inline: 'shot' must be claimed by no other plugin source or the host.
# v0.56: CASE-SENSITIVE (-ccontains) — PowerShell -contains is case-insensitive
# and produced false positives (word law is about the exact lowercase word).
$shotClaimed = @()
Get-ChildItem -LiteralPath (Join-Path $repoRoot 'examples') -Directory -Filter 'plugin_*' | ForEach-Object {
    $src = Get-ChildItem -LiteralPath $_.FullName -Filter '*.c' | Select-Object -First 1
    if (-not $src) { return }
    $text = Get-Content -LiteralPath $src.FullName -Raw
    $lits = @([regex]::Matches($text, '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
    if ($lits -ccontains 'shot' -and $_.Name -ne 'plugin_shot') { $shotClaimed += $_.Name }
}
$hostSrc = Join-Path $repoRoot 'src\main.cpp'
if (Test-Path -LiteralPath $hostSrc) {
    $text = Get-Content -LiteralPath $hostSrc -Raw
    $lits = @([regex]::Matches($text, '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
    if ($lits -ccontains 'shot') { $shotClaimed += 'host main.cpp' }
}
Assert-Ok ($shotClaimed.Count -eq 0) 'v2_shot_word_unique' ('claimed by: ' + ($shotClaimed -join ', '))

Write-Host "== gate 3: carried laws =="
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }
$box = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0490' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    # tolerate the ` author=...` suffix the host appends inside (words=N)
    Assert-LogWait $box 'plugin manifest: shot ok \(words=[0-9]+' 'L10_manifest_shot' 8000
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'L11_clean_boot' -Absent

    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|') 'L2_dd_title'

    # The gate asserted /plugdebug WITHOUT typing the line (v0.50 class fix):
    # type it first so the log line exists on these very bytes.
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box 'plugdebug: 25 \| .+ (ok|idle|FAULT) \d+/\d+ms et \d+/\d+ms' 'L3_plugdebug_prefix'
    Assert-Log $box 'shot (ok|idle|FAULT) \d+/\d+ms' 'L3_shot_roster_line'

    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig: ini '
    Assert-Ok ($cc -match 'checkconfig: ini (found|MISSING)') 'L4_checkconfig_prefix'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox' 'L5_dialog_law'

    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0 -and $newNotepad.Count -eq 0) 'L9_zero_new_pid'
}
finally {
    Stop-Box $p
}

Write-Host "== gate 4: shot probes =="
# 4a. GUI box: the plugin really runs (typed-line path) and saves a screenshot.
function Start-GUIBox {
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
$boxG = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxG
$tbG = Join-Path $boxG 'tbtest.exe'
$pG = Start-GUIBox $boxG
if (-not $pG) { Write-Host 'FAIL: host did not come up (shot GUI probe)'; Summarize-Stand 'gate-v0490' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $boxG 'FAULTED' '4a_startup_no_fault' -Absent

    # Typed-line probes: tbtest has NO 'shot' command; setmain + Enter +
    # maintext is the proven pattern (v0.50 gate fix class).
    Tb $tbG @('setmain', 'shot') | Out-Null
    Tb $tbG @('mainkey', '13') | Out-Null
    $hTxt = Get-BoxText $tbG 'shot'
    Assert-Ok ($hTxt -match 'shot') '4a_shot_help' $hTxt

    Tb $tbG @('setmain', 'shot now') | Out-Null
    Tb $tbG @('mainkey', '13') | Out-Null
    $sTxt = Get-BoxText $tbG 'shot: saved'
    Assert-Ok ($sTxt -match 'shot: saved') '4a_shot_now_saved' $sTxt
    Assert-Ok ($sTxt -match '\(clipboard\)') '4a_shot_now_clipboard' $sTxt
    $pngM = [regex]::Match($sTxt, '\b([^\s()]+\.png)')
    $pngPath = if ($pngM.Success) { $pngM.Groups[1].Value } else { '' }
    Assert-Ok ($pngPath -ne '') '4a_shot_now_png_path' $sTxt
    if ($pngPath -ne '') {
        Assert-Ok (Test-Path -LiteralPath $pngPath) '4a_shot_png_exists' ('path: ' + $pngPath)
    }
    Assert-Log $boxG 'FAULTED' '4a_no_fault_run' -Absent
}
finally {
    Stop-Box $pG
}

# 4b. headless box: the plugin refuses and creates nothing.
$boxH = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxH
$tbH = Join-Path $boxH 'tbtest.exe'
$pH = Start-Box $boxH
if (-not $pH) { Write-Host 'FAIL: host did not come up (shot headless probe)'; Summarize-Stand 'gate-v0490' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $boxH 'FAULTED' '4b_startup_no_fault' -Absent
    $pngsBefore = @(Get-ChildItem -LiteralPath $boxH -Filter 'shot*.png' -ErrorAction SilentlyContinue)
    Tb $tbH @('setmain', 'shot now') | Out-Null
    Tb $tbH @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    # Plugin returns 0 under headless (OutputDebugStringA does not reach the log),
    # so RunLine's shell-mode refusal is the positive headless evidence.
    Assert-Log $boxH 'headless: would run \(shell mode suppressed\): shot now' '4b_shot_headless_suppressed'
    # headless: plugin must not create a PNG file (OutputDebugStringA does not
    # reach the console answer, so we assert file absence instead).
    $pngsAfter = @(Get-ChildItem -LiteralPath $boxH -Filter 'shot*.png' -ErrorAction SilentlyContinue)
    Assert-Ok ($pngsAfter.Count -eq $pngsBefore.Count) '4b_shot_no_png_created' `
        ('before=' + $pngsBefore.Count + ' after=' + $pngsAfter.Count)
    Assert-Log $boxH 'FAULTED' '4b_no_fault_run' -Absent
}
finally {
    Stop-Box $pH
}

Write-Host "== gate 5: wave suite on the downloaded bytes =="
$suite = Join-Path $repoRoot 'tests\suites\test-v0490.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v5_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Summarize-Stand 'gate-v0490'
