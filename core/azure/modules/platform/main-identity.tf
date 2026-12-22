# ------------------------------------------------------------
# 역할 할당
# 자체 VNet 을 쓰는 AKS Automatic 은 사용자 할당 관리 ID 가 필수다
# → 새로 만들지 않고 CI apply ID 를 쓴다 (datasources.tf)
# ------------------------------------------------------------

# ① kubelet ID → ACR: AcrPull
#   노드가 ACR(doloopdracr) 에서 이미지를 받는다
resource "azurerm_role_assignment" "kubelet_acr_pull" {
  scope                = data.azurerm_container_registry.shared.id
  role_definition_name = "AcrPull"
  principal_id         = azapi_resource.aks.output.properties.identityProfile.kubeletidentity.objectId
  principal_type       = "ServicePrincipal"
}

# ② apply ID → 클러스터: AKS RBAC Cluster Admin
#   bootstrap-argocd 가 같은 ID 로 kubelogin 해서 Argo CD 를 설치한다
#   (EKS 의 access entry + AmazonEKSClusterAdminPolicy 와 같은 역할)
#   "지금 실행 중인 ID" 가 아니라 apply ID 를 이름으로 집는다
#   → PR plan 은 plan ID 로 돌아서, 실행 중인 ID 를 쓰면 할당을 교체하는 것처럼 보인다
resource "azurerm_role_assignment" "apply_cluster_admin" {
  scope                = azapi_resource.aks.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = data.azurerm_user_assigned_identity.apply.principal_id
  principal_type       = "ServicePrincipal"
}