# ci-wave.ps1 - CI wave gate invoked from the MSVC build graph.
#
# Builds tbtest.exe, stages the shipped roster + sidecar manifests, runs the
# current wave suite TWICE, runs the carried-contract regression, and captures
# the wave composite screenshot. On GitHub main pushes it commits the PNG so
# the docs link has real bytes; tag pushes do not push anything.
#
# Pure ASCII on purpose (PS 5.1 reads non-BOM .ps1 as ANSI).
param(
    [Parameter(Mandatory = $true)][string]$RepoRoot,
    [Parameter(Mandatory = $true)][string]$BuildDir,
    [Parameter(Mandatory = $true)][int]$ExpectedPlugins
)
$ErrorActionPreference = 'Stop'

function Get-WaveConfig {
    param([string]$Wave)
    switch ($Wave) {
        'v0400' { return @{ Word = 'cron'; Cmd = 'cron 0 3 * * 1'; Headline = 'cron wave - Mondays 03:00 plus next 5 runs'; Out = 'docs/screenshots/cron.png' } }
        'v0410' { return @{ Word = 'httpcode'; Cmd = 'httpcode 404'; Headline = 'httpcode wave - 404 Not Found explained offline'; Out = 'docs/screenshots/httpcode.png' } }
        'v0420' { return @{ Word = 'cleantemp'; Cmd = 'cleantemp list'; Headline = 'cleantemp wave - temp inventory sizes plus guarded wipe'; Out = 'docs/screenshots/cleantemp.png' } }
        'v0430' { return @{ Word = 'du'; Cmd = 'du Plugins 1'; Headline = 'du wave - directory sizes top-N entries, offline read-only scan'; Out = 'docs/screenshots/du.png' } }
        'v0440' { return @{ Word = 'port'; Cmd = 'port'; Headline = 'port wave - TCP/UDP owning PID lookup plus guarded kill'; Out = 'docs/screenshots/port.png' } }
        'v0450' { return @{ Word = 'aliases-browse'; Cmd = ''; Headline = 'aliases browse wave - Settings > Aliases Browse button picks the action path'; Out = 'docs/screenshots/aliases-browse.png'; Shot = 'aliases-browse' } }
        'v0460' { return @{ Word = 'lang-console'; Cmd = ''; Headline = 'lang-console wave - [Language] Console=ru runs the console page in RU while Settings stay EN'; Out = 'docs/screenshots/lang-console.png'; Shot = 'lang-console' } }
        'v0470' { return @{ Word = 'font-cascade'; Cmd = ''; Headline = 'font-cascade wave - [Font] Cascade= renders CJK drop-down rows across fallback faces'; Out = 'docs/screenshots/font-cascade.png'; Shot = 'font-cascade' } }
        'v0480' { return @{ Word = 'uia-provider'; Cmd = ''; Headline = 'uia-provider wave - UIA provider lets screen readers read drop-down rows (prototype)'; Out = 'docs/screenshots/uia-provider.png'; Shot = 'uia-provider' } }
        'v0490' { return @{ Word = 'shot'; Cmd = 'shot now'; Headline = 'shot wave - full-screen screenshot to [Shot] Folder= + clipboard (PNG via gdiplus.dll)'; Out = 'docs/screenshots/shot-v0490.png'; Shot = 'shot' } }
        'v0500' { return @{ Word = 'color'; Cmd = 'color #FF0000'; Headline = 'color wave - screen color picker: pixel under cursor as #RRGGBB + RGB preview'; Out = 'docs/screenshots/shot-color.png'; Shot = 'color' } }
        'v0501' { return @{ Word = 'headless'; Cmd = ''; Headline = 'headless law wave - every launch fallback refuses under TYPEBOX_HEADLESS=1 with a would-run log'; Out = 'docs/screenshots/shot-headless.png'; Shot = 'headless' } }
        'v0510' { return @{ Word = 'perf'; Cmd = '/perf'; Headline = 'perf wave - /perf report card: startup timings, working set, ET p50/p95, dropdown paint; 6 hard gates + --perf CI self-test'; Out = 'docs/screenshots/shot-perf.png'; Shot = 'perf' } }
        'v0520' { return @{ Word = 'hotkeys'; Cmd = 'hotkeys'; Headline = 'hotkeys wave - the printable cheat sheet: every keyboard contract in one line (summon hotkey + mode, Alt+1..9, chords, favorites, search)'; Out = 'docs/screenshots/shot-hotkeys.png'; Shot = 'hotkeys' } }
        'v0530' { return @{ Word = 'keepopen'; Cmd = 'Ctrl+Enter'; Headline = 'keep-open wave - Ctrl+Enter runs the line, the console stays open (the launch path skips HideBox; auto-hide timer untouched)'; Out = 'docs/screenshots/shot-keepopen.png'; Shot = 'keepopen' } }
        'v0540' { return @{ Word = 'uxbatch'; Cmd = ''; Headline = 'UX batch wave - context-menu alias-from-line + Tab navigation + settings-dialog clamp + frequent-path alias suggestion (headless no-op) + distribution hygiene (no shipped INI)'; Out = 'docs/screenshots/shot-uxbatch.png'; Shot = 'uxbatch' } }
        'v0550' { return @{ Word = 'jumpto'; Cmd = ''; Headline = 'jumpto wave - file-dialog quick-jump + QuickSearch tray/toggle + --add= CLI + dead-alias audit header (all headless-safe)'; Out = 'docs/screenshots/shot-jumpto.png'; Shot = 'uxbatch' } }
        'v0560' { return @{ Word = 'headless-laws'; Cmd = ''; Headline = 'headless config-write laws (search/snippet add/del) + TypeAndRun-inspired menu grouping + localized path suggestion + gate-v0490 fix + Authenticode signing wiring'; Out = 'docs/screenshots/shot-headless-laws.png'; Shot = 'uxbatch' } }
        'v0570' { return @{ Word = 'fixpack'; Cmd = ''; Headline = 'fixpack wave - console right-click menu (Edit WM_CONTEXTMENU), Settings buttons hit-test/clickable, registry-backed autostart checkbox (headless dry-run)'; Out = 'docs/screenshots/shot-fixpack.png'; Shot = 'fixpack' } }
        default { throw ('no wave config for ' + $Wave) }
    }
}

