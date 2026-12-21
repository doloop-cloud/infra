# 지금 apply 하는 주체 (CI 의 apply 관리 ID)
# → 이 주체에게 클러스터 관리자 권한을 줘서 bootstrap-argocd 가 Argo CD 를 설치할 수 있게 한다
data "azurerm_client_config" "current" {}

# shared 스택이 만든 ACR (doloopdracr, doloop-dr-rg-shared)
# → AKS kubelet 에 AcrPull 을 줄 범위
data "azurerm_container_registry" "shared" {
  name                = replace("${var.namespace}acr", "-", "")
  resource_group_name = "${var.namespace}-rg-shared"
}