output "account_id" {
  value = data.aws_caller_identity.current.account_id
}

output "region" {
  value = var.region
}

output "photos_bucket" {
  value = aws_s3_bucket.photos.bucket
}

output "thumbnail_function" {
  value = aws_lambda_function.thumbnail.function_name
}

# Read by the Azure stack and stored in Key Vault. Marked sensitive so
# Terraform never prints them.
output "api_presigner_access_key_id" {
  value     = aws_iam_access_key.api_presigner.id
  sensitive = true
}

output "api_presigner_secret_access_key" {
  value     = aws_iam_access_key.api_presigner.secret
  sensitive = true
}

output "callback_secret" {
  value     = random_password.callback.result
  sensitive = true
}
