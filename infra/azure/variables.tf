variable "location" {
  description = "Azure region for the application resources."
  type        = string
  default     = "swedencentral"
}

variable "spa_redirect_uris" {
  description = "Where Entra ID may redirect after sign-in (local dev for now; the Static Web App URL is added later)."
  type        = list(string)
  default     = ["http://localhost:8080/"]
}

variable "cors_allowed_origins" {
  description = "Browser origins allowed to call the API (local dev for now; the Static Web App URL is added later)."
  type        = list(string)
  default     = ["http://localhost:8080"]
}

variable "aws_state_bucket" {
  description = "S3 bucket holding the AWS stack's state (see infra/aws/backend.hcl)."
  type        = string
  default     = "kayip-tfstate-474444830197"
}

variable "aws_region" {
  description = "AWS region of the photo bucket and the AWS state."
  type        = string
  default     = "eu-north-1"
}

variable "web_location" {
  description = "Region of the Static Web App resource (content is served globally)."
  type        = string
  default     = "eastus2" # westeurope does not accept new free-trial customers
}

variable "ga_measurement_id" {
  description = "Google Analytics 4 measurement id (G-XXXXXXX). Not a secret; empty = analytics off."
  type        = string
  default     = "G-DFZWKF96CR" # GA4 property "Kampus Kayip Esya", web stream kayip-web
}
