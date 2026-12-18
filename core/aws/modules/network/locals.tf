# ------------------------------------------------------------
# 네트워크 설정값 모음
# - 값(CIDR, AZ 등)은 여기서만 바꾸고, main-*.tf 는 이 값을 읽어서 만든다
# - VPC 대역 172.16.0.0/16 : Azure(10.x)와 겹치지 않게 다른 사설 대역 사용
# ------------------------------------------------------------
locals {
  namespace = var.namespace

  # VPC: 전체 주소 범위 172.16.0.0 ~ 172.16.255.255 (65,536개)
  vpc = {
    name                 = "main"
    cidr_block           = "172.16.0.0/16"
    enable_dns_support   = true # VPC 안에서 DNS 조회 가능 (EKS 필수)
    enable_dns_hostnames = true # 인스턴스에 DNS 이름 부여 (EKS 필수)
  }

  # NAT Gateway: Regional 모드라 서브넷/EIP 지정 없이 이름만 있으면 된다
  natgw = {
    name = "main"
  }

  # Public 서브넷 (/24 = 256개, 사용 가능 251개) - ALB 가 들어가는 곳
  public_subnet = [
    {
      name                    = "public-2a"
      cidr_block              = "172.16.0.0/24"
      availability_zone       = "ap-northeast-2a"
      map_public_ip_on_launch = false # 공인 IP 자동 부여 안 함 (ALB 는 자체 IP 사용)
    },
    {
      name                    = "public-2c"
      cidr_block              = "172.16.1.0/24"
      availability_zone       = "ap-northeast-2c"
      map_public_ip_on_launch = false
    },
  ]

  # Private 서브넷 (/20 = 4,096개, 사용 가능 4,091개) - EKS 노드 · 파드
  # 파드마다 VPC IP 를 하나씩 쓰므로 크게 잡았다
  private_subnet = [
    {
      name                    = "private-2a"
      cidr_block              = "172.16.16.0/20" # 172.16.16.0 ~ 172.16.31.255
      availability_zone       = "ap-northeast-2a"
      map_public_ip_on_launch = false
    },
    {
      name                    = "private-2c"
      cidr_block              = "172.16.32.0/20" # 172.16.32.0 ~ 172.16.47.255
      availability_zone       = "ap-northeast-2c"
      map_public_ip_on_launch = false
    },
  ]

  # DB 서브넷 (/24) - RDS 용, 인터넷 경로 없음
  db_subnet = [
    {
      name                    = "db-2a"
      cidr_block              = "172.16.48.0/24"
      availability_zone       = "ap-northeast-2a"
      map_public_ip_on_launch = false
    },
    {
      name                    = "db-2c"
      cidr_block              = "172.16.49.0/24"
      availability_zone       = "ap-northeast-2c"
      map_public_ip_on_launch = false
    },
  ]
}