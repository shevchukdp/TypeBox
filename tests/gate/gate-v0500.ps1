# gate-v0500.ps1 - v0.50.0 "color" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0500.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.50.0 started;
#   2. roster law         Plugins\*.dll count -> 26 (25 shipped + color);
#                         color.dll + color.tbplugin.json present; audit-words
#                         passes and the word "color" is claimed by no other
#                         plugin or the host;
#   3. carried laws       fresh box writes no TypeBox.ini; dd-title contract;
#                         /plugdebug prefix (26); /checkconfig prefix;
#                         headless dialog suppression; zero-new-PID guard;
#   4. color probes       `tbtest color #ZZZZZZ` answers the usage help;
#                         `tbtest color #FF0000` answers
#                         `color #FF0000: RGB(255,0,0)`; `tbtest color`
#                         answers `color: #RRGGBB (R,G,B) at X,Y`; under
#                         TYPEBOX_HEADLESS=1 it answers nothing (TbNoRun) and
#                         creates no files;
#   5. wave suite         tests\suites\test-v0500.ps1 on the downloaded bytes.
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
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0500' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.50\.0 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.50\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 26) 'v2_roster_26' ('got: ' + $dlls.Count)
Assert-Ok (Test-Path -LiteralPath (Join-Path $plug 'color.dll')) 'v2_color_dll'
Assert-Ok (Test-Path -LiteralPath (Join-Path $plug 'color.tbplugin.json')) 'v2_color_manifest'

# audit-words: no word collisions across the roster + host words
$aw = Join-Path $repoRoot 'tools\audit-words.ps1'
$awOut = & powershell -ExecutionPolicy Bypass -File $aw -RepoRoot $repoRoot
Assert-Ok ($LASTEXITCODE -eq 0) 'v2_audit_words_ok' (($awOut | Select-Object -First 1))

