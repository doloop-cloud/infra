# 서브넷 5개
# appgw · user          : 일반 서브넷
# system                : 일반 서브넷 + AKS 가 붙이는 위임 (코드에도 적어 둔다)
# apiserver · mysql     : 서비스 위임 서브넷
# azurerm_subnet 에는 tags 인자가 없다

# ===== 일반 서브넷 =====
resource "azurerm_subnet" "appgw" {
  name                 = "${local.namespace}-snet-appgw"
  resource_group_name  = local.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = local.subnet.appgw.address_prefixes
}

resource "azurerm_subnet" "system" {
  name                 = "${local.namespace}-snet-system"
  resource_group_name  = local.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = local.subnet.system.address_prefixes

  delegation {
    name = local.subnet.system.delegation.name

    service_delegation {
      name    = local.subnet.system.delegation.service
      actions = local.subnet.system.delegation.actions
    }
  }
}

resource "azurerm_subnet" "user" {
  name                 = "${local.namespace}-snet-user"
  resource_group_name  = local.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = local.subnet.user.address_prefixes
}

# ===== 위임 서브넷 =====
# AKS API 서버 전용: API 서버 파드 · 내부 로드밸런서가 들어간다
resource "azurerm_subnet" "apiserver" {
  name                 = "${local.namespace}-snet-apiserver"
  resource_group_name  = local.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = local.subnet.apiserver.address_prefixes

  delegation {
    name = local.subnet.apiserver.delegation.name

    service_delegation {
      name    = local.subnet.apiserver.delegation.service
      actions = local.subnet.apiserver.delegation.actions
    }
  }
}

# MySQL Flexible Server 전용
resource "azurerm_subnet" "mysql" {
  name                 = "${local.namespace}-snet-mysql"
  resource_group_name  = local.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = local.subnet.mysql.address_prefixes

  delegation {
    name = local.subnet.mysql.delegation.name

    service_delegation {
      name    = local.subnet.mysql.delegation.service
      actions = local.subnet.mysql.delegation.actions
    }
  }
}