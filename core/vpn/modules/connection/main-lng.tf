#
# Local Network Gateway
#

# AWS 가 생성한 터널별 공인 IP 와 BGP 정보를 Azure 에 등록한다
# VPN Connection 2개에서 제공하는 총 4개의 터널에 각각 LNG 를 생성한다
resource "azurerm_local_network_gateway" "this" {
  for_each = local.tunnel_mapping

  name                = "${local.namespace}-lng-aws-${each.key}"
  resource_group_name = local.resource_group_name
  location            = local.location

  # IPsec 터널 연결에는 AWS Tunnel Outside IP 를 사용한다
  gateway_address = local.tunnels[each.key].public_ip

  # AWS VGW 의 ASN 과 터널 내부 BGP Peer IP 를 등록한다
  bgp_settings {
    asn                 = local.aws_asn
    bgp_peering_address = local.tunnels[each.key].aws_bgp_ip
  }

  # AWS 가 할당한 터널 내부 주소가 설계한 BGP 주소와 일치하는지 확인한다
  lifecycle {
    precondition {
      condition = (
        local.tunnels[each.key].aws_bgp_ip == cidrhost(each.value.cidr, 1) &&
        local.tunnels[each.key].azure_bgp_ip == cidrhost(each.value.cidr, 2)
      )

      error_message = "${each.key} 터널의 AWS 및 Azure BGP IP 가 설정한 CIDR 과 일치하지 않습니다."
    }
  }

  tags = local.tags
}