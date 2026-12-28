#
# Site-to-Site VPN Connection
#

# Azure Gateway 인스턴스마다 VPN Connection 을 하나씩 생성한다
# AWS 는 VPN Connection 하나당 2개의 IPsec 터널을 제공한다
resource "aws_vpn_connection" "this" {
  for_each = local.gateway_instances

  type                = "ipsec.1"
  vpn_gateway_id      = aws_vpn_gateway.this.id
  customer_gateway_id = aws_customer_gateway.this[each.key].id

  # false 로 설정하면 BGP 를 이용하여 Azure 와 경로를 교환한다
  static_routes_only = local.aws_vpn.static_routes_only

  #
  # Tunnel 1
  #

  tunnel1_inside_cidr        = local.tunnel_inside_cidrs[each.key][0]
  tunnel1_ike_versions       = local.aws_vpn.ike_versions
  tunnel1_startup_action     = local.tunnel.startup_action
  tunnel1_dpd_timeout_action = local.tunnel.dpd_timeout_action

  #
  # Tunnel 2
  #

  tunnel2_inside_cidr        = local.tunnel_inside_cidrs[each.key][1]
  tunnel2_ike_versions       = local.aws_vpn.ike_versions
  tunnel2_startup_action     = local.tunnel.startup_action
  tunnel2_dpd_timeout_action = local.tunnel.dpd_timeout_action

  # PSK 는 AWS 가 터널별로 자동 생성한다
  # 생성된 PSK 는 Azure VPN Connection 에 전달한다

  tags = {
    Name = "${local.namespace}-vpn-azure-${each.key}"
  }
}