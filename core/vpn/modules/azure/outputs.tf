#
# Azure VPN Gateway
#

# Azure VPN Connection 생성 시 사용할 Gateway 정보
output "gateway" {
  value = {
    id   = azurerm_virtual_network_gateway.this.id
    name = azurerm_virtual_network_gateway.this.name
  }
}

#
# Public IP
#

# AWS Customer Gateway 에 전달할 Azure 공인 IP
# 인스턴스별 연결 관계를 유지하기 위해 01, 02 키를 사용한다
output "public_ips" {
  value = {
    for key, pip in azurerm_public_ip.this :
    key => pip.ip_address
  }
}

#
# GatewaySubnet
#

# VPN 전용 서브넷 정보
output "gateway_subnet" {
  value = {
    id               = azurerm_subnet.gateway.id
    name             = azurerm_subnet.gateway.name
    address_prefixes = azurerm_subnet.gateway.address_prefixes
  }
}

#
# BGP
#

# Azure VPN Connection 의 Custom BGP Address 설정에 사용한다
output "apipa_addresses" {
  value = local.azure_vpn.bgp_enabled ? local.apipa_addresses : {}
}