terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state in S3 with native S3 locking (no DynamoDB table needed).
  # Names live in backend.hcl:  terraform init "-backend-config=backend.hcl"
  backend "s3" {}
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      project    = "kampus-kayip-esya"
      managed_by = "terraform"
      stack      = "aws"
    }
  }
}
