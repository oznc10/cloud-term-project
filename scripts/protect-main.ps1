# Protects the main branch: changes only through pull requests whose checks
# (including terraform plan) passed. Run once:  .\scripts\protect-main.ps1
$ErrorActionPreference = "Stop"
$body = '{"required_status_checks":{"strict":false,"contexts":["terraform fmt","terraform validate (bootstrap)","terraform validate (azure)","terraform validate (aws)","api (install + syntax check)","lambda (build package)","terraform plan"]},"enforce_admins":false,"required_pull_request_reviews":{"required_approving_review_count":0},"restrictions":null}'

# Windows PowerShell 5 can change the text encoding when piping into a native
# program, so GitHub received broken JSON. Writing a file avoids that.
$file = Join-Path $env:TEMP "protect-main.json"
[System.IO.File]::WriteAllText($file, $body)

gh api -X PUT repos/oznc10/cloud-term-project/branches/main/protection --input $file | Out-Null
if ($LASTEXITCODE -ne 0) { throw "GitHub refused the branch protection request." }
Write-Host "main is now protected."
