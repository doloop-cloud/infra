terraform {
  required_version = ">= 1.17.0"

  # Azure Local Network Gateway 와 VPN Connection 관리에 사용하는 Provider
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}