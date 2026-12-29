data "aws_caller_identity" "current" {}

locals {
  issuer_host = aws_cloudfront_distribution.oidc.domain_name
  issuer_url  = "https://${local.issuer_host}"
  jwks_uri    = "${local.issuer_url}/openid/v1/jwks"
}

# kube-apiserverのOIDCディスカバリードキュメントとJWKSを置く。バケットは公開せず、CloudFront経由でだけ読めるようにする
resource "aws_s3_bucket" "oidc" {
  bucket        = "${var.project}-oidc-${data.aws_caller_identity.current.account_id}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "oidc" {
  bucket = aws_s3_bucket.oidc.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_cloudfront_origin_access_control" "oidc" {
  name                              = "${var.project}-oidc"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# kindのクラスターを作り直すとJWKSが変わる。古い鍵を配信し続けないよう、CloudFrontではキャッシュしない
data "aws_cloudfront_cache_policy" "caching_disabled" {
  name = "Managed-CachingDisabled"
}

resource "aws_cloudfront_distribution" "oidc" {
  enabled             = true
  comment             = "OIDC issuer for local kind cluster (ACK)"
  price_class         = "PriceClass_200"
  http_version        = "http2and3"
  is_ipv6_enabled     = true
  default_root_object = "index.html"

  origin {
    origin_id                = "oidc-bucket"
    domain_name              = aws_s3_bucket.oidc.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.oidc.id
  }

  default_cache_behavior {
    target_origin_id       = "oidc-bucket"
    viewer_protocol_policy = "https-only"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_disabled.id
    compress               = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

data "aws_iam_policy_document" "oidc_bucket" {
  statement {
    sid       = "AllowCloudFrontServicePrincipalReadOnly"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.oidc.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.oidc.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "oidc" {
  bucket = aws_s3_bucket.oidc.id
  policy = data.aws_iam_policy_document.oidc_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.oidc]
}

# IAM OIDCプロバイダーは作成時にディスカバリードキュメントを検証するため、プロバイダーより先に置く。
# 中身はissuerとjwks_uriだけで決まるので、kube-apiserverが返すものと同じ内容をここで作る
resource "aws_s3_object" "openid_configuration" {
  bucket       = aws_s3_bucket.oidc.id
  key          = ".well-known/openid-configuration"
  content_type = "application/json"
  content = jsonencode({
    issuer                                = local.issuer_url
    jwks_uri                              = local.jwks_uri
    response_types_supported              = ["id_token"]
    subject_types_supported               = ["public"]
    id_token_signing_alg_values_supported = ["RS256"]
  })
}
