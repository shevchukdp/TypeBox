# gate-v0570.ps1 - v0.57.0 "console menu + Settings buttons + autostart UI" download gate on RELEASE bytes.
#
# Run after the GitHub Release exists, against the DOWNLOADED zip bytes:
#   powershell -ExecutionPolicy Bypass -File tests\gate\gate-v0560.ps1 `
#       -ReleaseDir <extracted release dir with TypeBox.exe + Plugins>
#
# The gate:
#   1. version pin        headless startup log -> TypeBox 0.55.0 started;
#   2. roster law         Plugins\*.dll count -> 26; audit-words exit 0;
#                         clean startup log (no host word/collision/fault);
#   3. carried laws       fresh box no TypeBox.ini; clean boot; dd-title;
#                         /plugdebug prefix (26); /checkconfig prefix;
#                         headless dialog suppression;
#   4. distribution       the zip must not ship TypeBox.ini; docs\ holds only
#                         the 6 user docs (allowlist); dev docs absent;
#                         README.md / LICENSE / CHANGELOG.md present;
#   5. guards             zero-launch log grep + zero-new-PID guard;
#   6. no new files       snapshot before/after probes (History/Usage and
#                         TypeBox.log excluded; release dir covered);
#   7. wave suite         tests\suites\test-v0570.ps1 on the downloaded bytes.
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
if (-not $vp) { Write-Host 'FAIL: host did not come up for version pin'; Summarize-Stand 'gate-v0570' }
$verLine = ''
try {
    if (Wait-LogLine $verBox 'TypeBox 0\.57\.0 started;' 20000) {
        $verLine = @(Read-BoxLog $verBox | Where-Object { $_ -match 'TypeBox .* started;' } |
                     Select-Object -First 1)
    }
}
finally {
    Stop-Box $vp
}
Assert-Ok ((($verLine) -join '') -match 'TypeBox 0\.57\.0 started;') 'v1_version_pin' ("got: " + (($verLine) -join ''))

Write-Host "== gate 2: roster law =="
$plug = Join-Path $ReleaseDir 'Plugins'
$dlls = @(Get-ChildItem -LiteralPath $plug -Filter *.dll -ErrorAction SilentlyContinue)
Assert-Ok ($dlls.Count -eq 26) 'v2_roster_26' ('got: ' + $dlls.Count)

# audit-words: no word collisions across the roster + host words (26 plugins,
# 52 words; the v0.52 hotkeys word stays in the audit hostWords roster).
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
# snapshot BEFORE the probes (gate 6 no-new-files); the box is a scratch copy,
# so the release dir gets no new artifacts.
$boxFilesBefore = @(Get-ChildItem -LiteralPath $box -Recurse -File -ErrorAction SilentlyContinue |
    ForEach-Object { $_.FullName })
$relFilesBefore = @(Get-ChildItem -LiteralPath $ReleaseDir -Recurse -File -ErrorAction SilentlyContinue |
    ForEach-Object { $_.FullName })
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up'; Summarize-Stand 'gate-v0570' }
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

Write-Host "== gate 4: distribution hygiene =="
# the release zip must NOT ship TypeBox.ini: the app writes a starter INI on
# first run; an upgrade must never overwrite the user's existing config.
Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $ReleaseDir 'TypeBox.ini'))) 'D1_no_shipped_ini'
$docsDir = Join-Path $ReleaseDir 'docs'
$docFiles = @(Get-ChildItem -LiteralPath $docsDir -Filter *.md -ErrorAction SilentlyContinue |
    ForEach-Object { $_.Name })
$allow = @('CONFIG.md','FEATURES.md','ACCESSIBILITY.md','LANGUAGE.md','PLUGIN_API.md','PLUGIN_GALLERY.md')
$outside = @($docFiles | Where-Object { $allow -notcontains $_ })
Assert-Ok ($outside.Count -eq 0) 'D2_docs_user_only' ('dev docs leaked into zip: ' + ($outside -join ','))
# dev docs must be absent from the zip docs\ folder.
foreach ($bad in @('RESEARCH_PLAN.md','TASKS.md','PROJECT_RULES.md','RELEASE.md','DEV-RELEASE-GUIDE.md','PLAYBOOK-AI-DEV.md','UX-REVIEW.md','HANDOFF-2026-12-21.md','ROADMAP-50.md','PLAN.md')) {
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $docsDir $bad))) ('D2_no_' + ($bad -replace '\.md$','' -replace '-','_'))
}
foreach ($f in @('README.md','LICENSE','CHANGELOG.md')) {
    Assert-Ok (Test-Path -LiteralPath (Join-Path $ReleaseDir $f)) ('D3_root_' + ($f -replace '\.md$',''))
}

