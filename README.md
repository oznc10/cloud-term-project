# Kampüs Kayıp Eşya — Multi-Cloud Lost & Found

A small campus lost-and-found web app built on **Azure + AWS** for the Cloud Computing term project.
Students sign in with Microsoft Entra ID, post found items with a photo, and browse or claim items.
Uploading a photo triggers a serverless function that generates a thumbnail.

> Status: work in progress

## Architecture
_Diagram will be added to `docs/`._

| Component | Cloud | Service | Why |
|---|---|---|---|
| Web interface | Azure | Static Web Apps | TBD |
| Backend API | Azure | Azure Functions | TBD |
| Database | Azure | Cosmos DB (free tier) | TBD |
| Authentication | Azure | Microsoft Entra ID | TBD |
| Secrets | Azure | Key Vault | TBD |
| Object storage | AWS | S3 (private bucket) | TBD |
| Event-driven function | AWS | Lambda (S3 upload trigger) | TBD |
| Analytics | Google | Google Analytics 4 | TBD |

Regions: Azure `swedencentral`, AWS `eu-north-1` (Stockholm).

## Repository layout
````
infra/bootstrap/   Terraform remote state backends
infra/azure/       Terraform stack for Azure
infra/aws/         Terraform stack for AWS
api/               Backend API (Azure Functions)
lambda/thumbnail/  S3-triggered thumbnail function (AWS Lambda)
frontend/          Browser front end
docs/              Architecture diagram and screenshots
.github/workflows/ CI/CD pipelines
````

## How to deploy

Prerequisites: Terraform >= 1.10, Azure CLI (`az login`), AWS CLI with a local profile named `kayip`.

```powershell
# 0. In every new PowerShell session (sets AWS_PROFILE and ARM_SUBSCRIPTION_ID, no secrets)
. .\scripts\set-env.ps1

# 1. One-time: create the remote state storage (local state, see below)
cd infra/bootstrap
terraform init
terraform apply          # also writes infra/azure/backend.hcl and infra/aws/backend.hcl

# 2. Azure stack (state in Azure Blob Storage)
cd ../azure
terraform init "-backend-config=backend.hcl"   # quotes needed in PowerShell
terraform apply

# 3. AWS stack (state in S3, native S3 locking). Build the Lambda package first.
cd ../..
.\scripts\build-lambda.ps1
cd infra/aws
terraform init "-backend-config=backend.hcl"
terraform apply

# 4. Azure stack again: copies the AWS secrets into Key Vault
cd ../azure
terraform apply

# 5. Deploy the API code to the Function App
cd ../..
.\scripts\deploy-api.ps1

# 6. Deploy the front end to Static Web Apps (config.js is generated from Terraform outputs)
.\scripts\deploy-web.ps1
```

On a fresh environment the order matters: the AWS stack needs the API URL from the
Azure stack, and the Azure stack needs the AWS secrets (step 4).

## CI/CD (GitHub Actions + OIDC)

| Workflow | When | What |
|---|---|---|
| `.github/workflows/ci.yml` | every pull request (and main) | `terraform fmt`, `terraform validate` (3 stacks), API install + syntax check, Lambda package build, **`terraform plan`** for the AWS and Azure stacks (pull requests only, summary on the run page) |
| `.github/workflows/deploy.yml` | merge to `main` (or manual run) | `terraform apply` AWS then Azure, deploy the API to Azure Functions, generate `config.js` and deploy the front end to Static Web Apps |

**No secrets in GitHub.** Both clouds trust GitHub's OIDC token for this repository only
(`repo:oznc10/cloud-term-project:ref:refs/heads/main` and `...:pull_request`):

- Azure: app registration `kayip-github-actions` with federated credentials (`infra/bootstrap/github-oidc.tf`)
- AWS: IAM OIDC identity provider `token.actions.githubusercontent.com` + role `kayip-github-actions`

The workflows only need four repository **variables** (ids, not passwords):
`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `AWS_ROLE_ARN` (set by `scripts/set-github-vars.ps1`).
`main` is protected (`scripts/protect-main.ps1`): changes only through pull requests whose checks pass.

## Resources created manually

| Resource | Why it is not in a remote-state Terraform stack |
|---|---|
| Budget alerts (USD 5) on Azure and AWS | Required *before* anything is built, so they exist before any Terraform runs. |
| AWS IAM user `omer-admin` + its access key | Local CLI identity used to run Terraform from the developer machine; it cannot create itself. CI/CD does not use it (OIDC instead). |
| `infra/bootstrap` stack (state storage account + state bucket, GitHub OIDC identities for CI/CD) | Created **with Terraform**, but with *local* state: the remote state backend cannot store its own state before it exists (chicken-and-egg). Same for the CI/CD identities: the pipeline cannot create the identity it runs as. Run once by hand; its local state file is git-ignored. |

## Cost
- Budget alerts: USD 5 on both Azure and AWS accounts.
- Estimate: _TBD_
- Actual cost screenshot: _TBD_

## Demo video
_TBD_

## Contribution
Solo project — all work by Ömer Özenç.
