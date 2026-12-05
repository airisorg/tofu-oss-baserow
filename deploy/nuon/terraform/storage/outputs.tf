output "bucket_name" {
  value       = aws_s3_bucket.files.bucket
  description = "The files bucket (AWS_STORAGE_BUCKET_NAME)."
}

output "bucket_arn" {
  value       = aws_s3_bucket.files.arn
  description = "The files bucket's ARN, for Baserow's task role."
}
