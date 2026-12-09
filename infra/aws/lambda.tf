# -----------------------------------------------------------------------------
# Serverless function triggered by an EVENT (not HTTP):
#   a photo lands in s3://.../uploads/  ->  S3 emits "ObjectCreated"
#   -> Lambda makes a thumbnail -> calls the Azure API to record it.
# -----------------------------------------------------------------------------

locals {
  lambda_name = "kayip-thumbnail"
  # Built by scripts/build-lambda.ps1 (or lambda/thumbnail/build.sh in CI):
  # the handler + the Pillow image library compiled for Lambda's Linux.
  lambda_zip = "${path.module}/../../lambda/thumbnail/dist/thumbnail.zip"
}

resource "aws_cloudwatch_log_group" "thumbnail" {
  name              = "/aws/lambda/${local.lambda_name}"
  retention_in_days = 7
}

# The role (identity) the Lambda runs as, and what it may do
resource "aws_iam_role" "thumbnail" {
  name = "${local.lambda_name}-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy" "thumbnail" {
  name = "thumbnail-permissions"
  role = aws_iam_role.thumbnail.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["s3:GetObject"], Resource = "${aws_s3_bucket.photos.arn}/uploads/*" },
      { Effect = "Allow", Action = ["s3:PutObject"], Resource = "${aws_s3_bucket.photos.arn}/thumbnails/*" },
      { Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = aws_secretsmanager_secret.callback.arn },
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = "${aws_cloudwatch_log_group.thumbnail.arn}:*" }
    ]
  })
}

resource "aws_lambda_function" "thumbnail" {
  function_name    = local.lambda_name
  role             = aws_iam_role.thumbnail.arn
  runtime          = "python3.12"
  handler          = "app.handler"
  filename         = local.lambda_zip
  source_code_hash = filebase64sha256(local.lambda_zip)
  timeout          = 30
  memory_size      = 512

  environment {
    variables = {
      CALLBACK_URL        = "${local.api_base_url}/internal/photo-processed"
      CALLBACK_SECRET_ARN = aws_secretsmanager_secret.callback.arn
      THUMBNAIL_PREFIX    = "thumbnails/"
    }
  }

  depends_on = [aws_cloudwatch_log_group.thumbnail]
}

# Allow S3 to invoke the function ...
resource "aws_lambda_permission" "s3" {
  statement_id  = "AllowS3Invoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.thumbnail.function_name
  principal     = "s3.amazonaws.com"
  source_arn    = aws_s3_bucket.photos.arn
}

# ... and tell S3 to do so for every new object under uploads/
resource "aws_s3_bucket_notification" "photos" {
  bucket = aws_s3_bucket.photos.id
  lambda_function {
    lambda_function_arn = aws_lambda_function.thumbnail.arn
    events              = ["s3:ObjectCreated:*"]
    filter_prefix       = "uploads/"
  }
  depends_on = [aws_lambda_permission.s3]
}
