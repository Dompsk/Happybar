# Publishes a portable Happybar for Windows zip and (optionally) uploads
# it to the matching GitHub Release.
#
# Usage (from anywhere in PowerShell):
#   .\windows\publish-release.ps1 -Version 1.3.9
#   .\windows\publish-release.ps1 -Version 1.3.9 -Upload
#
# The asset name must stay Happybar-Windows-{version}.zip — UpdateService
# in the app builds its download URL from exactly that pattern, and it
# must not collide with the macOS asset (Happybar-{version}.zip).
param(
    [Parameter(Mandatory = $true)][string]$Version,
    [switch]$Upload
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$projectDir = Join-Path $PSScriptRoot 'Happybar.Windows'

Push-Location $projectDir
try {
    dotnet publish -c Release -r win-x64 --self-contained true -p:Platform=x64
    if ($LASTEXITCODE -ne 0) { throw "dotnet publish failed ($LASTEXITCODE)" }
}
finally {
    Pop-Location
}

$publishDir = Join-Path $projectDir 'bin\x64\Release\net8.0-windows10.0.19041.0\win-x64\publish'
if (-not (Test-Path $publishDir)) { throw "Publish output not found: $publishDir" }

$zip = Join-Path $env:TEMP "Happybar-Windows-$Version.zip"
Compress-Archive -Path "$publishDir\*" -DestinationPath $zip -Force
Write-Host "Asset ready: $zip"

if ($Upload) {
    gh release upload "v$Version" $zip --clobber
    Write-Host "Uploaded to release v$Version"
}
