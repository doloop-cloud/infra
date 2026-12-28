locals {
  #
  # 프로젝트 공통 설정
  #
  org     = "doloop"
  project = "dr"

  # 기존 Azure, AWS 리소스와 동일한 이름 접두어 사용
  namespace = "${local.org}-${local.project}"

  # Azure 주 운영 환경과 AWS DR 환경 모두 서울 리전 사용
  azure_location = "koreacentral"
  aws_region     = "ap-northeast-2"

  # VPN 스택에서 생성한 리소스를 구분하기 위한 공통 태그
  tags = {
    Organization = local.org
    Project      = local.project
    ManagedBy    = "Terraform"
    Stack        = "core/vpn"
  }

  #
  # Azure VPN Gateway
  #
  azure_vpn = {
    # 기존 VNet(10.0.0.0/16) 내부에 VPN Gateway 전용 서브넷 생성
    # Azure VPN Gateway 전용 서브넷은 GatewaySubnet 이름을 사용해야 한다
    subnet_name = "GatewaySubnet"
    subnet_cidr = "10.0.5.0/27"

    sku        = "VpnGw1AZ"
    vpn_type   = "RouteBased"
    generation = "Generation1"

    # AWS VPN 터널별로 서로 다른 APIPA 주소를 사용하기 위해 Active-Active 구성
    active_active = true
    bgp_enabled   = true

    # AWS Virtual Private Gateway ASN 과 구분
    asn = 65000
  }

  #
  # AWS Site-to-Site VPN
  #
  aws_vpn = {
    # Virtual Private Gateway 의 기본 ASN 사용
    asn = 64512

    # Azure 와 BGP 로 경로를 교환하므로 정적 라우팅은 사용하지 않는다
    static_routes_only = false

    # Azure VPN Connection 과 동일하게 IKEv2 사용
    ike_versions = ["ikev2"]
  }

  #
  # VPN 터널 내부 BGP 주소 대역
  #
  # Azure VPN Gateway 인스턴스마다 AWS VPN Connection 을 하나씩 연결한다
  # 각 Connection 은 2개의 터널을 제공하며 터널마다 고유한 /30 대역을 사용한다
  # 각 대역의 첫 번째 사용 가능한 IP 는 AWS, 두 번째 IP 는 Azure 가 사용한다
  tunnel_inside_cidrs = {
    # Azure VPN Gateway Instance 0
    "01" = [
      "169.254.21.0/30",
      "169.254.22.0/30",
    ]

    # Azure VPN Gateway Instance 1
    "02" = [
      "169.254.21.4/30",
      "169.254.22.4/30",
    ]
  }

  #
  # Azure MySQL Private DNS
  #

  # 기존 core/azure 에서 생성한 MySQL 서버와 Private DNS Zone 을 조회한다
  mysql_dns = {
    server_name = "${local.namespace}-mysql-main"
    zone_name   = "${local.namespace}.private.mysql.database.azure.com"

    # RDS 가 복제 원본으로 사용하는 Azure MySQL 공식 엔드포인트
    fqdn = "${local.namespace}-mysql-main.mysql.database.azure.com"

    # 잘못된 사설 IP 가 Route 53 에 등록되지 않도록 조회 결과를 검증한다
    subnet_cidr = "10.0.4.0/24"
  }
}