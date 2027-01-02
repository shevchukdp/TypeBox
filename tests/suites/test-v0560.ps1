# test-v0560.ps1 - v0.56.0 "headless config-write + menu grouping" suite.
#
# Proves the v0.56.0 law: search add/del and snippet add/del NEVER write
# TypeBox.ini under TYPEBOX_HEADLESS=1 (the last config-write gap in the
# headless contract), plus the carried v0.55 jumpto / --add= / quicksearch
# laws. Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 files as ANSI).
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
if (-not $p0) { Write-Host 'FAIL: host did not come up (phase 0)'; Summarize-Stand 'test-v0560' }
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

Write-Host "== phase 1: headless config-write law (v0.56) =="
$box1 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box1
$tb1 = Join-Path $box1 'tbtest.exe'
# seed one [WebSearch] and one [Snippets] row so add=update and del paths run
$ini1 = Join-Path $box1 'TypeBox.ini'
[System.IO.File]::WriteAllText($ini1,
    "[WebSearch]`r`nt=http://example.com/?q=%s`r`n[Snippets]`r`ngreet=hello`r`n",
    (New-Object System.Text.UTF8Encoding($false)))
$iniBefore = [System.IO.File]::ReadAllText($ini1)
$p1 = Start-Box $box1
if (-not $p1) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0560' }
$boxPids += [int]$p1.Id
$boxes += $box1
try {
    Start-Sleep -Milliseconds 2500
    Clear-BoxLog $box1
    $probes = @(
        @('search add q https://example.org/?q=%s', 'headless: would add websearch q'),
        @('search add t https://example.org/?q=%s', 'headless: would update websearch t'),
        @('search del t',                           'headless: would delete websearch t'),
        @('snippet add foo bar',                    'headless: would add snippet foo'),
        @('snippet add greet hi',                   'headless: would update snippet greet'),
        @('snippet del greet',                      'headless: would delete snippet greet')
    )
    for ($i = 0; $i -lt $probes.Count; $i++) {
        $line = $probes[$i][0]
        $want = $probes[$i][1]
        Tb $tb1 @('setmain', $line) | Out-Null
        Tb $tb1 @('mainkey', '13') | Out-Null
        Start-Sleep -Milliseconds 700
        Assert-Log $box1 ([regex]::Escape($want)) ('p1_' + $i + '_' + ($want -replace '[^a-z]',''))
    }
    $iniAfter = [System.IO.File]::ReadAllText($ini1)
    Assert-Ok ($iniAfter -ceq $iniBefore) 'p1_ini_byte_identical' ('before len=' + $iniBefore.Length + ' after len=' + $iniAfter.Length)
    Assert-Log $box1 'FAULTED' 'p1_no_fault_run' -Absent
}
finally {
    Stop-Box $p1
}

Write-Host "== phase 2: carried v0.55 headless laws =="
$box2 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2
$tb2 = Join-Path $box2 'tbtest.exe'
$p2 = Start-Box $box2
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0560' }
$boxPids += [int]$p2.Id
$boxes += $box2
try {
    Start-Sleep -Milliseconds 2500
    Clear-BoxLog $box2
    Tb $tb2 @('setmain', 'jumpto C:\Windows\System32\notepad.exe') | Out-Null
    Tb $tb2 @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $box2 'headless: would fill C:\\Windows\\System32\\notepad\.exe' 'p2_jumpto_would_fill'

    Tb $tb2 @('setmain', '--add=C:\Windows\System32\notepad.exe') | Out-Null
    Tb $tb2 @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $box2 'add: \[headless\] would add alias' 'p2_add_would_add'
    Assert-Ok (-not (Test-Path -LiteralPath (Join-Path $box2 'TypeBox.ini'))) 'p2_add_no_ini_write'

    Tb $tb2 @('setmain', '/quicksearch cal') | Out-Null
    Tb $tb2 @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 900
    Assert-Log $box2 'quicksearch: cal ->' 'p2_quicksearch_read_only'
    Assert-Log $box2 'FAULTED' 'p2_no_fault_run' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: guards =="
$allLaunchHits = @()
foreach ($b in $boxes) {
    $allLaunchHits += @((Read-BoxLog $b) | Where-Object {
        $_ -match 'alias started|alias failed|path started|path start failed|script started|script start failed|websearch: .* ->' })
}
Assert-Ok ($allLaunchHits.Count -eq 0) 'p3_zero_launch_log' ('launch evidence: ' + ($allLaunchHits -join ' || '))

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
Assert-Ok ($violations.Count -eq 0) 'p3_zero_new_pid' `
    ('violations: ' + ($violations -join ', ') + ' | notes: ' + ($notes -join ', '))

$exeDirAfter = @(Get-ChildItem -LiteralPath $ExeDir -Recurse -ErrorAction SilentlyContinue |
    Where-Object { -not $_.PSIsContainer } | ForEach-Object { $_.FullName })
$newExeFiles = @($exeDirAfter | Where-Object { $exeDirBefore -notcontains $_ })
Assert-Ok ($newExeFiles.Count -eq 0) 'p3_no_new_files' `
    ('newFiles: ' + ($newExeFiles -join ','))

Summarize-Stand 'test-v0560'
