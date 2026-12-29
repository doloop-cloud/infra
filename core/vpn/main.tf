#
# Azure VPN Gateway
#

# 기존 Azure VNet 에 GatewaySubnet 과 Active-Active VPN Gateway 를 구성한다
module "azure" {
  source = "./modules/azure"

  namespace           = local.namespace
  resource_group_name = data.azurerm_resource_group.core.name
  location            = local.azure_location
  tags                = local.tags

  # 기존 Azure Core 에서 생성한 VNet 사용
  vnet_name = data.azurerm_virtual_network.main.name

  azure_vpn           = local.azure_vpn
  tunnel_inside_cidrs = local.tunnel_inside_cidrs
}

#
# AWS Site-to-Site VPN
#

# Azure VPN Gateway 의 Public IP 를 전달받아 AWS VPN 을 구성한다
module "aws" {
  source = "./modules/aws"

  namespace = local.namespace

  # 기존 AWS Core 에서 생성한 VPC 사용
  vpc_id = data.aws_vpc.main.id

  # RDS 와 EKS 가 사용하는 Route Table 에 VPN 경로 전파
  route_table_ids = {
    db      = data.aws_route_table.db.id
    private = data.aws_route_table.private.id
  }

  # Azure Gateway 인스턴스별 Public IP 를 Customer Gateway 에 등록한다
  azure_public_ips = module.azure.public_ips
  azure_asn        = local.azure_vpn.asn
  active_active    = local.azure_vpn.active_active

  aws_vpn             = local.aws_vpn
  tunnel_inside_cidrs = local.tunnel_inside_cidrs
}

#
# Azure - AWS VPN Connection
#

# AWS 에서 생성한 터널 정보를 Azure Local Network Gateway 에 등록하고
# 터널별 PSK 와 BGP 주소를 사용하여 IPsec VPN 연결을 구성한다
module "connection" {
  source = "./modules/connection"

  namespace           = local.namespace
  resource_group_name = data.azurerm_resource_group.core.name
  location            = local.azure_location
  tags                = local.tags

  # Azure VPN Gateway 정보
  gateway_id      = module.azure.gateway.id
  apipa_addresses = module.azure.apipa_addresses

  # AWS VPN Gateway 및 터널 정보
  aws_asn     = local.aws_vpn.asn
  tunnels     = module.aws.tunnels
  tunnel_psks = module.aws.tunnel_psks

  # AWS 가 할당한 BGP 주소 검증에 사용한다
  tunnel_inside_cidrs = local.tunnel_inside_cidrs

}

#
# Azure MySQL Private DNS
#

# Azure MySQL 의 사설 IP 를 기존 AWS VPC 내부에서 조회할 수 있도록 구성한다
# DNS 조회는 AWS 내부에서 처리하고 실제 DB 통신은 VPN 을 통해 전달한다
module "dns" {
  source = "./modules/dns"

  namespace = local.namespace
  vpc_id    = data.aws_vpc.main.id

  mysql_dns = {
    fqdn    = local.mysql_dns.fqdn
    records = data.azurerm_private_dns_a_record.mysql.records
    ttl     = data.azurerm_private_dns_a_record.mysql.ttl
  }
}