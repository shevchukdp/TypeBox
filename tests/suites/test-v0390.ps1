# test-v0390.ps1 - v0.39.0 "trust" wave suite - 35 asserts (HANDOFF S2.5).
#
# Run on a Windows box with the built host:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0390.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: 35/35, run TWICE per release law. Everything here is headless
# (TYPEBOX_HEADLESS=1, TB_QUIET=1) in a scratch box; the suite never launches
# a real program (zero-new-PID guard on cmd/notepad) and never presses Enter
# on a TRUSTED executable (ShellExecute law) - the gate-off path is proven via
# a timer `would run` instead. Logs are read with -Encoding UTF8 and cleared
# before no-chatter asserts (first-run lessons, HANDOFF S2.5).
#
# Assert map (35):
#   1-4   hygiene verdicts via COPYDATA-39 probe: none / none / doubleext / bidi
#   5-8   blocked Enter on a lying name: blocked log + suppressed dialog log
#         + zero-new-PID guard for cmd and notepad
#   9-12  Settings Trusted round-trip: trustedit log, okclick, INI writeback,
#         `security: trusted list saved (1 roots)`
#   13-15 trusted boundary math: inside=yes, sibling look-alike=no,
#         `..\..\` escape=no
#   16-17 anchor lamps: trusted file -> green (anchor=trusted);
#         untrusted file -> anchor=other
#   18-20 /checkconfig tail segment in the console report (ini found,
#         `trusted 1 (`, `hygiene on`)
#   21    /help carries the Trust (v0.39) line
#   22    /plugdebug roster prefix `plugdebug: N |` (N = Plugins\ dll count)
#   23    dd-title contract `TypeBoxDropDown|...` (re-summons the console
#         first: b1's Enter hid it, and DdUpdate only syncs the title while
#         the console is visible - first-CI-run lesson)
#   24    /welcome suppressed-dialog log (em-dash matched with `.`)
#   25    off-law: `autostart on` answers `[headless] ... HKCU Run`
#         (locale-neutral fragment: the en and ru strings of STR_AUTO_WWRITE
#         both contain `[headless]` and `HKCU Run`, nothing else)
#   26-27 second round-trip: two roots -> saved (2 roots) + INI `;` list
#   28-29 /reread refreshes the live roots (trust: roots=2) and the trusted
#         verdict flips back to yes for the in-root file
#   30-31 timer skip: `skipped #N: <path> (hidden file type - run it yourself)`
#         (regex allows the path between #N and `(hidden`) and NO would-run
#   32-33 Hygiene=0 gate-off: timer answers `[headless] would run` and the
#         skip line is absent
#   34    dangercheck probe: `danger: v39 bcd=1 nsh=1 rgim=1 msix=1 evt=1 ben=0`
#   35    trustlamp on a fresh box: `trust: roots=0 anchor=off`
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
$expectPlugins = @(Get-ChildItem -LiteralPath $plugDir -Filter *.dll).Count

# one GUI run at a time: refuse to start if any TypeBoxMain exists
$r = Tb $TbTest @('visible')
if ($r.Code -ne 2) {
    Write-Host "FAIL: another TypeBox instance is running - one GUI run at a time"; exit 2
}

Write-Host "== phase 1: probes, trust round-trip, lamps, gates =="
$box = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box
$tb = Join-Path $box 'tbtest.exe'
$lying = Join-Path $box 'report.pdf.exe'
Copy-Item -LiteralPath (Join-Path $env:windir 'System32\cmd.exe') -Destination $lying
$p = Start-Box $box
if (-not $p) { Write-Host 'FAIL: host did not come up (phase 1)'; Summarize-Stand 'test-v0390' }

