locals {
  namespace = var.namespace

  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags

  vnet_name = var.vnet_name
  azure_vpn = var.azure_vpn

  #
  # Public IP
  #

  # Active-Active 는 Gateway 인스턴스마다 Public IP 가 필요하다
  # Active-Standby 로 변경할 경우 첫 번째 Public IP 만 사용한다
  gateway_instances = local.azure_vpn.active_active ? toset(["01", "02"]) : toset(["01"])

  public_ip = {
    sku               = "Standard"
    allocation_method = "Static"
    zones             = ["1", "2", "3"]
  }

  #
  # BGP
  #

  # AWS 터널 내부 /30 대역에서 첫 번째 IP 는 AWS, 두 번째 IP 는 Azure 가 사용한다
  # 인스턴스별 Azure BGP APIPA 주소를 계산하여 VPN Gateway 에 할당한다
  apipa_addresses = {
    for key, cidrs in var.tunnel_inside_cidrs :
    key => [
      for cidr in cidrs : cidrhost(cidr, 2)
    ]
  }
}