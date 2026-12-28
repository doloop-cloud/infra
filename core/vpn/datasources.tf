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