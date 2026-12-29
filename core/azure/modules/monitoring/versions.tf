terraform {
  required_version = ">= 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }

    # AKS 의 Grafana 가 쓸 AWS 읽기 역할을 만든다 (main-aws.tf)
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}