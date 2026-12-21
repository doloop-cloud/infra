# ------------------------------------------------------------
# 클러스터 관리 ID + 역할 할당
# 자체 VNet 을 쓰는 AKS Automatic 은 사용자 할당 관리 ID 가 필수다
# ------------------------------------------------------------

# 클러스터가 VNet · 서브넷을 다룰 때 쓰는 ID
resource "azurerm_user_assigned_identity" "aks" {
  name                = "${local.namespace}-id-${local.identity.name}"
  resource_group_name = local.resource_group_name
  location            = local.location

  tags = local.tags
}

# ① 클러스터 ID → VNet: Network Contributor
#   서브넷에 노드 · API 서버를 넣고, 노드 자동 프로비저닝이 서브넷을 쓰는 데 필요하다
#   ⚠️ apply ID 가 할당할 수 있는 4개 역할에 없다 → 팀장에게 조건 추가를 먼저 요청해야 한다
resource "azurerm_role_assignment" "aks_network" {
  scope                = var.vnet_id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.aks.principal_id
  principal_type       = "ServicePrincipal"
}

# ② kubelet ID → ACR: AcrPull
#   노드가 ACR(doloopdracr) 에서 이미지를 받는다
resource "azurerm_role_assignment" "kubelet_acr_pull" {
  scope                = data.azurerm_container_registry.shared.id
  role_definition_name = "AcrPull"
  principal_id         = azapi_resource.aks.output.properties.identityProfile.kubeletidentity.objectId
  principal_type       = "ServicePrincipal"
}

# ③ apply ID → 클러스터: AKS RBAC Cluster Admin
#   bootstrap-argocd 가 같은 ID 로 kubelogin 해서 Argo CD 를 설치한다
#   (EKS 의 access entry + AmazonEKSClusterAdminPolicy 와 같은 역할)
resource "azurerm_role_assignment" "apply_cluster_admin" {
  scope                = azapi_resource.aks.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = data.azurerm_client_config.current.object_id
  principal_type       = "ServicePrincipal"
}