$ver = (Get-Content (Join-Path $RepoRoot 'VERSION') -Raw).Trim()
$wave = 'v' + ($ver -replace '\.', '')
$cfg = Get-WaveConfig $wave

$suite = Join-Path $RepoRoot ('tests\suites\test-' + $wave + '.ps1')
$gate = Join-Path $RepoRoot ('tests\gate\gate-' + $wave + '.ps1')
if (-not (Test-Path -LiteralPath $suite)) { throw ('wave suite missing: ' + $suite) }
if (-not (Test-Path -LiteralPath $gate)) { throw ('wave gate missing: ' + $gate) }
Write-Host ('ci-wave: ' + $wave + ' word=' + $cfg.Word + ' expected roster=' + $ExpectedPlugins)
Write-Host ('VERSION=' + $ver)

# Single source of truth: build the host/plugins' sibling harness.
$tb = Join-Path $RepoRoot 'tests\harness\tbtest.exe'
$obj = Join-Path $BuildDir 'tbtest.obj'
$tbSrc = Join-Path $RepoRoot 'tests\harness\tbtest.c'
& cl /O2 /nologo ("/Fo:$obj") ("/Fe:$tb") $tbSrc user32.lib ole32.lib oleaut32.lib
if ($LASTEXITCODE -ne 0) { throw ('tbtest build failed: ' + $LASTEXITCODE) }

