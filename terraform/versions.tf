terraform {
  required_version = ">= 1.10"

  # 実際に使うバージョンは.tfmin.tomlの基準日より前の最新版を`tfmin lock`でロックファイルに固定する
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project = var.project
    }
  }
}
