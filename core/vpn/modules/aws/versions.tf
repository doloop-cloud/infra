terraform {
  required_version = ">= 1.17.0"

  # AWS Site-to-Site VPN 리소스 관리에 사용하는 Provider
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}