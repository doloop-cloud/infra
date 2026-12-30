#
# Azure
#

# 기존 Azure Core 에서 생성한 Resource Group 을 조회한다
# VPN Gateway, Public IP, Local Network Gateway 등을 동일한 RG 에 생성한다
data "azurerm_resource_group" "core" {
  name = "${local.namespace}-rg-core"
}

# 기존 VNet 내부에 VPN Gateway 전용 GatewaySubnet 을 생성하기 위해 조회한다
data "azurerm_virtual_network" "main" {
  name                = "${local.namespace}-vnet-main"
  resource_group_name = data.azurerm_resource_group.core.name
}

# Azure MySQL 에 할당된 사설 IP 를 기존 Private DNS A 레코드에서 조회한다
# IP 변경 시 Terraform 재실행으로 Route 53 에 변경 사항을 반영한다
data "azurerm_private_dns_a_record" "mysql" {
  name                = local.mysql_dns.server_name
  zone_name           = local.mysql_dns.zone_name
  resource_group_name = data.azurerm_resource_group.core.name

  lifecycle {
    # 현재 MySQL 은 HA 미적용 단일 서버이므로 사설 IP 1개만 허용한다
    postcondition {
      condition     = length(self.records) == 1
      error_message = "Azure MySQL Private DNS A 레코드의 IP 주소가 1개인지 확인하세요."
    }

    # 조회한 IP 가 기존 MySQL 서브넷에 포함되는지 확인한다
    postcondition {
      condition = alltrue([
        for ip in self.records :
        try(
          cidrhost("${ip}/${split("/", local.mysql_dns.subnet_cidr)[1]}", 0) ==
          cidrhost(local.mysql_dns.subnet_cidr, 0),
          false
        )
      ])

      error_message = "Azure MySQL 사설 IP 가 ${local.mysql_dns.subnet_cidr} 대역에 포함되지 않습니다."
    }
  }
}

# CronJob 에 이 Zone 하나만 읽을 권한을 주기 위해 조회한다
data "azurerm_private_dns_zone" "mysql" {
  name                = local.mysql_dns.zone_name
  resource_group_name = data.azurerm_resource_group.core.name
}

#
# AWS
#

# 기존 AWS Core 에서 생성한 VPC 를 조회한다
# Virtual Private Gateway(VGW) 를 해당 VPC 에 연결한다
data "aws_vpc" "main" {
  filter {
    name   = "tag:Name"
    values = ["${local.namespace}-vpc-main"]
  }
}

# RDS 가 사용하는 DB 전용 Route Table 을 조회한다
# Route Propagation 을 활성화하여 Azure 네트워크 경로를 전파한다
data "aws_route_table" "db" {
  vpc_id = data.aws_vpc.main.id

  filter {
    name   = "tag:Name"
    values = ["${local.namespace}-rtb-db"]
  }
}

# EKS 노드와 파드가 사용하는 private Route Table 을 조회한다
# 두 클라우드의 Grafana 가 서로의 Prometheus 를 읽을 수 있게 Azure 네트워크 경로를 전파한다
data "aws_route_table" "private" {
  vpc_id = data.aws_vpc.main.id

  filter {
    name   = "tag:Name"
    values = ["${local.namespace}-rtb-private"]
  }
}

# 파드 토큰을 발급하는 주소(OIDC)를 읽기 위해 조회한다
data "aws_eks_cluster" "main" {
  name = "${local.namespace}-eks-main"
}
