# 지금 apply 하는 주체 (CI 의 apply 관리 ID)
# → 이 주체에게 클러스터 관리자 권한을 줘서 bootstrap-argocd 가 Argo CD 를 설치할 수 있게 한다
# → Key Vault 의 tenant_id 에도 쓴다 (main-keyvault.tf)
data "azurerm_client_config" "current" {}

# shared 스택이 만든 ACR (doloopdracr, doloop-dr-rg-shared)
# → AKS kubelet 에 AcrPull 을 줄 범위
data "azurerm_container_registry" "shared" {
  name                = replace("${var.namespace}acr", "-", "")
  resource_group_name = "${var.namespace}-rg-shared"
}

# bootstrap 이 만든 CI apply ID (kdt-github-action)
# → AKS 클러스터 ID 로 그대로 쓴다. 구독 Contributor 라 VNet 권한을 따로 줄 필요가 없다
data "azurerm_user_assigned_identity" "apply" {
  name                = "kdt-github-action"
  resource_group_name = "${var.namespace}-rg-bootstrap"
}