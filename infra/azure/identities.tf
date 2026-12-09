# -----------------------------------------------------------------------------
# Who manages this stack. Terraform runs either as YOU (from your machine) or
# as the GitHub Actions identity (CI/CD). Everything that grants rights uses
# these fixed ids instead of "whoever is running Terraform right now", so both
# runs produce the same plan.
# -----------------------------------------------------------------------------

variable "owner_object_id" {
  description = "Entra ID object id of the project owner (your user)."
  type        = string
  default     = "f2ce25c6-83e2-4556-8152-a2113d82bb50"
}

# Created in infra/bootstrap/github-oidc.tf
data "azuread_service_principal" "github" {
  display_name = "kayip-github-actions"
}

locals {
  admins = [var.owner_object_id, data.azuread_service_principal.github.object_id]
}

# The pipeline must also write the Key Vault secrets (data-plane role)
resource "azurerm_role_assignment" "github_kv_officer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azuread_service_principal.github.object_id
}
