variable "region" {
  description = "AWS region for the application resources."
  type        = string
  default     = "eu-north-1"
}

variable "azure_state" {
  description = "Where the Azure stack keeps its state (names only, see infra/azure/backend.hcl)."
  type = object({
    resource_group_name  = string
    storage_account_name = string
    container_name       = string
    key                  = string
  })
  default = {
    resource_group_name  = "rg-kayip-tfstate"
    storage_account_name = "stkayiptfzj96k4s1"
    container_name       = "tfstate"
    key                  = "azure.tfstate"
  }
}

variable "upload_cors_origins" {
  description = "Browser origins allowed to upload/download photos with pre-signed URLs."
  type        = list(string)
  default     = ["*"] # access is still controlled by the pre-signed URL signature
}
