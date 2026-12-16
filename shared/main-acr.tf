resource "azurerm_resource_group" "this" {
  name     = "${local.namespace}-rg-shared"
  location = local.azure_location
  tags     = local.tags
}

# ACR (한국): 저장소(petclinic-web · petclinic-was)는 첫 push 때 자동으로 생긴다
# 이미지 push(AcrPush) · AKS pull(AcrPull) 권한은 bootstrap 이 로컬에서 할당한다 (CI 는 역할 할당 불가)
resource "azurerm_container_registry" "this" {
  name                = local.acr_name
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location
  sku                 = "Standard"

  # 관리자 계정 대신 관리 ID(AcrPush · AcrPull)로만 접근한다
  admin_enabled = false

  tags = local.tags
}
