# -----------------------------------------------------------------------------
# Object storage: private S3 bucket for the item photos.
#   uploads/<item-id>.<ext>     original photo, uploaded by the browser
#   thumbnails/<item-id>.jpg    small version, produced by the Lambda
# Nothing is public: the browser only gets short-lived pre-signed URLs.
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "photos" {
  bucket        = "kayip-photos-${data.aws_caller_identity.current.account_id}"
  force_destroy = true # allows `terraform destroy` with photos inside
}

resource "aws_s3_bucket_public_access_block" "photos" {
  bucket                  = aws_s3_bucket.photos.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "photos" {
  bucket = aws_s3_bucket.photos.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Browsers may PUT (upload) and GET (view) through pre-signed URLs
resource "aws_s3_bucket_cors_configuration" "photos" {
  bucket = aws_s3_bucket.photos.id
  cors_rule {
    allowed_methods = ["PUT", "GET"]
    allowed_origins = var.upload_cors_origins
    allowed_headers = ["*"]
    max_age_seconds = 3000
  }
}

# Old uploads are not needed forever: keeps storage (and cost) small
resource "aws_s3_bucket_lifecycle_configuration" "photos" {
  bucket = aws_s3_bucket.photos.id
  rule {
    id     = "expire-after-90-days"
    status = "Enabled"
    filter {}
    expiration {
      days = 90
    }
  }
}

# -----------------------------------------------------------------------------
# Identity the Azure API uses to create pre-signed URLs.
# Least privilege: only upload originals and read photos, nothing else.
# Its access key is stored in Azure Key Vault (never in code or app settings).
# -----------------------------------------------------------------------------

resource "aws_iam_user" "api_presigner" {
  name = "kayip-api-presigner"
}

resource "aws_iam_user_policy" "api_presigner" {
  name = "photos-presign"
  user = aws_iam_user.api_presigner.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:PutObject"]
        Resource = "${aws_s3_bucket.photos.arn}/uploads/*"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = ["${aws_s3_bucket.photos.arn}/uploads/*", "${aws_s3_bucket.photos.arn}/thumbnails/*"]
      }
    ]
  })
}

resource "aws_iam_access_key" "api_presigner" {
  user = aws_iam_user.api_presigner.name
}