try {
    # --- 1-4: hygiene verdicts (probe rides WM_COPYDATA dwData=39) ---
    Clear-BoxLog $box
    Tb $tb @('hygiene', (Join-Path $env:windir 'System32\calc.exe')) | Out-Null
    Assert-Log $box 'hygiene: risk=none trusted=no' 'h1_none_calc'
    Clear-BoxLog $box
    Tb $tb @('hygiene', (Join-Path $env:windir 'win.ini')) | Out-Null
    Assert-Log $box 'hygiene: risk=none trusted=no' 'h2_none_winini'
    Clear-BoxLog $box
    Tb $tb @('hygiene', $lying) | Out-Null
    Assert-Log $box 'hygiene: risk=doubleext trusted=no' 'h3_doubleext'
    Clear-BoxLog $box
    Tb $tb @('hygienerlo', 'C:\Users\public\downloads\invoice') | Out-Null
    Assert-Log $box 'hygiene: risk=bidi' 'h4_bidi_rlo'

    # --- 5-8: blocked Enter + zero-new-PID guard (file NOT trusted yet) ---
    $guardBefore = Get-GuardPids
    Clear-BoxLog $box
    Tb $tb @('setmain', $lying) | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1500
    Assert-Log $box ('security: blocked hygiene doubleext: ' + [regex]::Escape($lying)) 'b1_blocked_hygiene'
    # em-dash in the title is matched with `.` (first-run lesson)
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox\] TypeBox . hidden file type' 'b2_dialog_suppressed'
    $guardAfter = Get-GuardPids
    $newCmd = @($guardAfter.Cmd | Where-Object { $guardBefore.Cmd -notcontains $_ })
    $newNotepad = @($guardAfter.Notepad | Where-Object { $guardBefore.Notepad -notcontains $_ })
    Assert-Ok ($newCmd.Count -eq 0) 'b3_zero_new_cmd' ('new: ' + ($newCmd -join ','))
    Assert-Ok ($newNotepad.Count -eq 0) 'b4_zero_new_notepad' ('new: ' + ($newNotepad -join ','))

    # --- 9-12: Settings Trusted round-trip (COPYDATA 41 + OK button) ---
    Clear-BoxLog $box
    Tb $tb @('trustedit', $box) | Out-Null
    Assert-Log $box 'trustedit: set \d+ chars' 't1_trustedit_log'
    $r = Tb $tb @('okclick')
    Assert-Ok (($r.Lines -join '') -match 'okclicked=1') 't2_okclick' (($r.Lines -join ''))
    $ini = Join-Path $box 'TypeBox.ini'
    Assert-Ok ((Test-Path -LiteralPath $ini) -and ((Get-Content -LiteralPath $ini -Raw) -match 'Trusted=')) 't3_ini_writeback'
    Assert-Log $box 'security: trusted list saved \(1 roots\)' 't4_saved_1_roots'

    # --- 13-15: trusted boundary math ---
    Clear-BoxLog $box
    Tb $tb @('hygiene', $lying) | Out-Null
    Assert-Log $box 'hygiene: risk=doubleext trusted=yes' 'u1_inside_yes'
    $sib = $box + 'x'
    New-Item -ItemType Directory -Path $sib | Out-Null
    Copy-Item -LiteralPath $lying -Destination (Join-Path $sib 'report.pdf.exe')
    Clear-BoxLog $box
    Tb $tb @('hygiene', (Join-Path $sib 'report.pdf.exe')) | Out-Null
    Assert-Log $box 'hygiene: risk=doubleext trusted=no' 'u2_sibling_no'
    Clear-BoxLog $box
    Tb $tb @('hygiene', ($box + '\..\..\Windows\win.ini')) | Out-Null
    Assert-Log $box 'hygiene: risk=none trusted=no' 'u3_escape_no'

    # --- 16-17: anchor lamps (setmain + one typed char => EN_CHANGE) ---
    Tb $tb @('setmain', ($lying -replace 'e$', '')) | Out-Null   # drop final 'e'
    Tb $tb @('mainkey', '69') | Out-Null                          # type 'e' back
    Start-Sleep -Milliseconds 800
    Clear-BoxLog $box
    Tb $tb @('trustlamp') | Out-Null
    Assert-LogWait $box 'trust: roots=1 anchor=trusted' 'g1_lamp_trusted'
    Tb $tb @('setmain', (Join-Path $env:windir 'win.in')) | Out-Null
    Tb $tb @('mainkey', '73') | Out-Null                          # type 'i'
    Start-Sleep -Milliseconds 800
    Clear-BoxLog $box
    Tb $tb @('trustlamp') | Out-Null
    Assert-LogWait $box 'trust: roots=1 anchor=other' 'g2_lamp_other'

    # --- 18-20: /checkconfig tail segment (report lands in the console) ---
    Tb $tb @('setmain', '/checkconfig') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $cc = Get-BoxText $tb 'checkconfig:'
    Assert-Ok ($cc -match 'checkconfig: ini found') 'c1_cc_ini_found'
    Assert-Ok ($cc -match 'trusted 1 \(') 'c2_cc_trusted_seg'
    Assert-Ok ($cc -match 'hygiene on') 'c3_cc_hygiene_on'

    # --- 21: /help Trust line ---
    Tb $tb @('setmain', '/help') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $hp = Get-BoxText $tb 'Trust \(v0\.39\)'
    Assert-Ok ($hp -match 'Trust \(v0\.39\)') 'f1_help_trust_line'

    # --- 22: /plugdebug roster prefix ---
    Clear-BoxLog $box
    Tb $tb @('setmain', '/plugdebug') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box ('plugdebug: ' + $expectPlugins + ' \|') 'p1_plugdebug_roster'

    # --- 23: dd-title contract ---
    # PRECONDITION (found by the first CI run, 2026-12-22): b1's Enter went
    # through Submit -> HideBox, so the console is hidden and DdUpdate
    # early-returns (!g_visible -> DdClose) - the dd title only syncs while
    # the console is visible. Re-summon with the hotkey probe (idempotent:
    # only when IsWindowVisible says 0), then type. A real user presses the
    # hotkey again too.
    $v = Tb $tb @('visible')
    if (($v.Lines -join '') -match 'visible=0') {
        Tb $tb @('hotkey') | Out-Null
        Start-Sleep -Milliseconds 600
    }
    Tb $tb @('setmain', 'cal') | Out-Null
    Tb $tb @('mainkey', '67') | Out-Null                          # type 'c' => calc
    Start-Sleep -Milliseconds 1200
    $r = Tb $tb @('dd')
    Assert-Ok (($r.Lines -join '') -match 'dd=vis=\d+\|TypeBoxDropDown\|') 'd1_dd_title'

    # --- 24: /welcome suppressed dialog ---
    Clear-BoxLog $box
    Tb $tb @('setmain', '/welcome') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Assert-Log $box '\[headless\] dialog suppressed: \[TypeBox . welcome\]' 'w1_welcome_suppressed'

    # --- 25: off-law (registry write never happens headless) ---
    Tb $tb @('setmain', 'autostart on') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    $ao = Get-BoxText $tb '\[headless\].*HKCU Run'
    Assert-Ok ($ao -match '\[headless\].*HKCU Run') 'o1_offlaw_autostart'

    # --- 26-27: second round-trip, two roots ---
    Clear-BoxLog $box
    Tb $tb @('trustedit', ($box + ';' + $sib)) | Out-Null
    Tb $tb @('okclick') | Out-Null
    Assert-Log $box 'security: trusted list saved \(2 roots\)' 't5_saved_2_roots'
    $iniRaw = Get-Content -LiteralPath $ini -Raw
    Assert-Ok ($iniRaw -match 'Trusted=[^\r\n]*;') 't6_ini_semicolon_list'

    # --- 28-29: /reread refreshes the live roots ---
    Tb $tb @('setmain', '/reread') | Out-Null
    Tb $tb @('mainkey', '13') | Out-Null
    Start-Sleep -Milliseconds 1200
    Clear-BoxLog $box
    Tb $tb @('trustlamp') | Out-Null
    Assert-LogWait $box 'trust: roots=2' 'r1_reread_roots2'
    Clear-BoxLog $box
    Tb $tb @('hygiene', $lying) | Out-Null
    Assert-Log $box 'hygiene: risk=doubleext trusted=yes' 'r2_trusted_after_reread'
}
finally {
    Stop-Box $p
}

