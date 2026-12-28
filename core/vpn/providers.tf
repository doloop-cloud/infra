# ------------------------------------------------------------
# core/vpn: Azure - AWS Site-to-Site VPN
# ------------------------------------------------------------

terraform {
  required_version = ">= 1.17.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }

    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }

  # VPN 전용 Terraform State
  backend "s3" {
    key          = "core/vpn/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

# AWS Provider
provider "aws" {
  region = local.aws_region

  default_tags {
    tags = local.tags
  }
}

# Azure Provider
provider "azurerm" {
  features {}
}