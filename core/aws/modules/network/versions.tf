# 모듈이 쓰는 Terraform / provider 버전만 적는다
# (provider · backend 블록은 루트에만 둔다 - README 규칙)
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}