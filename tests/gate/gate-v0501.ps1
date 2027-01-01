# gate-v0501.ps1 - v0.50.1 "headless law" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0501.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.50.1 started;
#   2. roster law         Plugins\*.dll count -> 26; audit-words exit 0;
#                         clean startup log (no host word/collision/fault);
#   3. carried laws       fresh box no TypeBox.ini; clean boot; dd-title;
#                         /plugdebug prefix (26); /checkconfig prefix;
#                         headless dialog suppression;
#   4. headless probes    one headless box with INI/file fixtures: all ten
#                         new gates (alias/sysalias/websearch/snippet/url/
#                         email/file/path/script/stayawake) + the carried
#                         shell-mode fallback refuse and log the exact
#                         would-run / would-send suppressed line;
#                         started/failed absent;
#   5. guards             zero-launch log grep + zero-new-PID guard;
#   6. no new files       snapshot before/after probes (History/Usage and
#                         fixtures excluded);
#   7. wave suite         tests\suites\test-v0501.ps1 on the downloaded bytes.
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
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0501' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.50\.1 started;' 8000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.50\.1 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 26) 'v2_roster_26' ('got: ' + $dlls.Count)

# audit-words: no word collisions across the roster + host words (26 plugins,
# 52 words; no new command word in this wave).
$aw = Join-Path $repoRoot 'tools\audit-words.ps1'
$awOut = & powershell -ExecutionPolicy Bypass -File $aw -RepoRoot $repoRoot
Assert-Ok ($LASTEXITCODE -eq 0) 'v2_audit_words_ok' (($awOut | Select-Object -First 1))

# clean startup log: no host-word collision, no manifest collision, no fault.
Assert-Log $verBox 'is a host word|collides|FAULTED|plugin load failed' 'v2_clean_boot' -Absent

Write-Host "== gate 3: carried laws =="
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) { Write-Host 'FAIL: another TypeBox instance is running'; exit 2 }
$box = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$guardBefore = Get-GuardPids
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0501' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box 'TypeBox.ini'))) 'L1_fresh_no_ini'

    Assert-Log $box 'FAULTED|plugin load failed|plugin manifest: .* collides|plugin manifest: .* needs TypeBox' 'L11_clean_boot' -Absent

    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|') 'L2_dd_title'

    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box 'plugdebug: 26 \| .+ (ok|idle|FAULT) \d+/\d+ms et \d+/\d+ms' 'L3_plugdebug_prefix'

    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig: ini '
    Assert-Ok ($cc -match 'checkconfig: ini (found|MISSING)') 'L4_checkconfig_prefix'

    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox' 'L5_dialog_law'
}
finally {
    Stop-Box $p
}
Write-Host "== gate 4: headless law probes =="
function Run-MainLine {
    param([string]$TbTestPath, [string]$Line)
    Tb $TbTestPath @('setmain', $Line) | Out-Null
    Tb $TbTestPath @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
}

# fixture names never collide with the 26 plugin words or host commands.
$boxH = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $boxH
$tbH = Join-Path $boxH 'tbtest.exe'

$pathBin = Join-Path $boxH 'qa-path-bin'
$scriptsDir = Join-Path $boxH 'Scripts'
New-Item -ItemType Directory -Path $pathBin | Out-Null
New-Item -ItemType Directory -Path $scriptsDir | Out-Null
$fileFixture = Join-Path $boxH 'qa-file-fixture.txt'
$pathFixture = Join-Path $pathBin 'qa-path-tool.exe'
$scriptFixture = Join-Path $scriptsDir 'qa-script-fixture.bat'
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($fileFixture, 'qa file fixture payload', $utf8)
[System.IO.File]::WriteAllText($pathFixture, 'MZ qa path fixture', $utf8)
[System.IO.File]::WriteAllText($scriptFixture, '@echo off', $utf8)

# INI syntaxes derived from src/main.cpp:
#   [Aliases]   name=action                (LoadAliases / FindAliasLayout)
#   [SysAliases] default ~lock table        (LoadSysAliases / FindSysAlias)
#   [WebSearch] name=https://...%s         (LoadWebSearch)
#   [Snippets]  name=text                  (LoadSnippets / FindSnippet)
#   [Path]      Dir1=<folder>              (LoadEnvironment -> g_pathDirs)
#   Scripts\*.bat                           (LoadScripts -> g_scripts)
$iniH = @"
[Aliases]
qa-alias-x=notepad.exe
[WebSearch]
qa-weblink=https://example.invalid/search?q=%s
[Snippets]
qa-snip-text=hello %1
[Path]
Dir1=$pathBin
"@
[System.IO.File]::WriteAllText((Join-Path $boxH 'TypeBox.ini'), $iniH, $utf8)
$fixtureFiles = @((Join-Path $boxH 'TypeBox.ini'), $fileFixture, $pathFixture, $scriptFixture)

