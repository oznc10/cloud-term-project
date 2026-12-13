# Kampüs Kayıp Eşya — Multi-Cloud Lost & Found

A small campus lost-and-found web app built on **Azure + AWS** for the Cloud Computing term project.
Students sign in with Microsoft Entra ID, report found items with a photo, browse the list and claim
what is theirs. Uploading a photo triggers a serverless function on AWS that creates a thumbnail and
reports back to the API on Azure.

**Demo video:** _link will be added here_

**Live site (during the demo):** https://calm-desert-0d4878b0f.4.azurestaticapps.net · **API health:** https://func-kayip-9902de.azurewebsites.net/api/health
_The environment is removed with `terraform destroy` after the recording (as the assignment asks), so these links stop working afterwards; the video shows them running. Redeploy with the steps in "How to deploy"._

## Architecture

```mermaid
flowchart LR
  user([Student's browser])

  subgraph AZ[Microsoft Azure · swedencentral]
    swa[Static Web Apps<br/>front end]
    entra[Entra ID<br/>sign-in, tokens]
    func[Azure Functions<br/>Flex Consumption · API]
    cosmos[(Cosmos DB<br/>free tier)]
    kv[[Key Vault]]
    appi[Application Insights]
  end

  subgraph AWS[Amazon Web Services · eu-north-1]
    s3[(S3 private bucket<br/>uploads/ · thumbnails/)]
    lambda[Lambda<br/>thumbnail · Python]
    sm[[Secrets Manager]]
  end

  ga[Google Analytics 4]
  gh[GitHub Actions<br/>OIDC, no secrets]

  user -- "1. loads site" --> swa
  user -- "2. signs in" --> entra
  user -- "3. API calls + Bearer token" --> func
  func -- "managed identity" --> cosmos
  func -- "Key Vault references" --> kv
  func -. "logs" .-> appi
  user -- "4. PUT photo (pre-signed URL)" --> s3
  s3 -- "5. ObjectCreated event" --> lambda
  lambda -- "reads callback secret" --> sm
  lambda -- "6. writes thumbnail" --> s3
  lambda -- "7. HTTPS callback (shared secret)" --> func
  user -. "custom events" .-> ga
  gh -. "terraform plan / apply, deploy" .-> AZ
  gh -. "terraform plan / apply" .-> AWS
```

_Static image of the same diagram: [`docs/architecture.png`](docs/architecture.png)_

**Request flow when a student reports an item with a photo**

1. The browser loads the static site from Azure Static Web Apps.
2. The student signs in with Microsoft Entra ID (MSAL.js, authorization code + PKCE, no client secret).
3. The browser calls `POST /api/items` with the access token. The API validates the token (signature, issuer, audience, expiry, scope), stores the item in Cosmos DB and returns a **pre-signed S3 URL** valid for 5 minutes.
4. The browser uploads the photo **directly to the private S3 bucket** with that URL.
5. S3 emits an `ObjectCreated` event that **triggers the Lambda** (event-driven, not HTTP).
6. The Lambda creates a 320 px thumbnail with Pillow and stores it under `thumbnails/`.
7. The Lambda calls back the Azure API (`POST /api/internal/photo-processed`), proving its identity with a shared secret; the API marks the photo as ready. **This is where the two clouds talk to each other.**
8. The list shows thumbnails through short-lived pre-signed GET URLs; the front end sends the GA4 custom event `report_found_item`.

## Which component runs where, and why

| Component | Cloud | Service | Why this choice |
|---|---|---|---|
| Web interface | Azure | Static Web Apps (Free) | Free static hosting on a global CDN with HTTPS; no server to run. |
| Authentication | Azure | Microsoft Entra ID | Required by the assignment; one app registration acts as the SPA and as the protected API (`api://<client-id>/access_as_user`). |
| Backend API | Azure | Azure Functions, Flex Consumption (Node 22) | Serverless, scales to zero, monthly free grant. Has a **managed identity**, so it reaches Cosmos DB and Key Vault without any password. |
| Database | Azure | Cosmos DB for NoSQL (free tier) | Free tier (1000 RU/s, 25 GB) covers the app; JSON documents fit the item model. **Keys are disabled**: access only with Entra ID roles. |
| Secrets | Azure + AWS | Key Vault, Secrets Manager | Key Vault holds the AWS access key of the API and the callback secret; the API sees them only as Key Vault references. Secrets Manager gives the same callback secret to the Lambda. |
| Object storage | AWS | S3 (private, encrypted, public access blocked) | Cheap object storage; pre-signed URLs let the browser upload/download single objects without credentials. Lifecycle rule deletes objects after 90 days. |
| Event-driven function | AWS | Lambda (Python 3.12) | Triggered by S3 `ObjectCreated` on `uploads/`. Always-free tier covers the usage. |
| Analytics | Google | Google Analytics 4 | Custom events `report_found_item`, `claim_item`, `login`. Note: ad blockers stop GA for some visitors, so the numbers are a lower bound of real usage. |
| Monitoring | Azure | Application Insights + Log Analytics | Request logs and errors of the API (Lambda logs go to CloudWatch, 7 days). |
| IaC | both | Terraform, one stack per cloud, remote state in each cloud | `infra/azure` (state in Azure Blob), `infra/aws` (state in S3 with native locking). |
| CI/CD | GitHub | GitHub Actions + OIDC | Plan on pull requests, deploy on merge; both clouds trust GitHub's OIDC token, no secrets stored. |

