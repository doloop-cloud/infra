# 리소스 그룹 1개 : Vnet, Subnet, NSG, Application Gateway, DB 리소스를 담는다.

resource "resource_group" "core" {
  name     = "${local.namespace}-rg"
  location = local.location
  tags     = local.tags
}