$pH = Start-Box $boxH
if (-not $pH) { Write-Host 'FAIL: host did not come up (headless probe box)'; Summarize-Stand 'gate-v0501' }
try {
    Start-Sleep -Milliseconds 2500
    Assert-LogWait $boxH 'TypeBox 0\.50\.1 started;' 'HL_startup_started' 8000
    Assert-Log $boxH 'FAULTED|plugin load failed' 'HL_startup_no_fault' -Absent

    $filesBefore = @(Get-ChildItem -LiteralPath $boxH -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })

    Run-MainLine $tbH 'qa-alias-x'
    Assert-LogWait $boxH 'headless: would run \(alias suppressed\)' 'HL1_alias' 6000

    Run-MainLine $tbH '~lock'
    Assert-LogWait $boxH 'headless: would run \(sysalias suppressed\)' 'HL2_sysalias' 6000

    Run-MainLine $tbH 'qa-weblink headless query'
    Assert-LogWait $boxH 'headless: would run \(websearch suppressed\)' 'HL3_websearch' 6000

    Run-MainLine $tbH 'qa-snip-text qa-arg'
    Assert-LogWait $boxH 'headless: would send \(snippet suppressed\)' 'HL4_snippet' 6000

    Run-MainLine $tbH 'https://qa.invalid/probe'
    Assert-LogWait $boxH 'headless: would run \(url suppressed\)' 'HL5_url' 6000

    Run-MainLine $tbH 'qa-user@qa.invalid'
    Assert-LogWait $boxH 'headless: would run \(email suppressed\)' 'HL6_email' 6000

    Run-MainLine $tbH 'qa-file-fixture.txt'
    Assert-LogWait $boxH 'headless: would run \(file suppressed\)' 'HL7_file' 6000

    Run-MainLine $tbH 'qa-path-tool'
    Assert-LogWait $boxH 'headless: would run \(path suppressed\)' 'HL8_path' 6000

    Run-MainLine $tbH 'qa-script-fixture'
    Assert-LogWait $boxH 'headless: would run \(script suppressed\)' 'HL9_script' 6000

    Run-MainLine $tbH 'color'
    Assert-LogWait $boxH 'headless: would run \(shell mode suppressed\): color' 'HL10_shell' 6000

    # stayawake: power command (SetThreadExecutionState) - the 10th new gate.
    # EXC_NONE lets the line fall through to the shell-mode refusal (a second
    # suppression line, harmless); the stayawake line is the contract.
    Run-MainLine $tbH 'stayawake off'
    Assert-LogWait $boxH 'headless: would run \(stayawake suppressed\)' 'HL11_stayawake' 6000

    # every started/failed launch line stays absent on the probe box; the
    # websearch signature is the launch form "<name> -> <url>" (the boot line
    # "websearch: 3 keywords" - built-in g/yt/gh rows - is harmless info).
    Assert-Log $boxH 'alias started|alias failed|sysalias failed|url started|url failed|email started|email failed|file started|file failed|path started|path start failed|script started|script start failed|websearch: .* ->' 'HL_no_launch_log' -Absent

    Write-Host "== gate 5: zero-launch + zero-new-PID guards =="
    $launchHits = @()
    foreach ($b in @($box, $boxH)) {
        $launchHits += @((Read-BoxLog $b) | Where-Object {
            $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
    }
    Assert-Ok ($launchHits.Count -eq 0) 'L8_zero_launch_log' ('launch evidence: ' + ($launchHits -join ' || '))

    Start-Sleep -Milliseconds 2500
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    $boxPids = @()
    if ($p)  { $boxPids += [int]$p.Id }
    if ($pH) { $boxPids += [int]$pH.Id }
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

    Write-Host "== gate 6: no new files =="
    $filesAfter = @(Get-ChildItem -LiteralPath $boxH -Recurse -File -ErrorAction SilentlyContinue |
        ForEach-Object { $_.FullName })
    $newFiles = @($filesAfter | Where-Object {
        $filesBefore -notcontains $_ -and $_ -notmatch '\\(History|Usage)\.dat$' -and
        $fixtureFiles -notcontains $_ })
    Assert-Ok ($newFiles.Count -eq 0) 'HL_no_new_files' ('new: ' + ($newFiles -join ','))
}
finally {
    Stop-Box $pH
}

Write-Host "== gate 7: wave suite on the downloaded bytes =="
$suite = Join-Path $repoRoot 'tests\suites\test-v0501.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v5_wave_suite_green' ('suite exit ' + $LASTEXITCODE)

Summarize-Stand 'gate-v0501'