**Why split it this way?** Identity, front end, API and data sit together on Azure, close to Entra ID, which
the assignment requires. AWS hosts the storage-plus-event part (S3 → Lambda), the classic event-driven
pattern. The two clouds are coupled in both directions: the API signs S3 URLs, and the Lambda calls the API.
Both regions are in Sweden (Azure Sweden Central, AWS Stockholm) to keep the cross-cloud calls short.

## Security

- **No secrets in code or in the repository.** `.gitignore` was the first commit; GitHub secret scanning and push protection are on.
- **No secrets in plain app settings.** Function App settings hold Key Vault references (`@Microsoft.KeyVault(SecretUri=...)`), resolved by the platform with the app's managed identity.
- **Passwordless where possible.** Cosmos DB keys disabled (RBAC only); Terraform state accessed with Entra ID (`use_azuread_auth`); CI/CD uses OIDC.
- **Least privilege.** The API's AWS user may only put `uploads/*` and get photos; the Lambda role may only read `uploads/*`, write `thumbnails/*`, read one secret and write its logs; the API identity has *Key Vault Secrets User* (read only).
- **Token validation in the backend.** Every items route checks the Entra ID token; the callback route checks the shared secret in constant time.

## Repository layout

```
infra/bootstrap/   Remote state storage + GitHub OIDC identities (run once, local state)
infra/azure/       Terraform stack for Azure (Entra ID, Functions, Cosmos DB, Key Vault, Static Web App)
infra/aws/         Terraform stack for AWS (S3, Lambda, IAM, Secrets Manager)
api/               Backend API (Azure Functions, Node 22)
lambda/thumbnail/  S3-triggered thumbnail function (Python 3.12 + Pillow)
frontend/          Static front end (HTML/JS, MSAL.js, GA4)
scripts/           PowerShell helpers (env, build, deploy, GitHub setup)
.github/workflows/ ci.yml (checks + plan), deploy.yml (apply + deploy)
```

## How to deploy

Normally the **Deploy** workflow does everything on every merge to `main`. A fresh environment is set up once from a developer machine.

Prerequisites: Terraform >= 1.10, Azure CLI (`az login`), AWS CLI with a local profile named `kayip`, Node.js 22, Python 3, GitHub CLI.

```powershell
# 0. In every new PowerShell session (sets AWS_PROFILE and ARM_SUBSCRIPTION_ID, no secrets)
. .\scripts\set-env.ps1

# 1. One-time: remote state storage + CI/CD identities (local state, see below)
cd infra/bootstrap
terraform init
terraform apply          # also writes infra/azure/backend.hcl and infra/aws/backend.hcl
cd ../..
.\scripts\set-github-vars.ps1

# 2. Azure stack (state in Azure Blob Storage)
cd infra/azure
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

# 5. Deploy the API and the front end
cd ../..
.\scripts\deploy-api.ps1
.\scripts\deploy-web.ps1

# 6. Protect main (changes only through pull requests with passing checks)
.\scripts\protect-main.ps1
```

On a fresh environment the order matters: the AWS stack needs the API URL from the Azure stack,
and the Azure stack needs the AWS secrets (step 4). After that, every merge to `main` runs the full deployment.

## CI/CD (GitHub Actions + OIDC)