Write-Host "== gate 5: zero-launch + zero-new-PID guards =="
$launchHits = @()
foreach ($b in @($box)) {
    $launchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
}
Assert-Ok ($launchHits.Count -eq 0) 'L8_zero_launch_log' ('launch evidence: ' + ($launchHits -join ' || '))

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

Write-Host "== gate 6: no new files =="
$boxFilesAfter = @(Get-ChildItem -LiteralPath $box -Recurse -File -ErrorAction SilentlyContinue |
    ForEach-Object { $_.FullName })
$newFiles = @($boxFilesAfter | Where-Object {
    $boxFilesBefore -notcontains $_ -and $_ -notmatch '\\(History|Usage)\.dat$' -and
    $_ -notmatch '\\TypeBox\.log$' })
$relFilesAfter = @(Get-ChildItem -LiteralPath $ReleaseDir -Recurse -File -ErrorAction SilentlyContinue |
    ForEach-Object { $_.FullName })
$relNewFiles = @($relFilesAfter | Where-Object {
    $relFilesBefore -notcontains $_ -and $_ -notmatch '\\(History|Usage)\.dat$' -and
    $_ -notmatch '\\TypeBox\.log$' })
Assert-Ok (($newFiles.Count -eq 0) -and ($relNewFiles.Count -eq 0)) 'HL_no_new_files' `
    ('new: ' + ($newFiles -join ',') + ' rel: ' + ($relNewFiles -join ','))

Write-Host "== gate 7: wave suite on the downloaded bytes =="
$suite = Join-Path $repoRoot 'tests\suites\test-v0570.ps1'
$suiteOut = & powershell -ExecutionPolicy Bypass -File $suite -ExeDir $ReleaseDir -TbTest $TbTest
$suiteOut | ForEach-Object { Write-Host $_ }
Assert-Ok ($LASTEXITCODE -eq 0) 'v5_wave_suite_green' ('suite exit ' + $LASTEXITCODE)


Write-Host "== gate 8: v0.55 wave laws =="
$wBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $wBox
$wtb = Join-Path $wBox 'tbtest.exe'
$wp = Start-Box $wBox
if (-not $wp) { Write-Host 'FAIL: host did not come up (wave laws)'; Summarize-Stand 'gate-v0570' }
try {
    Start-Sleep -Milliseconds 2500
    Clear-BoxLog $wBox
    Tb $wtb @('setmain', 'jumpto C:\Windows\System32\notepad.exe') | Out-Null
    Tb $wtb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $wBox 'headless: would fill C:\\Windows\\System32\\notepad\.exe' 'W1_jumpto_would_fill'
    Assert-Log $wBox 'jumpto: filled' 'W1_jumpto_no_cross_process' -Absent

    Tb $wtb @('setmain', '--add=C:\Windows\System32\notepad.exe') | Out-Null
    Tb $wtb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $wBox 'add: \[headless\] would add alias' 'W2_add_would_add'
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $wBox 'TypeBox.ini'))) 'W2_add_no_ini_write'

    Tb $wtb @('setmain', '/quicksearch cal') | Out-Null
    Tb $wtb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $wBox 'quicksearch: cal ->' 'W3_quicksearch_read_only'
    Assert-Log $wBox 'FAULTED' 'W4_clean_wave_run' -Absent
}
finally {
    Stop-Box $wp
}


Write-Host "== gate 9: v0.56 headless config-write law =="
$cBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $cBox
$ctb = Join-Path $cBox 'tbtest.exe'
$cIni = Join-Path $cBox 'TypeBox.ini'
[System.IO.File]::WriteAllText($cIni,
    "[WebSearch]`r`nt=http://example.com/?q=%s`r`n[Snippets]`r`ngreet=hello`r`n",
    (New-Object System.Text.UTF8Encoding($false)))
$cBefore = [System.IO.File]::ReadAllText($cIni)
$cp = Start-Box $cBox
if (-not $cp) { Write-Host 'FAIL: host did not come up (config-write law)'; Summarize-Stand 'gate-v0570' }
try {
    Start-Sleep -Milliseconds 2500
    Clear-BoxLog $cBox
    $probes = @(
        @('search add q https://example.org/?q=%s', 'headless: would add websearch q'),
        @('search add t https://example.org/?q=%s', 'headless: would update websearch t'),
        @('search del t',                           'headless: would delete websearch t'),
        @('snippet add foo bar',                    'headless: would add snippet foo'),
        @('snippet add greet hi',                   'headless: would update snippet greet'),
        @('snippet del greet',                      'headless: would delete snippet greet')
    )
    for ($i = 0; $i -lt $probes.Count; $i++) {
        Tb $ctb @('setmain', $probes[$i][0]) | Out-Null
        Tb $ctb @('mainkey', '13') | Out-Null
        Start-Sleep -Milliseconds 700
        Assert-Log $cBox ([regex]::Escape($probes[$i][1])) ('W5_' + $i)
    }
    Assert-Ok ([System.IO.File]::ReadAllText($cIni) -ceq $cBefore) 'W5_ini_byte_identical'
    Assert-Log $cBox 'FAULTED' 'W5_clean_run' -Absent
}
finally {
    Stop-Box $cp
}

Write-Host "== gate 10: v0.57 edit context menu + Settings buttons hit-test + autostart UI =="
$fBox = New-ScratchBox $ReleaseDir
Copy-Item -LiteralPath $TbTest -Destination $fBox
$ftb = Join-Path $fBox 'tbtest.exe'
$fp = Start-Box $fBox
if (-not $fp) { Write-Host 'FAIL: host did not come up (v0.57 wave laws)'; Summarize-Stand 'gate-v0570' }
try {
    Start-Sleep -Milliseconds 2500
    $fv = (Tb $ftb @('visible')).Lines -join ''
    if ($fv -match 'visible=0') {
        Tb $ftb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 700
    }
    Clear-BoxLog $fBox
    $ec = Tb $ftb @('editctx')
    Assert-Ok ((($ec.Lines -join ' ')) -match 'editctx ok=1 r=0') 'W6_editctx_intercepted' (($ec.Lines -join ' '))
    Assert-LogWait $fBox 'ctxmenu: edit right-click handled' 'W6_editctx_handler' 3000
    Assert-LogWait $fBox 'ctxmenu: headless popup suppressed' 'W6_ctxmenu_built' 3000

    Tb $ftb @('setmain', '/config') | Out-Null
    Tb $ftb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1000
    foreach ($id in @(101, 102, 103)) {
        $bi = (Tb $ftb @('btninfo', "$id")).Lines -join ' '
        Assert-Ok ($bi -match ('btninfo id=' + $id + ' .* hitid=' + $id + ' hitcls=[Bb]utton vis=1 tab=1')) ('W7_btn_' + $id + '_hit') $bi
    }

    Tb $ftb @('setmain', 'C:\Windows\System32\notepad.exe') | Out-Null
    $cm = Tb $ftb @('ctxid', '9117')
    Assert-Ok ((($cm.Lines -join ' ')) -match 'ctxid id=9117 ok=1') 'W8_alias_from_line_dispatch' (($cm.Lines -join ' '))
    $cl = Tb $ftb @('clickid', '101')
    Assert-Ok ((($cl.Lines -join ' ')) -match 'clicked=101') 'W8_alias_ok_clicked' (($cl.Lines -join ' '))
    Start-Sleep -Milliseconds 600
    $fIni = Join-Path $fBox 'TypeBox.ini'
    $fRaw = if (Test-Path -LiteralPath $fIni) { Get-Content -LiteralPath $fIni -Raw } else { '' }
    Assert-Ok ($fRaw -match 'notepad=C:\\Windows\\System32\\notepad\.exe') 'W8_alias_saved_to_ini'

    Tb $ftb @('setmain', '/config') | Out-Null
    Tb $ftb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1000
    $rp = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -ErrorAction SilentlyContinue
    $regPresent = $false
    if ($rp -and ($rp.PSObject.Properties.Name -contains 'TypeBox')) { $regPresent = $true }
    $want = if ($regPresent) { 0 } else { 1 }
    $sc = Tb $ftb @('setcheck', '130', "$want")
    Assert-Ok ((($sc.Lines -join ' ')) -match ('setcheck id=130 state=' + $want)) 'W9_checkbox_set' (($sc.Lines -join ' '))
    Clear-BoxLog $fBox
    $apf = Tb $ftb @('clickid', '102')
    Assert-Ok ((($apf.Lines -join ' ')) -match 'clicked=102') 'W9_apply_clicked' (($apf.Lines -join ' '))
    $kind = if ($want -eq 1) { 'write' } else { 'delete' }
    Assert-LogWait $fBox ('autostart: \[headless\] would ' + $kind + ' HKCU Run') 'W9_autostart_headless_dryrun' 4000
    Assert-Log $fBox 'FAULTED' 'W9_clean_run' -Absent
}
finally {
    Stop-Box $fp
}

Summarize-Stand 'gate-v0570'
