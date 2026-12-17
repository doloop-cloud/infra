terraform {
  required_version = ">= 1.17.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"                      # azurerm은 5.x를 사용한다. 5.0이 2026년 7월에 정식 출시된 뒤 5.12.0까지 꾸준히 업데이트되어 충분히
                                              # 안정화된 최신 메이저 버전이다. 4.x에서 사용 중단 예정이던 인자와 리소스가 5.0에서 정리되었기 때문에,
                                              # 처음부터 5.x로 작성하면 나중에 바꿔야 할 코드를 쓰지 않게 되어 메이저 버전 마이그레이션 비용이 들지 않는다.
    }
  }

  backend "S3" {
    bucket       = "state-버킷-이름"
    key          = "azure/core/terraform.tfstate"  # 클라우드/스택별로 경로를 나눠 AWS state와 섞이지 않게 함
    region       = "ap-northeast-2"
    encrypt      = true                            # S3에 저장할 때 서버 측 암호화
    use_lockfile = true                            # DynamoDB 없이 S3 파일로 state 잠금
  }

  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "sttfcoregallerykdt4"
    container_name       = "tfstate"          # Blob을 위한 컨테이너 이름
    use_azuread_auth     = true               # Azure AD 인증을 사용하여 Terraform이 Azure Storage에 액세스하도록 설정(계정 키 대신)
  }
}

provider "azurerm" {
  features {}
# subscription_id = var.subscription_id       # 환경변수로 넣기 때문에 코드에 구독 ID를 명시할 필요 없음 or GithubActions에서 Secret로 넣기
}