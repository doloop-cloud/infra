terraform {
  required_version = ">= 1.17.0"

  # Route 53 Private Hosted Zone 과 DNS 레코드를 관리한다
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}