# -----------------------------------------------------------------------------
# Secrets: Azure Key Vault. Access is controlled with Azure roles (RBAC).
# Secrets are added in the next step (AWS credentials, callback secret);
# the API reads them through Key Vault references, never as plain settings.
# -----------------------------------------------------------------------------

resource "azurerm_key_vault" "kv" {
  name                       = "kv-kayip-${local.suffix}"
  location                   = azurerm_resource_group.app.location
  resource_group_name        = azurerm_resource_group.app.name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false # lets `terraform destroy` remove it completely

  tags = local.tags
}

# You (and Terraform running as you) may create and update secrets
resource "azurerm_role_assignment" "me_kv_officer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

# The API may only READ secrets
resource "azurerm_role_assignment" "api_kv_user" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_function_app_flex_consumption.api.identity[0].principal_id
}
