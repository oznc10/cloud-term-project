# Resources (S3 photo bucket, Lambda) are added in the next steps.
# For now this stack only proves that Terraform can reach the account
# and keep its state in the remote S3 backend.
data "aws_caller_identity" "current" {}
