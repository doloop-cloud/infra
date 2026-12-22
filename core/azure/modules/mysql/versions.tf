terraform {
  required_version = ">= 1.17.0"

  required_providers {
    azurerm = {
      source = "hashicorp/azurerm"
      # ~> 5.0 = 5.x 안에서만 올린다 (6.0 은 제외)
      version = "~> 5.0"
    }
    # Key Vault 시크릿을 Azure 관리 API(ARM)로 넣는다 (main-secret.tf). 루트의 core/azure 도 이미 쓴다
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}