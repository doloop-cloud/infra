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