# 이 모듈이 동작하는 최소 조건. 다른 루트에서 가져다 써도 init 단계에서 조건을 검사한다
terraform {
  required_version = ">= 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}
