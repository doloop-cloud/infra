#
# Azure VPN Connection
#

# Azure VPN Gateway 와 AWS 터널별 Local Network Gateway 를 연결한다
# 각 연결은 AWS 에서 생성한 해당 터널의 PSK 를 사용한다
resource "azurerm_virtual_network_gateway_connection" "this" {
  for_each = local.tunnel_mapping

  name                = "${local.namespace}-conn-aws-${each.key}"
  resource_group_name = local.resource_group_name
  location            = local.location

  type                = local.connection.type
  connection_protocol = local.connection.connection_protocol
  bgp_enabled         = local.connection.bgp_enabled

  # Azure VPN Gateway 와 동일한 터널 키를 가진 LNG 를 연결한다
  virtual_network_gateway_id = local.gateway_id
  local_network_gateway_id   = azurerm_local_network_gateway.this[each.key].id

  # AWS 가 자동 생성한 터널별 PSK 를 전달한다
  shared_key = local.tunnel_psks[each.key]

  # AWS 터널이 연결되는 Azure Gateway 인스턴스에 맞춰 BGP 주소를 지정한다
  custom_bgp_addresses {
    primary   = each.value.primary_bgp_ip
    secondary = each.value.secondary_bgp_ip
  }

  tags = local.tags
}