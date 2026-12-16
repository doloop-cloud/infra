# bootstrap-argocd/aws: EKS 에 Argo CD + root Application (site: japan). helm · kubernetes provider 는 1.3.2 에서 추가
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # bucket · region 은 CI 가 -backend-config 로 넘긴다 (README 3. state)
  backend "s3" {
    key          = "bootstrap-argocd/aws/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = local.aws_region

  default_tags {
    tags = local.tags
  }
}
