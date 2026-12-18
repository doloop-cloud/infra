# VNet (CI/CD 로 만들어지는지 확인용. 서브넷 · NAT 는 다음 단계에서 모듈에 추가한다)

# Azure 리소스는 반드시 리소스 그룹 안에 있어야 한다. 네트워크용 리소스 그룹을 루트에서 만들고 모듈에 넘긴다
resource "azurerm_resource_group" "network" {
  name     = "${local.namespace}-rg-network"
  location = local.azure_location
  tags     = local.tags
}

module "network" {
  source = "./modules/network"

  namespace           = local.namespace
  resource_group_name = azurerm_resource_group.network.name
  location            = azurerm_resource_group.network.location
  tags                = local.tags
}
