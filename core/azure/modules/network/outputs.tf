# 모듈 출력 → 루트 output "network" 로 나간다

# VNet 정보: ID, 이름, 대역

# ===== VNet =====
# 출력 예시) module.network.vnet.id
output "vnet" {
  value = {
    id            = azurerm_virtual_network.this.id
    name          = azurerm_virtual_network.this.name
    address_space = azurerm_virtual_network.this.address_space
  }
}

# ===== 서브넷 =====
# 출력 예시) module.network.appgw_subnet.id
# Application Gateway 전용
output "appgw_subnet" {
  value = {
    id               = azurerm_subnet.appgw.id
    name             = azurerm_subnet.appgw.name
    address_prefixes = azurerm_subnet.appgw.address_prefixes
  }
}

# AKS 시스템 노드
output "system_subnet" {
  value = {
    id               = azurerm_subnet.system.id
    name             = azurerm_subnet.system.name
    address_prefixes = azurerm_subnet.system.address_prefixes
  }
}

# AKS 사용자 노드
output "user_subnet" {
  value = {
    id               = azurerm_subnet.user.id
    name             = azurerm_subnet.user.name
    address_prefixes = azurerm_subnet.user.address_prefixes
  }
}

# AKS API 서버 (위임)
output "apiserver_subnet" {
  value = {
    id               = azurerm_subnet.apiserver.id
    name             = azurerm_subnet.apiserver.name
    address_prefixes = azurerm_subnet.apiserver.address_prefixes
  }
}

# MySQL Flexible Server (위임)
output "mysql_subnet" {
  value = {
    id               = azurerm_subnet.mysql.id
    name             = azurerm_subnet.mysql.name
    address_prefixes = azurerm_subnet.mysql.address_prefixes
  }
}