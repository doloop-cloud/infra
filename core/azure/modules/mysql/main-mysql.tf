# ------------------------------------------------------------
# MySQL Flexible Server (Active DB)
# - network 모듈의 위임 서브넷(10.0.4.0/24)에 넣어 사설 IP 로만 접속한다 (VNet 통합)
# - 서버 주소(fqdn)는 아래 Private DNS Zone 이 사설 IP 로 바꿔 준다
# ------------------------------------------------------------
resource "azurerm_mysql_flexible_server" "this" {
  name                = "${local.namespace}-mysql-${local.mysql.name}" # doloop-dr-mysql-main
  resource_group_name = local.resource_group_name
  location            = local.location

  version  = local.mysql.version
  sku_name = local.mysql.sku_name

  administrator_login = local.mysql.admin_login
  # _wo = write-only. Azure 에 전달만 하고 state 에는 저장하지 않는다
  # state 에 값이 없어 변경을 감지할 수 없으므로, _wo_version 숫자가 바뀔 때만 새 비밀번호를 보낸다
  administrator_password_wo         = ephemeral.random_password.admin.result
  administrator_password_wo_version = local.mysql.admin_password_version

  backup_retention_days        = local.mysql.backup_retention_days
  geo_redundant_backup_enabled = local.mysql.geo_redundant_backup_enabled

  # 위임 서브넷과 DNS Zone 은 함께 넣는다. 공개 접근은 Azure 가 자동으로 끈다 (둘 다 생성 후 변경하면 서버를 다시 만든다)
  delegated_subnet_id = local.mysql_subnet_id
  private_dns_zone_id = azurerm_private_dns_zone.this.id

  storage {
    size_gb = local.mysql.storage_size_gb
    # 용량이 부족해지면 Azure 가 디스크를 자동으로 늘린다
    auto_grow_enabled = true
  }

  tags = local.tags

  lifecycle {
    # Azure 가 고른 가용 영역이 다음 plan 에서 변경으로 잡히지 않게 한다
    ignore_changes = [zone]
    # 데이터가 든 서버라 실수로 지우거나 다시 만들지 못하게 막는다 (지우려면 이 줄을 먼저 빼고 apply)
    prevent_destroy = true
  }

  # DNS Zone 이 VNet 에 연결된 다음에 서버를 만든다
  depends_on = [azurerm_private_dns_zone_virtual_network_link.this]
}

resource "azurerm_mysql_flexible_database" "this" {
  name                = local.database.name
  resource_group_name = local.resource_group_name
  server_name         = azurerm_mysql_flexible_server.this.name

  charset   = local.database.charset
  collation = local.database.collation

  # 앱 데이터가 든 DB 라 실수로 지우지 못하게 막는다 (지우려면 이 블록을 먼저 빼고 apply)
  lifecycle {
    prevent_destroy = true
  }
}

# dev 전용 DB
resource "azurerm_mysql_flexible_database" "dev" {
  name                = local.database_dev.name
  resource_group_name = local.resource_group_name
  server_name         = azurerm_mysql_flexible_server.this.name

  charset   = local.database.charset
  collation = local.database.collation

  # 실수로 지우지 못하게 막는다 (지우려면 이 블록을 먼저 빼고 apply)
  lifecycle {
    prevent_destroy = true
  }
}

# MySQL 서버 파라미터(my.cnf 설정에 해당). locals 의 parameters 항목마다 하나씩 만든다
resource "azurerm_mysql_flexible_server_configuration" "this" {
  for_each = local.mysql.parameters

  name                = each.key
  value               = each.value
  resource_group_name = local.resource_group_name
  server_name         = azurerm_mysql_flexible_server.this.name
}

#
# Private DNS
#
# 서버 주소를 위임 서브넷 안의 사설 IP 로 바꿔 준다
resource "azurerm_private_dns_zone" "this" {
  name                = local.private_dns.zone_name
  resource_group_name = local.resource_group_name

  tags = local.tags
}

# DNS Zone 은 VNet 에 연결해야 그 VNet 안에서 조회된다 (AWS 에서는 이 이름이 풀리지 않는다)
resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  name                = "${local.namespace}-dnslink-${local.private_dns.name}"
  private_dns_zone_id = azurerm_private_dns_zone.this.id
  virtual_network_id  = local.vnet_id

  tags = local.tags
}

#
# Diagnostic Setting
#
# 슬로 쿼리 로그와 메트릭을 Log Analytics 로 보낸다. 작업 영역 ID 가 없으면 만들지 않는다
resource "azurerm_monitor_diagnostic_setting" "this" {
  count = local.log_analytics_workspace_id == null ? 0 : 1

  name                       = "${local.namespace}-diag-${local.diagnostic.name}"
  target_resource_id         = azurerm_mysql_flexible_server.this.id
  log_analytics_workspace_id = local.log_analytics_workspace_id

  # dynamic = 목록의 항목 수만큼 블록을 반복해서 만든다
  # enabled_log 블록은 locals.diagnostic.log_categories 항목마다 하나씩 만든다
  dynamic "enabled_log" {
    for_each = local.diagnostic.log_categories
    content {
      category = enabled_log.value
    }
  }

  dynamic "enabled_metric" {
    for_each = local.diagnostic.metric_categories
    content {
      category = enabled_metric.value
    }
  }
}
