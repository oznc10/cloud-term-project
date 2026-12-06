locals {
  tags = {
    project    = "kampus-kayip-esya"
    managed_by = "terraform"
    stack      = "azure"
  }
}

# Every Azure resource of the app lives in this one group, so the whole
# environment can be inspected (and destroyed) in one place.
resource "azurerm_resource_group" "app" {
  name     = "rg-kayip-app"
  location = var.location
  tags     = local.tags
}
