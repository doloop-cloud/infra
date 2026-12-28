#
# Azure VPN Gateway
#

# AWS Site-to-Site VPN 과 연결할 RouteBased VPN Gateway
# Active-Active 구성으로 각 인스턴스에 AWS VPN Connection 을 연결한다
resource "azurerm_virtual_network_gateway" "this" {
  name                = "${local.namespace}-vgw-main"
  resource_group_name = local.resource_group_name
  location            = local.location

  type       = "Vpn"
  vpn_type   = local.azure_vpn.vpn_type
  sku        = local.azure_vpn.sku
  generation = local.azure_vpn.generation

  active_active = local.azure_vpn.active_active
  bgp_enabled   = local.azure_vpn.bgp_enabled

  #
  # Gateway IP 설정
  #

  # Gateway 인스턴스마다 Public IP 를 연결하고 GatewaySubnet 을 공유한다
  dynamic "ip_configuration" {
    for_each = local.gateway_instances

    content {
      name                          = "vpn-${ip_configuration.key}"
      public_ip_address_id          = azurerm_public_ip.this[ip_configuration.key].id
      private_ip_address_allocation = "Dynamic"
      subnet_id                     = azurerm_subnet.gateway.id
    }
  }

  #
  # BGP 설정
  #

  # BGP 를 사용하는 경우에만 ASN 과 APIPA 주소를 구성한다
  dynamic "bgp_settings" {
    for_each = local.azure_vpn.bgp_enabled ? [1] : []

    content {
      asn = local.azure_vpn.asn

      # 각 Gateway 인스턴스에 해당하는 AWS 터널의 Azure 측 BGP 주소를 할당한다
      dynamic "peering_addresses" {
        for_each = local.gateway_instances

        content {
          ip_configuration_name = "vpn-${peering_addresses.key}"
          apipa_addresses       = local.apipa_addresses[peering_addresses.key]
        }
      }
    }
  }

  tags = local.tags
}