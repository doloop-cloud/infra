# 모듈이 쓰는 Terraform / provider 버전만 적는다
# (provider · backend 블록은 루트에만 둔다 - README 규칙)
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
    # AKS Automatic 의 서비스 대역 설정이 azurerm 리소스에 없어서 azapi 로 만든다
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
  }
}