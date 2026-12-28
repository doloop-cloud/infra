# 모듈 출력 → 루트에서 module.mysql.mysql.fqdn 처럼 쓴다
output "mysql" {
  value = {
    id   = azurerm_mysql_flexible_server.this.id
    name = azurerm_mysql_flexible_server.this.name
    # 접속에 쓰는 서버 주소 (전체 도메인 이름)
    fqdn        = azurerm_mysql_flexible_server.this.fqdn
    admin_login = azurerm_mysql_flexible_server.this.administrator_login
  }
}

output "database" {
  value = {
    name = azurerm_mysql_flexible_database.this.name
  }
}

output "database_dev" {
  value = {
    name = azurerm_mysql_flexible_database.dev.name
  }
}

output "private_dns_zone" {
  value = {
    id   = azurerm_private_dns_zone.this.id
    name = azurerm_private_dns_zone.this.name
  }
}

output "admin_password_secret" {
  value = {
    name = azapi_resource.admin_password.name
  }
}
