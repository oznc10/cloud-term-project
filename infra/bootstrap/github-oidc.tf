# -----------------------------------------------------------------------------
# CI/CD identities for GitHub Actions, with OIDC (no stored passwords or keys).
#
# How OIDC works here: when a workflow runs, GitHub issues it a short-lived
# signed token that says "I am repo oznc10/cloud-term-project, branch main"
# (or "a pull request in that repo"). Azure and AWS are configured below to
# TRUST exactly those tokens and exchange them for temporary credentials.
# Nothing secret is stored in GitHub.
#
# These identities live in the bootstrap stack because the pipeline needs them
# before it can run anything (same chicken-and-egg as the state storage).
# -----------------------------------------------------------------------------

locals {
  # Repositories created after 15 July 2026 get GitHub's "immutable" subject
  # format, which adds the numeric owner and repository ids:
  #   repo:oznc10@191025871/cloud-term-project@1472425278:ref:refs/heads/main
  # Ids never change, so a deleted-and-recreated repo with the same name
  # cannot inherit this trust. The classic name-only format is kept too.
  github_repo           = "oznc10/cloud-term-project"
  github_repo_immutable = "oznc10@191025871/cloud-term-project@1472425278"

  github_subjects = {
    main                 = "repo:${local.github_repo_immutable}:ref:refs/heads/main" # merges to main
    pull-request         = "repo:${local.github_repo_immutable}:pull_request"        # pull requests
    main-classic         = "repo:${local.github_repo}:ref:refs/heads/main"
    pull-request-classic = "repo:${local.github_repo}:pull_request"
  }
}

# ---------------- Azure (Entra ID workload identity federation) ----------------

data "azurerm_subscription" "current" {}
data "azuread_client_config" "current" {}

resource "azuread_application" "github" {
  display_name = "kayip-github-actions"
  owners       = [data.azuread_client_config.current.object_id]
}

resource "azuread_service_principal" "github" {
  client_id = azuread_application.github.client_id
  owners    = [data.azuread_client_config.current.object_id]
}

resource "azuread_application_federated_identity_credential" "github" {
  for_each       = local.github_subjects
  application_id = azuread_application.github.id
  display_name   = "github-${each.key}"
  audiences      = ["api://AzureADTokenExchange"]
  issuer         = "https://token.actions.githubusercontent.com"
  subject        = each.value
}

# Terraform creates resources AND role assignments, which needs Owner.
# (Improvement: a custom role or separate plan/apply identities.)
resource "azurerm_role_assignment" "github_owner" {
  scope                = data.azurerm_subscription.current.id
  role_definition_name = "Owner"
  principal_id         = azuread_service_principal.github.object_id
}

# Read/write the Terraform state blobs with its identity
resource "azurerm_role_assignment" "github_state" {
  scope                = azurerm_storage_account.tfstate.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azuread_service_principal.github.object_id
}

# Microsoft Graph application permissions, so the pipeline can manage the
# app registration of the web app (it is made an owner of it in infra/azure).
data "azuread_service_principal" "msgraph" {
  client_id = "00000003-0000-0000-c000-000000000000"
}

resource "azuread_app_role_assignment" "github_graph" {
  for_each            = toset(["Application.Read.All", "Application.ReadWrite.OwnedBy"])
  app_role_id         = data.azuread_service_principal.msgraph.app_role_ids[each.key]
  principal_object_id = azuread_service_principal.github.object_id
  resource_object_id  = data.azuread_service_principal.msgraph.object_id
}

# ---------------- AWS (IAM OIDC identity provider + role) ----------------

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github" {
  name = "kayip-github-actions"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.github.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = { "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com" }
        StringLike   = { "token.actions.githubusercontent.com:sub" = values(local.github_subjects) }
      }
    }]
  })
}

# The pipeline creates IAM users/roles, S3, Lambda, secrets: broad rights.
# (Improvement: a read-only role for pull requests, a scoped policy for main.)
resource "aws_iam_role_policy_attachment" "github_admin" {
  role       = aws_iam_role.github.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

# ---------------- Values the workflows need (not secrets) ----------------

output "github_azure_client_id" {
  value = azuread_application.github.client_id
}

output "github_azure_tenant_id" {
  value = data.azuread_client_config.current.tenant_id
}

output "github_azure_subscription_id" {
  value = data.azurerm_subscription.current.subscription_id
}

output "github_aws_role_arn" {
  value = aws_iam_role.github.arn
}
