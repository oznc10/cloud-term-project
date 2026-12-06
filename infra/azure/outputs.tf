output "resource_group" {
  value = azurerm_resource_group.app.name
}

output "tenant_id" {
  value = data.azuread_client_config.current.tenant_id
}

output "client_id" {
  description = "Application (client) id of the app registration (not a secret)."
  value       = azuread_application.app.client_id
}

output "api_scope" {
  description = "Scope the front end requests to call the backend."
  value       = "api://${azuread_application.app.client_id}/access_as_user"
}
