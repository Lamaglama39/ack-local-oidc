# サムプリントは指定しない。IAMがサーバー証明書から取得し、JWKSエンドポイントの検証にはAWSが信頼するルートCAのライブラリを使う
resource "aws_iam_openid_connect_provider" "kind" {
  url            = local.issuer_url
  client_id_list = ["sts.amazonaws.com"]

  # CloudFront経由でディスカバリードキュメントを読める状態になってから作る
  depends_on = [
    aws_s3_object.openid_configuration,
    aws_s3_bucket_policy.oidc,
  ]
}

data "aws_iam_policy_document" "ack_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.kind.arn]
    }

    # ACKのコントローラーのServiceAccountが、STS向けに発行したトークンだけを受け付ける
    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:sub"
      values   = ["system:serviceaccount:${var.ack_namespace}:${var.ack_service_account}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.issuer_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ack_s3_controller" {
  name               = "${var.project}-s3-controller"
  assume_role_policy = data.aws_iam_policy_document.ack_trust.json
}

# 検証用の名前のバケットだけを操作できるように絞る（ACKが推奨するAmazonS3FullAccessは使わない）
data "aws_iam_policy_document" "ack_s3" {
  statement {
    sid       = "ListBuckets"
    actions   = ["s3:ListAllMyBuckets"]
    resources = ["*"]
  }

  statement {
    sid     = "ManageDemoBuckets"
    actions = ["s3:*"]
    resources = [
      "arn:aws:s3:::${var.managed_bucket_prefix}*",
      "arn:aws:s3:::${var.managed_bucket_prefix}*/*",
    ]
  }
}

resource "aws_iam_role_policy" "ack_s3_controller" {
  name   = "manage-demo-buckets"
  role   = aws_iam_role.ack_s3_controller.id
  policy = data.aws_iam_policy_document.ack_s3.json
}
