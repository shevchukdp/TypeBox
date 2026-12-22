# common.ps1 - shared helpers for the TypeBox QA stand (tests/).
#
# Dot-source from a suite / gate / regress script:
#   . "$PSScriptRoot\..\lib\common.ps1"
#
# Windows PowerShell 5.1 compatible. Pure ASCII on purpose: PS 5.1 reads
# non-BOM .ps1 files as ANSI, so any Cyrillic here would need a BOM. Localized
# strings are matched by locale-neutral fragments instead (see test-v0390.ps1).
#
# Laws encoded here (docs/HANDOFF-2026-12-21.md S3, docs/RELEASE.md S1):
#   - every host run is TYPEBOX_HEADLESS=1 + TB_QUIET=1, in a scratch box;
#   - one GUI run at a time (tbtest finds windows by class, system-wide);
#   - test probes never launch real programs; the zero-new-PID guard watches
#     cmd/notepad and the suite only ever stops ITS OWN instance;
#   - logs are read with -Encoding UTF8 and cleared before no-chatter asserts.

$script:Pass = 0
$script:Fail = 0
$script:Fails = @()

function Assert-Ok {
    param([bool]$Cond, [string]$Name, [string]$Detail = '')
    if ($Cond) {
        $script:Pass++
        Write-Host ("  ok   " + $Name)
    } else {
        $script:Fail++
        $script:Fails += $Name
        if ($Detail) { Write-Host ("  FAIL " + $Name + "  [" + $Detail + "]") }
        else         { Write-Host ("  FAIL " + $Name) }
    }
}

function Read-BoxLog {
    param([string]$BoxDir)
    $p = Join-Path $BoxDir 'TypeBox.log'
    if (-not (Test-Path -LiteralPath $p)) { return @() }
    return @(Get-Content -LiteralPath $p -Encoding UTF8)
}

function Clear-BoxLog {
    param([string]$BoxDir)
    $p = Join-Path $BoxDir 'TypeBox.log'
    if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Force }
}

function Assert-Log {
    # regex against the box log lines; -Absent flips the expectation
    param([string]$BoxDir, [string]$Regex, [string]$Name, [switch]$Absent)
    $lines = Read-BoxLog $BoxDir
    $hit = @($lines | Where-Object { $_ -match $Regex })
    if ($Absent) {
        $d = if ($hit.Count) { 'unexpected: ' + ($hit[0]) } else { '' }
        Assert-Ok ($hit.Count -eq 0) $Name $d
    } else {
        $d = if ($hit.Count) { '' } else { 'no line matches ' + $Regex }
        Assert-Ok ($hit.Count -gt 0) $Name $d
    }
}

function New-ScratchBox {
    param([string]$ExeDir)
    $d = Join-Path $env:TEMP ('tb-qa-' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + (Get-Random -Maximum 9999))
    New-Item -ItemType Directory -Path $d | Out-Null
    Copy-Item -LiteralPath (Join-Path $ExeDir 'TypeBox.exe') -Destination $d
    $plug = Join-Path $ExeDir 'Plugins'
    if (Test-Path -LiteralPath $plug) {
        Copy-Item -LiteralPath $plug -Destination (Join-Path $d 'Plugins') -Recurse
    }
    return $d
}

function Stop-Box {
    # stops ONLY the instance this script started (never a user process)
    param($Proc)
    if ($Proc -and -not $Proc.HasExited) {
        Stop-Process -Id $Proc.Id -Force -ErrorAction SilentlyContinue
        try { $Proc.WaitForExit() } catch { }
    }
}

function Start-Box {
    # headless+quiet host in the scratch box; waits up to TimeoutSec for the
    # TypeBoxMain class to appear (tbtest visible exits 2 while it does not)
    param([string]$BoxDir, [int]$TimeoutSec = 25)
    $env:TYPEBOX_HEADLESS = '1'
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

function Tb {
    # run tbtest.exe (path given) with args; returns output lines + exit code
    param([string]$TbTest, [string[]]$TbArgs)
    $out = & $TbTest @TbArgs 2>&1
    return @{ Lines = @($out | ForEach-Object { [string]$_ }); Code = $LASTEXITCODE }
}

function Get-BoxText {
    # current main-edit text via tbtest maintext; retries until $Regex matches
    param([string]$TbTest, [string]$Regex, [int]$Tries = 6, [int]$SleepMs = 600)
    for ($i = 0; $i -lt $Tries; $i++) {
        $r = Tb $TbTest @('maintext')
        $t = ($r.Lines -join "`n")
        if ($t -match $Regex) { return $t }
        Start-Sleep -Milliseconds $SleepMs
    }
    return ($r.Lines -join "`n")
}

function Get-GuardPids {
    # PIDs of the processes the zero-new-PID guard watches, split by name
    $cmd = @(Get-Process -Name cmd -ErrorAction SilentlyContinue |
             ForEach-Object { [int]$_.Id })
    $notepad = @(Get-Process -Name notepad -ErrorAction SilentlyContinue |
                 ForEach-Object { [int]$_.Id })
    return @{ Cmd = $cmd; Notepad = $notepad }
}

function Wait-LogLine {
    # posted probes (WM_APP+) are async: poll the log until the line shows up
    param([string]$BoxDir, [string]$Regex, [int]$TimeoutMs = 5000)
    $deadline = (Get-Date).AddMilliseconds($TimeoutMs)
    while ((Get-Date) -lt $deadline) {
        $lines = Read-BoxLog $BoxDir
        if (@($lines | Where-Object { $_ -match $Regex }).Count -gt 0) { return $true }
        Start-Sleep -Milliseconds 200
    }
    return $false
}

function Assert-LogWait {
    # presence variant with polling (for PostMessage-driven probes)
    param([string]$BoxDir, [string]$Regex, [string]$Name, [int]$TimeoutMs = 5000)
    Assert-Ok (Wait-LogLine $BoxDir $Regex $TimeoutMs) $Name ('no line matches ' + $Regex)
}

function Summarize-Stand {
    param([string]$Name)
    Write-Host ''
    $total = $script:Pass + $script:Fail
    Write-Host ($Name + ' : ' + $script:Pass + '/' + $total + ' asserts passed')
    if ($script:Fail -gt 0) {
        Write-Host ('failed: ' + ($script:Fails -join ', '))
        exit 1
    }
    exit 0
}
