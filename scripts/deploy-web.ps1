# Builds the front end config from Terraform outputs and deploys the site to
# Azure Static Web Apps. Usage (repo root, after `. .\scripts\set-env.ps1`):
#   .\scripts\deploy-web.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent

Push-Location "$root\infra\azure"
$out = terraform output -json | ConvertFrom-Json
Pop-Location

# config.js: public settings only (ids and URLs), generated, git-ignored
$config = @"
window.APP_CONFIG = {
  tenantId: '$($out.tenant_id.value)',
  clientId: '$($out.client_id.value)',
  apiScope: '$($out.api_scope.value)',
  apiBaseUrl: '$($out.api_base_url.value)',
  gaMeasurementId: '$($out.ga_measurement_id.value)',
};
"@
Set-Content -Path "$root\frontend\config.js" -Value $config -Encoding utf8

# The deployment token is fetched at run time and never stored anywhere
$token = az staticwebapp secrets list `
  --name $out.static_web_app_name.value `
  --resource-group $out.resource_group.value `
  --query "properties.apiKey" -o tsv

npx --yes @azure/static-web-apps-cli deploy "$root\frontend" --deployment-token $token --env production
Write-Host "Site: $($out.web_url.value)"
