#
# Customer Gateway
#

# Azure VPN Gateway 의 각 Public IP 를 AWS 측 VPN 연결 대상으로 등록한다
# Active-Active 구성에서는 Azure 인스턴스별로 Customer Gateway 가 필요하다
resource "aws_customer_gateway" "this" {
  for_each = local.gateway_instances

  type       = "ipsec.1"
  ip_address = local.azure_public_ips[each.key]
  bgp_asn    = local.azure_asn

  tags = {
    Name = "${local.namespace}-cgw-azure-${each.key}"
  }
}