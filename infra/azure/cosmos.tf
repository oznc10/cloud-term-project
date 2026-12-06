# -----------------------------------------------------------------------------
# Database: Azure Cosmos DB (NoSQL API), free tier.
# Free tier = first 1000 RU/s and 25 GB free, one free account per subscription.
# -----------------------------------------------------------------------------

resource "azurerm_cosmosdb_account" "db" {
  name                = "cosmos-kayip-${local.suffix}"
  location            = azurerm_resource_group.app.location
  resource_group_name = azurerm_resource_group.app.name
  offer_type          = "Standard"
  kind                = "GlobalDocumentDB"
  free_tier_enabled   = true

  # No keys at all: every client must sign in with Entra ID and have a role.
  local_authentication_disabled = true

  consistency_policy {
    consistency_level = "Session"
  }

  geo_location {
    location          = azurerm_resource_group.app.location
    failover_priority = 0
  }

  tags = local.tags
}

resource "azurerm_cosmosdb_sql_database" "app" {
  name                = "kayip"
  resource_group_name = azurerm_resource_group.app.name
  account_name        = azurerm_cosmosdb_account.db.name
  throughput          = 400 # shared by all containers; inside the free 1000 RU/s
}

# One container (like a table) for the found items. Each item is a JSON document.
resource "azurerm_cosmosdb_sql_container" "items" {
  name                = "items"
  resource_group_name = azurerm_resource_group.app.name
  account_name        = azurerm_cosmosdb_account.db.name
  database_name       = azurerm_cosmosdb_sql_database.app.name
  partition_key_paths = ["/id"]
}

# Built-in data-plane role "Cosmos DB Built-in Data Contributor"
locals {
  cosmos_data_contributor = "${azurerm_cosmosdb_account.db.id}/sqlRoleDefinitions/00000000-0000-0000-0000-000000000002"
}

# The API (its managed identity) may read and write documents
resource "azurerm_cosmosdb_sql_role_assignment" "api" {
  resource_group_name = azurerm_resource_group.app.name
  account_name        = azurerm_cosmosdb_account.db.name
  role_definition_id  = local.cosmos_data_contributor
  principal_id        = azurerm_function_app_flex_consumption.api.identity[0].principal_id
  scope               = azurerm_cosmosdb_account.db.id
}

# You may too (Data Explorer in the portal, handy for the demo)
resource "azurerm_cosmosdb_sql_role_assignment" "me" {
  resource_group_name = azurerm_resource_group.app.name
  account_name        = azurerm_cosmosdb_account.db.name
  role_definition_id  = local.cosmos_data_contributor
  principal_id        = data.azurerm_client_config.current.object_id
  scope               = azurerm_cosmosdb_account.db.id
}
