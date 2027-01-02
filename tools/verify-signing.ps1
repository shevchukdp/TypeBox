# verify-signing.ps1 - Authenticode verification of a TypeBox release exe.
#
# Usage (Windows, after signing secrets are configured and a tag is built):
#   powershell -ExecutionPolicy Bypass -File tools\verify-signing.ps1 `
#       -Exe <path-to-extracted-TypeBox.exe>
param([Parameter(Mandatory = $true)][string]$Exe)
$ErrorActionPreference = 'Stop'
if (-not (Test-Path -LiteralPath $Exe)) { Write-Error "missing exe: $Exe"; exit 2 }

& signtool verify /pa /v $Exe
if ($LASTEXITCODE -ne 0) { Write-Error "Authenticode verify FAILED"; exit 1 }

$sig = Get-AuthenticodeSignature -LiteralPath $Exe
if ($sig.Status -ne 'Valid') {
    Write-Error ("signature status: " + $sig.Status); exit 1
}
$sub = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '(none)' }
$sha = (Get-FileHash -LiteralPath $Exe -Algorithm SHA256).Hash.ToLower()
Write-Host ("signer: " + $sub)
Write-Host ("sha256: " + $sha)
Write-Host "verify-signing: OK"
exit 0
