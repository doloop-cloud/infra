locals {
  namespace = var.namespace

  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  gateway_id      = var.gateway_id
  aws_asn         = var.aws_asn
  apipa_addresses = var.apipa_addresses

  tunnels     = var.tunnels
  tunnel_psks = var.tunnel_psks

  #
  # VPN Connection
  #

  # AWS VPN Connection 과 동일하게 IKEv2 를 사용한다
  connection = {
    type                = "IPsec"
    connection_protocol = "IKEv2"
    bgp_enabled         = true
  }

  #
  # Tunnel Mapping
  #

  # VPN Connection 2개에 포함된 터널 4개를 각각의 연결 단위로 변환한다
  # AWS 리소스 생성 전에도 for_each 키가 확정되도록 CIDR 설정을 기준으로 사용한다
  tunnel_mapping = merge([
    for key, cidrs in var.tunnel_inside_cidrs : {
      for index, cidr in cidrs :
      "${key}-${index + 1}" => {
        cidr = cidr

        # Instance 0 은 Primary, Instance 1 은 Secondary BGP 주소를 사용한다
        # 사용하지 않는 인스턴스에는 해당 인스턴스의 첫 번째 APIPA 를 지정한다
        primary_bgp_ip   = key == "01" ? local.apipa_addresses["01"][index] : local.apipa_addresses["01"][0]
        secondary_bgp_ip = key == "02" ? local.apipa_addresses["02"][index] : local.apipa_addresses["02"][0]
      }
    }
  ]...)
}