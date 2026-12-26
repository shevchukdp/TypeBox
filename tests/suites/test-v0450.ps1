# test-v0450.ps1 - v0.45.0 "aliases browse" wave suite (alias editor aid wave).
#
# Run on a Windows box with the built host + full 24-plugin roster:
#   powershell -ExecutionPolicy Bypass -File tests\suites\test-v0450.ps1 `
#       [-ExeDir <dir with TypeBox.exe + Plugins>] [-TbTest <tbtest.exe>]
#
# Expect: all asserts green, run TWICE per release law. Headless only
# (TYPEBOX_HEADLESS=1, TB_QUIET=1), scratch boxes, no modal file dialog and
# no real program launched. The v0.45 wave adds no command word, so this
# suite delegates to the feature suite test-aliases-browse.ps1 (RU/EN labels,
# TYPEBOX_BROWSE_PATH probe, INI writeback, invalid-path rejection, suppressed
# dialog without env) - one source of truth for the Browse contracts.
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

& powershell -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'test-aliases-browse.ps1') -ExeDir $ExeDir -TbTest $TbTest
exit $LASTEXITCODE
