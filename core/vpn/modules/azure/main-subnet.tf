#
# GatewaySubnet
#

# 기존 VNet 내부에 Azure VPN Gateway 전용 서브넷을 생성한다
# Azure 에서 요구하는 예약 이름인 GatewaySubnet 을 사용한다
resource "azurerm_subnet" "gateway" {
  name                 = local.azure_vpn.subnet_name
  resource_group_name  = local.resource_group_name
  virtual_network_name = local.vnet_name
  address_prefixes     = [local.azure_vpn.subnet_cidr]
}