# inline: 'color' must be claimed by no other plugin source or the host.
# CASE-SENSITIVE (-ccontains): the word law is about the exact lowercase word
# 'color'; PowerShell -contains is case-insensitive and false-positived on the
# host's pre-existing L"Color" INI section literal (console colors, not a
# command) - release-gate run 53022866433.
$colorClaimed = @()
Get-ChildItem -LiteralPath (Join-Path $repoRoot 'examples') -Directory -Filter 'plugin_*' | ForEach-Object {
    $src = Get-ChildItem -LiteralPath $_.FullName -Filter '*.c' | Select-Object -First 1
    if (-not $src) { return }
    $text = Get-Content -LiteralPath $src.FullName -Raw
    $lits = @([regex]::Matches($text, '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
    if ($lits -ccontains 'color' -and $_.Name -ne 'plugin_color') { $colorClaimed += $_.Name }
}
$hostSrc = Join-Path $repoRoot 'src\main.cpp'
if (Test-Path -LiteralPath $hostSrc) {
    $text = Get-Content -LiteralPath $hostSrc -Raw
    $lits = @([regex]::Matches($text, '"([^"]*)"') | ForEach-Object { $_.Groups[1].Value })
    if ($lits -ccontains 'color') { $colorClaimed += 'host main.cpp' }
}
Assert-Ok ($colorClaimed.Count -eq 0) 'v2_color_word_unique' ('claimed by: ' + ($colorClaimed -join ', '))

Write-Host "== gate 3: carried laws =="
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }
$box = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0500' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    # the host appends " author=..." INSIDE the parens when the manifest
    # declares an author (color.tbplugin.json does) - no closing-paren anchor
    Assert-LogWait $box 'plugin manifest: color ok \(words=[0-9]+' 'L10_manifest_color' 8000
    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'L11_clean_boot' -Absent

    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|') 'L2_dd_title'

    # The gate asserted the /plugdebug log line WITHOUT ever typing the line
    # (release-gate run 53022866433: false FAIL). Type it first; the host logs
    # "/plugdebug: plugdebug: 26 |  <key> ok <hits>/<avg>ms et <n>/<n>ms c<n> ...".
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box 'plugdebug: 26 \| .+ (ok|idle|FAULT) \d+/\d+ms et \d+/\d+ms' 'L3_plugdebug_prefix'
    Assert-Log $box 'color (ok|idle|FAULT) \d+/\d+ms' 'L3_color_roster_line'

    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig: ini '
    Assert-Ok ($cc -match 'checkconfig: ini (found|MISSING)') 'L4_checkconfig_prefix'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox' 'L5_dialog_law'

    # v0.50 zero-launch law, precise part: the host logs EVERY launch it
    # performs; the carried-law probes must leave none of those lines.
    $launchHits = @((Read-BoxLog $box) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch:' })
    Assert-Ok ($launchHits.Count -eq 0) 'L8_zero_launch_log' ('launch evidence: ' + ($launchHits -join ' || '))

    # v0.50 guard refinement (same as test-v0500): settle 2.5 s, count only
    # SURVIVING new PIDs; FAIL only when the box (TypeBox.exe PID) is the
    # parent or the box path is in the command line. Runner noise with a dead
    # parent and an unrelated command line is a GUARD-NOTE, not a failure.
    Start-Sleep -Milliseconds 2500
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    $boxPids = @()
    if ($p) { $boxPids += [int]$p.Id }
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
    Assert-Ok ($violations.Count -eq 0) 'L9_zero_new_pid' `
        ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))
}
finally {
    Stop-Box $p
}

Write-Host "== gate 4: color probes =="
# 4a. GUI box: the plugin really runs (typed-line path) and reads the pixel.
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
if (-not $pG) { Write-Host 'FAIL: host did not come up (color GUI probe)'; Summarize-Stand 'gate-v0500' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $boxG 'FAULTED' '4a_startup_no_fault' -Absent

    # Typed-line probes: tbtest has NO 'color' command - `tbtest.exe color ...`
    # just hit its unknown-command branch (release-gate run 53022866433: all
    # three 4a probes false-FAILED). The proven pattern is setmain + Enter +
    # read maintext (suite p1, green x2 on these very bytes via gate 5).

    # invalid hex -> usage help
    Tb $tbG @('setmain', 'color #ZZZZZZ') | Out-Null
    Tb $tbG @('mainkey', '13') | Out-Null
    $hTxt = Get-BoxText $tbG 'color:'
    Assert-Ok (($hTxt -match 'color:') -and ($hTxt -match 'usage')) '4a_color_help' $hTxt

    # hex preview mode -> exact RGB answer
    Tb $tbG @('setmain', 'color #FF0000') | Out-Null
    Tb $tbG @('mainkey', '13') | Out-Null
    $sTxt = Get-BoxText $tbG 'RGB\(255,0,0\)'
    Assert-Ok ($sTxt -match 'color #FF0000: RGB\(255,0,0\)') '4a_color_hex' $sTxt

    # bare color -> pixel under the cursor
    Tb $tbG @('setmain', 'color') | Out-Null
    Tb $tbG @('mainkey', '13') | Out-Null
    $cTxt = Get-BoxText $tbG 'at \d+,\d+'
    Assert-Ok ($cTxt -match 'color: #[0-9A-F]{6} \(\d+,\d+,\d+\) at \d+,\d+') '4a_color_cursor' $cTxt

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
if (-not $pH) { Write-Host 'FAIL: host did not come up (color headless probe)'; Summarize-Stand 'gate-v0500' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Log $boxH 'FAULTED' '4b_startup_no_fault' -Absent
    $filesBefore = @(Get-ChildItem -LiteralPath $boxH -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })
    # Typed-line probes (same unknown-tbtest-command bug as 4a): the lines
    # must actually reach the headless host so the plugin's TbNoRun path and
    # the shell-mode suppression are really exercised, not bypassed.
    Tb $tbH @('setmain', 'color') | Out-Null
    Tb $tbH @('mainkey', '13') | Out-Null
    Tb $tbH @('setmain', 'color #FF0000') | Out-Null
    Tb $tbH @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 800
    # headless: the plugin must not create any file (OutputDebugStringA does not
    # reach the console answer, so we assert file absence + clean log instead).
    $filesAfter = @(Get-ChildItem -LiteralPath $boxH -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })
    $newFiles = @($filesAfter | Where-Object {
        $filesBefore -notcontains $_ -and $_ -notmatch '\\(History|Usage)\.dat$' })
    Assert-Ok ($newFiles.Count -eq 0) '4b_color_no_files_created' ('new: ' + ($newFiles -join ','))
    # positive evidence: both typed lines reached the headless host and were
    # suppressed at the shell-mode fallback (headless law, fixed in 5f79aac)
    Assert-Log $boxH 'headless: would run \(shell mode suppressed\): color' '4b_color_headless_suppressed'
    # the manifest line "plugin manifest: httpcode ok" is NOT a network record
    # (same narrowing as test-v0490/test-v0500 no_network checks)
    Assert-Log $boxH '(?i)WinHttp|WinInet|socket\b|connect\b|send\b|recv\b|https?://|ftp://' '4b_color_no_network' -Absent
    Assert-Log $boxH 'FAULTED' '4b_no_fault_run' -Absent
}
finally {
    Stop-Box $pH
}

Write-Host "== gate 5: wave suite on the downloaded bytes =="
$suite = Join-Path $repoRoot 'tests\suites\test-v0500.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v5_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Summarize-Stand 'gate-v0500'
