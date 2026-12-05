# Where Baserow keeps the files people upload and the exports they download: one private S3 bucket. Nothing in it is
# public. Baserow hands browsers short-lived signed links, so the bucket answers cross-origin reads from Baserow's
# own address only. Baserow's task reaches it with its own role (no access keys).

locals {
  name = "baserow-${var.install_id}-files"
}

resource "aws_s3_bucket" "files" {
  bucket = local.name

  # Removing the install removes the files with it, as it removes the database.
  force_destroy = true
}

resource "aws_s3_bucket_ownership_controls" "files" {
  bucket = aws_s3_bucket.files.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "files" {
  bucket                  = aws_s3_bucket.files.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "files" {
  bucket = aws_s3_bucket.files.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_cors_configuration" "files" {
  bucket = aws_s3_bucket.files.id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["GET", "HEAD"]
    allowed_origins = ["https://${var.domain_name}"]
    expose_headers  = ["ETag", "Content-Length", "Content-Type"]
    max_age_seconds = 3000
  }
}
