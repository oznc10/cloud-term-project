variable "azure_location" {
  description = "Azure region for the state storage."
  type        = string
  default     = "swedencentral"
}

variable "aws_region" {
  description = "AWS region for the state bucket."
  type        = string
  default     = "eu-north-1"
}
