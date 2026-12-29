output "issuer_url" {
  description = "Value for kube-apiserver --service-account-issuer."
  value       = local.issuer_url
}

output "jwks_uri" {
  description = "Value for kube-apiserver --service-account-jwks-uri."
  value       = local.jwks_uri
}

output "oidc_bucket" {
  description = "S3 bucket to upload the JWKS to."
  value       = aws_s3_bucket.oidc.bucket
}

output "ack_role_arn" {
  description = "IAM role ARN for the ACK S3 controller."
  value       = aws_iam_role.ack_s3_controller.arn
}
