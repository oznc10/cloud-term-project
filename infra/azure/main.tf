data "azurerm_client_config" "current" {}

locals {
  tags = {
    project    = "kampus-kayip-esya"
    managed_by = "terraform"
    stack      = "azure"
  }

  # Some Azure names must be globally unique (Key Vault, Function App, storage).
  # A short, stable suffix derived from the subscription id keeps them unique
  # and predictable (the AWS side will need to know the API's host name).
  suffix = substr(sha1(data.azurerm_client_config.current.subscription_id), 0, 6)
}

# Every Azure resource of the app lives in this one group, so the whole
# environment can be inspected (and destroyed) in one place.
resource "azurerm_resource_group" "app" {
  name     = "rg-kayip-app"
  location = var.location
  tags     = local.tags
}