| Workflow | When | What |
|---|---|---|
| `.github/workflows/ci.yml` | every pull request (and main) | `terraform fmt`, `terraform validate` (3 stacks), API install + syntax check, Lambda package build, **`terraform plan`** for the AWS and Azure stacks (pull requests only, summary on the run page) |
| `.github/workflows/deploy.yml` | merge to `main` (or manual run) | `terraform apply` AWS then Azure, deploy the API to Azure Functions, generate `config.js` and deploy the front end to Static Web Apps |

**No secrets in GitHub.** Both clouds trust GitHub's OIDC token for this repository only
(main branch and pull requests; both GitHub subject formats, including the immutable `repo:oznc10@191025871/cloud-term-project@1472425278:...` used by new repositories):

- Azure: app registration `kayip-github-actions` with federated credentials (`infra/bootstrap/github-oidc.tf`)
- AWS: IAM OIDC identity provider `token.actions.githubusercontent.com` + role `kayip-github-actions`

The workflows only need four repository **variables** (ids, not passwords):
`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`, `AWS_ROLE_ARN` (set by `scripts/set-github-vars.ps1`).

## Resources created manually

| Resource | Why it is not in a remote-state Terraform stack |
|---|---|
| Budget alerts (USD 5) on Azure and AWS | Required *before* anything is built, so they exist before any Terraform runs. |
| AWS IAM user `omer-admin` + its access key | Local CLI identity used to run Terraform from the developer machine; it cannot create itself. CI/CD does not use it (OIDC instead). |
| `infra/bootstrap` stack (state storage account + state bucket, GitHub OIDC identities) | Created **with Terraform**, but with *local* state: the remote state backend cannot store its own state before it exists, and the pipeline cannot create the identity it runs as (chicken-and-egg). Run once by hand; its local state file is git-ignored. |
| Google Analytics 4 property | Created in the Google Analytics console (not an Azure/AWS resource); its measurement id is a Terraform variable. |

## Cost

Everything uses free tiers, free offers or credits, and scales to zero when idle.

| Service | Pricing model used | Estimated cost / month |
|---|---|---|
| Static Web Apps | Free plan | $0 |
| Azure Functions (Flex Consumption) | Pay per execution, monthly free grant | $0 |
| Cosmos DB | Free tier (1000 RU/s, 25 GB); database at 400 RU/s | $0 |
| Key Vault | ~$0.03 per 10,000 operations | < $0.01 |
| Storage accounts (state + function package) | LRS, a few MB | < $0.05 |
| Application Insights / Log Analytics | First 5 GB per month free | $0 |
| S3 | A few MB, lifecycle 90 days | < $0.01 |
| Lambda | Always-free tier (1M requests) | $0 |
| Secrets Manager | $0.40 per secret per month (1 secret) | ~$0.40 (covered by AWS Free Tier credits) |
| CloudWatch Logs | 7-day retention, tiny volume | $0 |
| **Total** | | **< $1 per month**, far below the USD 30 limit |

Budget alerts of USD 5 exist on both accounts. The environment is removed with `terraform destroy` after the recording.

### Actual cost (13 December 2026, whole project so far)

| Cloud | Actual cost | Notes |
|---|---|---|
| Azure | **< $0.01** | Key Vault, Storage, Functions each below one cent. (The "forecast" in the screenshot is Azure's extrapolation to month end; the environment is destroyed after the recording.) |
| AWS | **$0.04** | Free plan, covered by Free Tier credits; budget status OK. |
| **Total** | **≈ $0.05** | Far below the USD 30 limit. |

**Azure — Cost Management, Cost analysis (subscription):**

![Azure actual cost](docs/cost-azure.png)

**AWS — Billing and Cost Management home:**

![AWS actual cost](docs/cost-aws.png)

## Tear down

```powershell
. .\scripts\set-env.ps1
cd infra/aws;       terraform destroy   # S3 (force_destroy), Lambda, IAM, secret
cd ../azure;        terraform destroy   # Function App, Cosmos DB, Key Vault, Static Web App, Entra app
cd ../bootstrap;    terraform destroy   # state storage + CI/CD identities (last)
```

## What could be improved

- Narrower CI/CD permissions: a read-only identity for pull requests and a custom least-privilege role for deployments (now Owner / AdministratorAccess, trusted only for this repository).
- Replace the API's AWS access key with workload identity federation (Azure managed identity → AWS role), removing the last long-lived key.
- Separate `dev` and `prod` environments with their own state.
- Image moderation or automatic labels (e.g. Amazon Rekognition) and notifications when a matching item is reported.
- Automated tests for the API and an end-to-end test in the pipeline.

## Contribution

Solo project — all work by Ömer Özenç.
