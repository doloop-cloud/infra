# core/azure: VNet · AKS Automatic · MySQL · Key Vault · DNS (Active, 한국)
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }

    # mysql 모듈이 관리자 비밀번호 난수를 만든다 (ephemeral random_password)
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }

    # db-repl-account 모듈이 복제 계정 비밀번호를 AWS Secrets Manager 에도 넣는다 (RDS 쪽이 읽는다)
    # CI 는 state(S3) 때문에 모든 스택에서 AWS 에 로그인해 있다 (_terraform.yml)
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }

    # AKS Automatic 의 서비스 대역(service_cidr) 등 azurerm 리소스에 없는 설정을 넣기 위해 사용
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }

  # bucket · region 은 CI 가 -backend-config 로 넘긴다 (README 3. state)
  backend "s3" {
    key          = "core/azure/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

# 구독 · 테넌트 · 인증은 환경 변수로 받는다
#   CI   : ARM_USE_OIDC · ARM_CLIENT_ID · ARM_TENANT_ID · ARM_SUBSCRIPTION_ID (_terraform.yml)
#   로컬 : az login 후 export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
provider "azurerm" {
  features {}
}

provider "azapi" {}

# AWS 리소스는 db-repl-account 모듈의 Secrets Manager 시크릿뿐이다
provider "aws" {
  region = "ap-northeast-2"

  default_tags {
    tags = local.tags
  }
}
