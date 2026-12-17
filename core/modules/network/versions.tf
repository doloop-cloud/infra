# 이 모듈이 정상적으로 동작하려면 필요한 최소 조건을 선언한다. 모듈은 다른 루트(ex.다른 프로젝트나 dev 전용 루트)에서도 가져다 쓸 수 있어서,
# 혼자 필요한 조건을 밝혀둬야 한다. 이 모듈이 어떤 provider를 쓰는지 알려 주고, 몇 버전 이상에서 동작하는지 알려 주고, 조건이 맞지 않으면
# init 단계에서 바로 막아 준다. 이로써 오류 원인을 쉽게 찾을 수 있다.

terraform {
    required_version = ">= 1.17.0"

    required_providers {
        azurerm = {
            source = "hashicorp/azurerm"
            version = "~> 5.0"
        }
    }
}