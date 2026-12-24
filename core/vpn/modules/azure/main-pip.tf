#
# VPN Gateway Public IP
#

# Active-Active 구성에서 각 Gateway 인스턴스가 독립적인 공인 IP 를 사용한다
# 생성된 공인 IP 는 AWS Customer Gateway 에 전달한다
resource "azurerm_public_ip" "this" {
  for_each = local.gateway_instances

  name                = "${local.namespace}-pip-vpn-${each.key}"
  resource_group_name = local.resource_group_name
  location            = local.location

  # VpnGw1AZ 의 영역 중복 구성을 위해 Standard / Static Public IP 사용
  sku               = local.public_ip.sku
  allocation_method = local.public_ip.allocation_method
  zones             = local.public_ip.zones

  tags = local.tags
}