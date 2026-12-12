# -----------------------------------------------------------------------------
# Backend: Azure Functions on the Flex Consumption plan.
# Serverless: no server to manage, scales to zero, billed per execution
# (a monthly free grant covers this project).
# -----------------------------------------------------------------------------

# Storage the Functions platform needs (code package + internal bookkeeping)
resource "azurerm_storage_account" "fn" {
  name                            = "stkayipfn${local.suffix}"
  resource_group_name             = azurerm_resource_group.app.name
  location                        = azurerm_resource_group.app.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  tags                            = local.tags
}

resource "azurerm_storage_container" "fn_package" {
  name                  = "app-package"
  storage_account_id    = azurerm_storage_account.fn.id
  container_access_type = "private"
}

# Logs and request traces (to debug the API)
resource "azurerm_log_analytics_workspace" "logs" {
  name                = "log-kayip-${local.suffix}"
  location            = azurerm_resource_group.app.location
  resource_group_name = azurerm_resource_group.app.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

resource "azurerm_application_insights" "api" {
  name                = "appi-kayip-${local.suffix}"
  location            = azurerm_resource_group.app.location
  resource_group_name = azurerm_resource_group.app.name
  workspace_id        = azurerm_log_analytics_workspace.logs.id
  application_type    = "web"
  tags                = local.tags
}

resource "azurerm_service_plan" "api" {
  name                = "asp-kayip-${local.suffix}"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  os_type             = "Linux"
  sku_name            = "FC1" # Flex Consumption
  tags                = local.tags
}

resource "azurerm_function_app_flex_consumption" "api" {
  name                = "func-kayip-${local.suffix}"
  resource_group_name = azurerm_resource_group.app.name
  location            = azurerm_resource_group.app.location
  service_plan_id     = azurerm_service_plan.api.id

  # Where the deployed code package lives; accessed with the app's own identity
  storage_container_type      = "blobContainer"
  storage_container_endpoint  = "${azurerm_storage_account.fn.primary_blob_endpoint}${azurerm_storage_container.fn_package.name}"
  storage_authentication_type = "SystemAssignedIdentity"

  runtime_name           = "node"
  runtime_version        = "22"
  maximum_instance_count = 40
  instance_memory_in_mb  = 2048

  # Managed identity: an Entra ID identity for the app itself.
  # It is how the API reaches Cosmos DB and Key Vault without any password.
  identity {
    type = "SystemAssigned"
  }

  site_config {
    application_insights_connection_string = azurerm_application_insights.api.connection_string

    # Which web sites may call this API from a browser
    cors {
      allowed_origins = concat(var.cors_allowed_origins, [local.web_origin])
    }
  }

  # Plain, NON-secret configuration only. Secrets will be Key Vault references.
  app_settings = {
    AzureWebJobsStorage__accountName = azurerm_storage_account.fn.name
    COSMOS_ENDPOINT                  = azurerm_cosmosdb_account.db.endpoint
    COSMOS_DATABASE                  = azurerm_cosmosdb_sql_database.app.name
    COSMOS_CONTAINER                 = azurerm_cosmosdb_sql_container.items.name
    AUTH_TENANT_ID                   = data.azuread_client_config.current.tenant_id
    AUTH_CLIENT_ID                   = azuread_application.app.client_id

    # AWS S3 (photos). Non-secret names in plain text ...
    PHOTOS_BUCKET = local.aws.photos_bucket
    PHOTOS_REGION = var.aws_region
    # ... secrets only as Key Vault references
    AWS_ACCESS_KEY_ID     = local.kv_ref["aws-access-key-id"]
    AWS_SECRET_ACCESS_KEY = local.kv_ref["aws-secret-access-key"]
    CALLBACK_SECRET       = local.kv_ref["callback-secret"]
  }

  tags = local.tags
}

# The app's identity may use its own storage account (package + host state)
resource "azurerm_role_assignment" "fn_storage" {
  scope                = azurerm_storage_account.fn.id
  role_definition_name = "Storage Blob Data Owner"
  principal_id         = azurerm_function_app_flex_consumption.api.identity[0].principal_id
}