# Stage the shipped DLL roster and every matching sidecar manifest.
$plugDir = Join-Path $BuildDir 'Plugins'
New-Item -ItemType Directory -Path $plugDir -Force | Out-Null
Get-ChildItem -LiteralPath $plugDir -File -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
$built = @(Get-ChildItem -LiteralPath $BuildDir -Filter *.dll -File)
foreach ($dll in $built) {
    Copy-Item -LiteralPath $dll.FullName -Destination (Join-Path $plugDir $dll.Name) -Force
    $base = $dll.BaseName
    $man = Join-Path $RepoRoot ('examples\plugin_' + $base + '\' + $base + '.tbplugin.json')
    if (Test-Path -LiteralPath $man) {
        Copy-Item -LiteralPath $man -Destination (Join-Path $plugDir ($base + '.tbplugin.json')) -Force
        Write-Host ('manifest staged: ' + $base + '.tbplugin.json')
    }
}
$staged = @(Get-ChildItem -LiteralPath $plugDir -Filter *.dll -File).Count
Write-Host ('roster staged: ' + $staged + ' dll (expected ' + $ExpectedPlugins + ')')
if ($staged -ne $ExpectedPlugins) { throw ('roster law: expected ' + $ExpectedPlugins + ', got ' + $staged) }

$failed = $false

Write-Host '== wave suite run 1 =='
& powershell -ExecutionPolicy Bypass -File $suite -ExeDir $BuildDir -TbTest $tb
if ($LASTEXITCODE -ne 0) { Write-Host ('suite run 1 FAILED exit=' + $LASTEXITCODE); $failed = $true }

Write-Host '== wave suite run 2 =='
& powershell -ExecutionPolicy Bypass -File $suite -ExeDir $BuildDir -TbTest $tb
if ($LASTEXITCODE -ne 0) { Write-Host ('suite run 2 FAILED exit=' + $LASTEXITCODE); $failed = $true }

Write-Host '== aliases browse suite runs 1-2 =='
$aliasSuite = Join-Path $RepoRoot 'tests\suites\test-aliases-browse.ps1'
if ((Test-Path -LiteralPath $aliasSuite) -and ($wave -ne 'v0450')) {
    # v0450's wave suite IS this suite (test-v0450.ps1 delegates to it), so the
    # generic runs below would duplicate it - keep one source, run twice there.
    & powershell -ExecutionPolicy Bypass -File $aliasSuite -ExeDir $BuildDir -TbTest $tb
    if ($LASTEXITCODE -ne 0) { Write-Host ('aliases run 1 FAILED exit=' + $LASTEXITCODE); $failed = $true }
    & powershell -ExecutionPolicy Bypass -File $aliasSuite -ExeDir $BuildDir -TbTest $tb
    if ($LASTEXITCODE -ne 0) { Write-Host ('aliases run 2 FAILED exit=' + $LASTEXITCODE); $failed = $true }
} elseif ($cfg.Shot -eq 'shot') {
    # v0.49: shot plugin - full-screen screenshot to [Shot] Folder= +
    # clipboard. Composite is the real console capture showing the plugin
    # answer + the saved PNG path + log evidence.
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-v0490.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} else {
    Write-Host 'aliases Browse suite missing, skip'
}

Write-Host '== carried-contract regression =='
& powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\regress\regress.ps1') -ExeDir $BuildDir -TbTest $tb -ExpectedPlugins $ExpectedPlugins
if ($LASTEXITCODE -ne 0) { Write-Host ('regression FAILED exit=' + $LASTEXITCODE); $failed = $true }

Write-Host '== composite wave screenshot =='
$outPath = Join-Path $RepoRoot $cfg.Out
$capDir = Join-Path $RepoRoot ('evidence\raw-' + $wave)
if ($cfg.Shot -eq 'aliases-browse') {
    # v0.45 adds no command word: the composite is a Settings > Aliases
    # capture (TYPEBOX_BROWSE_PATH probe pick) instead of the plugin shot.
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-aliases-browse.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'lang-console') {
    # v0.46 adds no command word either: the composite is a headless console
    # capture (RU /help answer under [Language] Console=ru) + log evidence.
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-lang-console.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'font-cascade') {
    # v0.47 adds no command word either: the composite is a headless
    # drop-down capture (the CJK alias row across [Font] Cascade= faces)
    # + log evidence.
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-font-cascade.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'uia-provider') {
    # v0.48 adds no command word either: the composite is a real drop-down
    # capture + the REAL UIA client read-back (tbtest uia dumps) + log
    # evidence. The read-back needs a GUI box (the provider exists only
    # outside TYPEBOX_HEADLESS) - the shot script owns that box.
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-uia-provider.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'color') {
    # v0.50 adds the color word: the composite is the console capture with
    # the plugin answer (color #FF0000: RGB(255,0,0)) in the main edit +
    # log evidence (manifest line + /plugdebug segment).
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-color.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'headless') {
    # v0.50.1 adds no command word: the composite is the console capture with
    # the /plugdebug roster + headless-law log evidence (a would-run
    # suppression line produced by a headless probe box).
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-headless.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'perf') {
    # v0.51 adds the internal /perf command (no bare word - the word law is
    # untouched): the composite is the console capture with the flattened
    # report card + log evidence (boot line + /perf verdict line).
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-perf.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'hotkeys') {
    # v0.52 adds the bare host word `hotkeys` (audit-words roster: 9 host
    # words): the composite is the console capture with the cheat-sheet line
    # + log evidence (boot + hotkey registration + cheat-sheet verdict).
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-hotkeys.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'keepopen') {
    # v0.53 adds Ctrl+Enter keep-open mode (no new word - a chord, word law
    # untouched): the composite is the console capture STILL OPEN after a
    # Ctrl+Enter run (plain Enter would hide it) + log evidence (boot +
    # would-run + keep-open verdict).
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-keepopen.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'uxbatch') {
    # v0.54 UX batch (no new word - context-menu alias-from-line + Tab nav +
    # settings clamp + frequent-path suggestion + distribution hygiene): the
    # composite is the console capture (/plugdebug roster) + headless no-op
    # evidence (the frequent-path alias suggestion never fires under
    # TYPEBOX_HEADLESS=1) + log evidence.
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-uxbatch.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} elseif ($cfg.Shot -eq 'fixpack') {
    # v0.57 fixpack (no new word - Edit WM_CONTEXTMENU menu handler + Settings
    # button hit-test/clickable row + registry-backed autostart checkbox):
    # the composite is the Settings dialog capture + btninfo hit-test readback
    # + headless ctxmenu/autostart dry-run log evidence.
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-fixpack.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
} else {
    & powershell -ExecutionPolicy Bypass -File (Join-Path $RepoRoot 'tests\shot-v0490.ps1') -ExeDir $BuildDir -TbTest $tb -Out $outPath -CaptureDir $capDir
}
if ($LASTEXITCODE -ne 0) { Write-Host ('shot FAILED exit=' + $LASTEXITCODE); $failed = $true }

if ($failed) { exit 1 }

# Commit the generated PNG on main pushes only (tag build keeps the tag tree).
if ($env:GITHUB_ACTIONS -eq 'true' -and $env:GITHUB_REF -notmatch '^refs/tags/') {
    if (-not (Test-Path -LiteralPath $outPath)) { throw ('screenshot missing: ' + $outPath) }
    $tracked = @(& git -C $RepoRoot ls-files -- $cfg.Out)
    if ($LASTEXITCODE -eq 0 -and $tracked.Count -gt 0) {
        Write-Host ('screenshot already tracked, skip commit: ' + $cfg.Out)
    } else {
        & git -C $RepoRoot add -- $cfg.Out
        & git -C $RepoRoot diff --cached --quiet
        if ($LASTEXITCODE -ne 0) {
            & git -C $RepoRoot -c user.name='TypeBox CI' -c user.email='typebox-ci@users.noreply.github.com' commit -m ('ci: wave shot ' + $wave + ' (' + $cfg.Word + '.png)')
            if ($LASTEXITCODE -ne 0) { throw ('screenshot commit failed') }
            & git -C $RepoRoot push origin HEAD:main
            if ($LASTEXITCODE -ne 0) { throw ('screenshot push failed') }
            Write-Host ('screenshot committed+pushed: ' + $cfg.Out)
        } else {
            Write-Host ('screenshot unchanged: ' + $cfg.Out)
        }
    }
}

Write-Host ('ci-wave: ' + $wave + ' GREEN')
exit 0
