terraform {
  required_version = ">= 1.17.0"

  # Azure VPN 리소스 관리에 사용하는 Provider
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}