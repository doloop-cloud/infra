# 지금 Terraform 을 실행하는 주체 (PR plan 은 plan ID, 배포는 apply ID)
# → Key Vault 의 tenant_id 를 얻는 데만 쓴다 (main-keyvault.tf)
#   실행하는 ID 마다 object_id 가 달라서 권한 대상으로는 쓰지 않는다
data "azurerm_client_config" "current" {}

# shared 스택이 만든 ACR (doloopdracr, doloop-dr-rg-shared)
# → AKS kubelet 에 AcrPull 을 줄 범위
data "azurerm_container_registry" "shared" {
  name                = replace("${var.namespace}acr", "-", "")
  resource_group_name = "${var.namespace}-rg-shared"
}

# bootstrap 이 만든 CI apply ID (kdt-github-action)
# → AKS 클러스터 ID 로 그대로 쓴다. 구독 Contributor 라 VNet 권한을 따로 줄 필요가 없다
# → 클러스터 관리자 권한을 받는 대상이다 (main-identity.tf ②)
data "azurerm_user_assigned_identity" "apply" {
  name                = "kdt-github-action"
  resource_group_name = "${var.namespace}-rg-bootstrap"
}

# AKS 가 파드 토큰을 발급하는 주소 (External Secrets 워크로드 ID 가 믿을 발급자)
# main-aks.tf 의 response_export_values 에 넣지 않고 따로 조회한다
# → 거기를 바꾸면 Terraform 이 AKS 전체를 다시 업데이트하고(20~30분), kubelet 의 AcrPull 도 지웠다가 다시 만든다
data "azapi_resource" "aks_oidc" {
  type                   = azapi_resource.aks.type
  resource_id            = azapi_resource.aks.id
  response_export_values = ["properties.oidcIssuerProfile.issuerURL"]
}
