# -----------------------------------------------------------------------------
# Shared secret between the Lambda (AWS) and the API (Azure).
# When the Lambda tells the API "thumbnail ready", it proves who it is with
# this secret. AWS side: Secrets Manager (read by the Lambda at runtime).
# Azure side: the same value goes into Key Vault (see infra/azure/aws-link.tf).
# -----------------------------------------------------------------------------

resource "random_password" "callback" {
  length  = 48
  special = false
}

resource "aws_secretsmanager_secret" "callback" {
  name                    = "kayip/callback-secret"
  recovery_window_in_days = 0 # delete immediately on destroy (student project)
}

resource "aws_secretsmanager_secret_version" "callback" {
  secret_id     = aws_secretsmanager_secret.callback.id
  secret_string = random_password.callback.result
}
