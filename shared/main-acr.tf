resource "azurerm_resource_group" "this" {
  name     = "${local.namespace}-rg-shared"
  location = local.azure_location
  tags     = local.tags
}

# ACR (한국): 저장소(petclinic-web · petclinic-was)는 첫 push 때 자동으로 생긴다
# AKS kubelet 의 AcrPull 은 core/azure 에서 준다
resource "azurerm_container_registry" "this" {
  name                = local.acr_name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  sku                 = "Standard"

  # 관리자 계정 대신 관리 ID(AcrPush · AcrPull)로만 접근한다
  admin_enabled = false

  tags = local.tags
}

# app 빌드 워크플로(release 관리 ID)가 이미지를 push 한다
# 역할 할당이라 구독 Owner(또는 User Access Administrator)가 필요하다
resource "azurerm_role_assignment" "release_acr_push" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPush"
  principal_id         = data.azurerm_user_assigned_identity.release.principal_id
  principal_type       = "ServicePrincipal"
}