Write-Host "== phase 2: timer skip (hygiene ON, fresh box) =="
$box2p = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box2p
$tb2 = Join-Path $box2p 'tbtest.exe'
$due = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 4
$now = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
$timerCmd = Join-Path $box2p 'invoice.pdf.exe'
$timerLine = "1`t0`t$due`t$now`t$timerCmd`n"
[System.IO.File]::WriteAllText((Join-Path $box2p 'Timers.dat'), $timerLine,
                               (New-Object System.Text.UTF8Encoding($false)))
$p2 = Start-Box $box2p
if (-not $p2) { Write-Host 'FAIL: host did not come up (phase 2)'; Summarize-Stand 'test-v0390' }
try {
    Start-Sleep -Milliseconds 6000
    # the regex allows the path between #N and "(hidden" (first-run lesson)
    Assert-LogWait $box2p 'scheduled: skipped #\d+: .+\(hidden file type - run it yourself\)' 's1_timer_skip'
    Assert-Log $box2p 'would run #1' 's2_skip_no_wouldrun' -Absent
}
finally {
    Stop-Box $p2
}

Write-Host "== phase 3: Hygiene=0 gate-off + danger/trust lamps =="
$box3 = New-ScratchBox $ExeDir
Copy-Item -LiteralPath $TbTest -Destination $box3
$tb3 = Join-Path $box3 'tbtest.exe'
# pre-written INI: a fresh box writes none (law), the suite may seed one
[System.IO.File]::WriteAllText((Join-Path $box3 'TypeBox.ini'),
                               "[Security]`r`nHygiene=0`r`n",
                               (New-Object System.Text.UTF8Encoding($false)))
$due3 = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 4
$timerCmd3 = Join-Path $box3 'invoice.pdf.exe'
$timerLine3 = "1`t0`t$due3`t$now`t$timerCmd3`n"
[System.IO.File]::WriteAllText((Join-Path $box3 'Timers.dat'), $timerLine3,
                               (New-Object System.Text.UTF8Encoding($false)))
$p3 = Start-Box $box3
if (-not $p3) { Write-Host 'FAIL: host did not come up (phase 3)'; Summarize-Stand 'test-v0390' }
try {
    Start-Sleep -Milliseconds 6000
    # gate-off proven via the timer dry-run, NEVER via execution (S2.5 law)
    Assert-LogWait $box3 'scheduled: \[headless\] would run #1: .+invoice\.pdf\.exe' 's3_gateoff_wouldrun'
    Assert-Log $box3 '\(hidden file type' 's4_gateoff_no_skip' -Absent
    Clear-BoxLog $box3
    Tb $tb3 @('dangercheck') | Out-Null
    Assert-LogWait $box3 'danger: v39 bcd=1 nsh=1 rgim=1 msix=1 evt=1 ben=0' 'k1_danger_v39'
    Clear-BoxLog $box3
    Tb $tb3 @('trustlamp') | Out-Null
    Assert-LogWait $box3 'trust: roots=0 anchor=off' 'k2_trust_roots0_off'
}
finally {
    Stop-Box $p3
}

Summarize-Stand 'test-v0390'
