terraform {
  required_version = ">= 1.17.0"
  #버전을 1.17.0 이상으로 한다.

  required_providers {
    aws = {
      source = "hashicorp/aws" #AWS 공식 도구

      version = "~> 6.0" #6.x 버전만 사용한다
    }
  }
}