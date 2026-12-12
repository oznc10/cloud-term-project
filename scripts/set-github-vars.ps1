# Stores the CI/CD identity ids as GitHub repository VARIABLES (not secrets:
# they are ids, not passwords; OIDC needs no password at all).
# Run once after `terraform apply` in infra/bootstrap:
#   .\scripts\set-github-vars.ps1
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
Push-Location "$root\infra\bootstrap"
$o = terraform output -json | ConvertFrom-Json
Pop-Location

gh variable set AZURE_CLIENT_ID       --body $o.github_azure_client_id.value
gh variable set AZURE_TENANT_ID       --body $o.github_azure_tenant_id.value
gh variable set AZURE_SUBSCRIPTION_ID --body $o.github_azure_subscription_id.value
gh variable set AWS_ROLE_ARN          --body $o.github_aws_role_arn.value
gh variable list
