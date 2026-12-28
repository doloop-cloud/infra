terraform {
  required_providers {
    # Route 53 Private Hosted Zone 과 DNS 레코드를 관리한다
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}