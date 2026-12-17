# 리소스 그룹 1개 : Vnet, Subnet, NSG, Application Gateway, DB 리소스를 담는다.

resource "azurerm_resource_group" "this" {
  name     = "${local.namespace}-rg-core"
  location = local.azure_location
  tags     = local.tags
}