# Run in every new PowerShell session before using Terraform:
#   . .\scripts\set-env.ps1
# Sets which accounts Terraform talks to. Contains NO secrets:
# the actual credentials stay in `az login` and ~/.aws/credentials.

$env:AWS_PROFILE = "kayip"
$env:ARM_SUBSCRIPTION_ID = (az account show --query id -o tsv)

Write-Host "AWS profile : $env:AWS_PROFILE"
Write-Host "Azure sub   : $env:ARM_SUBSCRIPTION_ID"
