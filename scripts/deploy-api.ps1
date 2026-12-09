# Packages the API and deploys it to the Function App created by Terraform.
# Usage (from the repo root, after `. .\scripts\set-env.ps1` and the Azure apply):
#   .\scripts\deploy-api.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent

# Names come from Terraform outputs, so nothing is typed by hand
Push-Location "$root\infra\azure"
$rg   = terraform output -raw resource_group
$func = terraform output -raw function_app_name
Pop-Location

# Install production dependencies and zip the app
Push-Location "$root\api"
npm ci --omit=dev
$zip = Join-Path $root "api.zip"
if (Test-Path $zip) { Remove-Item $zip }
# tar (built into Windows 10+) writes zip paths with "/", which Linux expects
tar -a -c -f $zip host.json package.json src node_modules
Pop-Location

Write-Host "Deploying to $func ..."
az functionapp deployment source config-zip --resource-group $rg --name $func --src $zip
Remove-Item $zip
Write-Host "Done. Try: https://$func.azurewebsites.net/api/health"
