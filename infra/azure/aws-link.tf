# -----------------------------------------------------------------------------
# Link to the AWS stack: read its outputs from its remote state in S3, put the
# secrets into Key Vault, and let the API reference them.
#
# Deploy order on a fresh environment: azure -> aws -> azure.
# On the very first Azure apply the AWS state does not exist yet; the defaults
# below are used and the secrets hold a placeholder until the second apply.
# -----------------------------------------------------------------------------

data "terraform_remote_state" "aws" {
  backend = "s3"
  config = {
    bucket = var.aws_state_bucket
    key    = "aws.tfstate"
    region = var.aws_region
  }
  defaults = {
    region                          = var.aws_region
    photos_bucket                   = ""
    api_presigner_access_key_id     = ""
    api_presigner_secret_access_key = ""
    callback_secret                 = ""
  }
}

locals {
  aws = data.terraform_remote_state.aws.outputs

  kv_secrets = {
    "aws-access-key-id"     = local.aws.api_presigner_access_key_id
    "aws-secret-access-key" = local.aws.api_presigner_secret_access_key
    "callback-secret"       = local.aws.callback_secret
  }
}

resource "azurerm_key_vault_secret" "aws" {
  # Iterate over the names only (the values are sensitive)
  for_each     = toset(["aws-access-key-id", "aws-secret-access-key", "callback-secret"])
  name         = each.key
  value        = local.kv_secrets[each.key] != "" ? local.kv_secrets[each.key] : "not-set-yet"
  key_vault_id = azurerm_key_vault.kv.id

  # The role that allows writing secrets must exist first
  depends_on = [azurerm_role_assignment.me_kv_officer, azurerm_role_assignment.github_kv_officer]
}

locals {
  # App settings that point INTO Key Vault instead of holding the value.
  # The Functions platform resolves them with the app's managed identity.
  kv_ref = { for k, s in azurerm_key_vault_secret.aws : k => "@Microsoft.KeyVault(SecretUri=${s.versionless_id})" }
}
