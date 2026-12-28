#
# MySQL NSG
#

# Azure MySQL 위임 서브넷에 연결하여 AWS VPC 와의 통신을 제한한다
resource "azurerm_network_security_group" "mysql" {
  name                = local.mysql_nsg.name
  resource_group_name = local.resource_group_name
  location            = local.location
  tags                = local.tags

  #
  # Inbound
  #

  # 평상시 AWS RDS 가 Azure MySQL 에 접속하여 Binlog 를 가져온다
  dynamic "security_rule" {
    for_each = local.aws_replication.failback_enabled ? [] : [1]

    content {
      name      = "Allow-MySQL-From-AWS-RDS"
      priority  = 100
      direction = "Inbound"
      access    = "Allow"
      protocol  = "Tcp"

      source_port_range            = "*"
      destination_port_range       = local.mysql_nsg.port
      source_address_prefixes      = local.aws_replication.db_subnet_cidrs
      destination_address_prefixes = local.subnet.mysql.address_prefixes
    }
  }

  # 허용된 RDS 복제 통신을 제외한 AWS VPC 의 접근을 차단한다
  security_rule {
    name      = "Deny-Other-From-AWS"
    priority  = 110
    direction = "Inbound"
    access    = "Deny"
    protocol  = "*"

    source_port_range            = "*"
    destination_port_range       = "*"
    source_address_prefix        = local.aws_replication.vpc_cidr
    destination_address_prefixes = local.subnet.mysql.address_prefixes
  }

  #
  # Outbound
  #

  # Failback 시 Azure MySQL 이 AWS RDS 에 접속하여 Binlog 를 가져온다
  dynamic "security_rule" {
    for_each = local.aws_replication.failback_enabled ? [1] : []

    content {
      name      = "Allow-MySQL-To-AWS-RDS"
      priority  = 100
      direction = "Outbound"
      access    = "Allow"
      protocol  = "Tcp"

      source_port_range            = "*"
      destination_port_range       = local.mysql_nsg.port
      source_address_prefixes      = local.subnet.mysql.address_prefixes
      destination_address_prefixes = local.aws_replication.db_subnet_cidrs
    }
  }

  # Failback 복제 통신을 제외한 AWS VPC 로의 접근을 차단한다
  security_rule {
    name      = "Deny-Other-To-AWS"
    priority  = 110
    direction = "Outbound"
    access    = "Deny"
    protocol  = "*"

    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefixes    = local.subnet.mysql.address_prefixes
    destination_address_prefix = local.aws_replication.vpc_cidr
  }
}

# 기존 Azure MySQL 위임 서브넷에 NSG 를 연결한다
resource "azurerm_subnet_network_security_group_association" "mysql" {
  subnet_id                 = azurerm_subnet.mysql.id
  network_security_group_id = azurerm_network_security_group.mysql.id
}