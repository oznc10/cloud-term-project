# -----------------------------------------------------------------------------
# Web interface: Azure Static Web Apps (Free tier).
# Hosts the static front end (HTML/CSS/JS) on a global CDN with HTTPS.
# There is no server code here: the browser talks to the API directly.
# -----------------------------------------------------------------------------

resource "azurerm_static_web_app" "web" {
  name                = "swa-kayip-${local.suffix}"
  resource_group_name = azurerm_resource_group.app.name
  location            = var.web_location # Static Web Apps exist only in a few regions
  sku_tier            = "Free"
  sku_size            = "Free"
  tags                = local.tags

  lifecycle {
    # The GitHub deploy action writes the repository URL and branch onto the
    # site. That is not in this code, so terraform plan reported it as drift
    # on every run. These two fields are owned by the deploy, not Terraform.
    ignore_changes = [repository_url, repository_branch]
  }
}

locals {
  web_origin = "https://${azurerm_static_web_app.web.default_host_name}"
}
