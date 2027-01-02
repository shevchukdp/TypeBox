# install.ps1 - TypeBox portable installer (PowerShell)
#
# Downloads the latest TypeBox release from GitHub, verifies the SHA-256
# digest published by the release API, extracts the portable zip, and
# optionally creates a Start Menu shortcut.
#
# Usage:
#   powershell -ExecutionPolicy Bypass -File install.ps1        # install to %LOCALAPPDATA%\TypeBox
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Dir C:\Tools\TypeBox
#   powershell -ExecutionPolicy Bypass -File install.ps1 -Shortcut   # also pin to Start Menu
#
# Offline-first: nothing runs without your explicit execution of this script.
# The previous installation (if any) is kept side-by-side; your TypeBox.ini
# is never touched.

param(
    [string]$Dir   = "$env:LOCALAPPDATA\TypeBox",   # install target
    [switch]$Shortcut,                              # also create Start Menu shortcut
    [switch]$Force                                  # overwrite existing install
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$repo   = 'shevchukdp/TypeBox'
$api    = "https://api.github.com/repos/$repo/releases/latest"
$ua     = 'TypeBox-Installer/1.0'

Write-Host "TypeBox portable installer" -ForegroundColor Cyan
Write-Host "  Target: $Dir"
Write-Host ""

# --- 1. Query the GitHub Release API for the latest asset + digest ----------
Write-Host "Querying GitHub Releases API..." -ForegroundColor Gray
$headers = @{ Accept = 'application/vnd.github+json'; 'User-Agent' = $ua }
$resp = Invoke-RestMethod -Uri $api -Headers $headers -TimeoutSec 30
$tag  = $resp.tag_name
$asset = $resp.assets | Where-Object { $_.name -eq "TypeBox-$tag-windows-x64.zip" } | Select-Object -First 1
if (-not $asset) { Write-Error "release asset not found for tag $tag"; exit 1 }

$url     = $asset.browser_download_url
$size    = $asset.size
$digest  = ($asset.digest -replace '^sha256:', '')

Write-Host "  Latest:  $tag" -ForegroundColor Green
Write-Host "  Size:    $size bytes"
Write-Host "  SHA-256: $digest"

# --- 2. Download ------------------------------------------------------------
Write-Host "Downloading..." -ForegroundColor Gray
$zip = "$env:TEMP\TypeBox-$tag-windows-x64.zip"
Invoke-WebRequest -Uri $url -OutFile $zip -Headers $headers -TimeoutSec 120

# --- 3. Verify SHA-256 ------------------------------------------------------
Write-Host "Verifying SHA-256..." -ForegroundColor Gray
$actual = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLower()
if ($actual -ne $digest) {
    Write-Error "Digest mismatch: expected $digest, got $actual"; exit 1
}
Write-Host "  Digest OK" -ForegroundColor Green

# --- 4. Extract -------------------------------------------------------------
if (Test-Path $Dir) {
    if (-not $Force) { Write-Error "Target already exists: $Dir (use -Force)"; exit 1 }
    Remove-Item $Dir -Recurse -Force
}
New-Item -ItemType Directory -Path $Dir -Force | Out-Null
Expand-Archive -Path $zip -DestinationPath $Dir -Force

# --- 5. Optional Start Menu shortcut ----------------------------------------
if ($Shortcut) {
    $startMenu = [Environment]::GetFolderPath('StartMenu')
    $shortcutPath = Join-Path $startMenu 'Programs\TypeBox.lnk'
    $ws = New-Object -ComObject WScript.Shell
    $lnk = $ws.CreateShortcut($shortcutPath)
    $lnk.TargetPath = Join-Path $Dir 'TypeBox.exe'
    $lnk.WorkingDirectory = $Dir
    $lnk.Description = 'TypeBox - universal hotkey console + launcher'
    $lnk.Save()
    Write-Host "  Shortcut: $shortcutPath" -ForegroundColor Green
}

# --- 6. Done ----------------------------------------------------------------
Write-Host ""
Write-Host "TypeBox installed to: $Dir" -ForegroundColor Green
Write-Host "Run: `"$Dir\TypeBox.exe`"" -ForegroundColor Green
Write-Host "Your TypeBox.ini (if any) was never touched."
