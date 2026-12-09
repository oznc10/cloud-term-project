data "aws_caller_identity" "current" {}

# The Azure stack's outputs (the API's URL). Reading another stack's state is
# how the two clouds' Terraform stacks share non-secret facts.
data "terraform_remote_state" "azure" {
  backend = "azurerm"
  config = merge(var.azure_state, {
    use_azuread_auth = true
  })
}

locals {
  api_base_url = data.terraform_remote_state.azure.outputs.api_base_url
}
