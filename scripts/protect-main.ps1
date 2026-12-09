# Protects the main branch: changes only through pull requests whose checks
# (including terraform plan) passed. Run once:  .\scripts\protect-main.ps1
$ErrorActionPreference = "Stop"
$body = @'
{
  "required_status_checks": {
    "strict": false,
    "contexts": [
      "terraform fmt",
      "terraform validate (bootstrap)",
      "terraform validate (azure)",
      "terraform validate (aws)",
      "api (install + syntax check)",
      "lambda (build package)",
      "terraform plan"
    ]
  },
  "enforce_admins": false,
  "required_pull_request_reviews": { "required_approving_review_count": 0 },
  "restrictions": null,
  "allow_force_pushes": false,
  "allow_deletions": false
}
'@
$body | gh api -X PUT repos/oznc10/cloud-term-project/branches/main/protection --input -
Write-Host "main is now protected."
