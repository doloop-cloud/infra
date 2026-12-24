terraform {
  required_version = ">= 1.17.0"

  required_providers {
    # Key Vault 시크릿을 Azure 관리 API(ARM)로 넣는다. plan ID(Reader)로 plan 이 되고 값이 보이지 않는다 (mysql 모듈과 같은 방식)
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.0"
    }
    # RDS 쪽이 쓸 같은 비밀번호를 AWS Secrets Manager 에도 넣는다
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}
