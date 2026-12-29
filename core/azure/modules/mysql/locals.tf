locals {
  namespace = var.namespace

  resource_group_name        = var.resource_group_name
  location                   = var.location
  vnet_id                    = var.vnet_id
  mysql_subnet_id            = var.mysql_subnet_id
  key_vault_id               = var.key_vault_id
  log_analytics_workspace_id = var.log_analytics_workspace_id
  tags                       = var.tags

  mysql = {
    name = "main" # → doloop-dr-mysql-main

    version  = "8.4"
    sku_name = "B_Standard_B1ms"

    storage_size_gb = 20 # 최소 20GB

    backup_retention_days        = 7    # 백업 보관 기간. 7일이면 1주일 전으로 복원 가능
    geo_redundant_backup_enabled = true # 생성 후 변경 불가

    admin_login            = "dbadmin" # 생성 후 변경 불가
    admin_password_version = 1         # 올리면 비밀번호 교체

    parameters = {
      require_secure_transport   = "ON"     # TLS 연결만 허용
      binlog_expire_logs_seconds = "259200" # binlog 3일 보관 (복제가 끊겨도 이어서 따라잡을 시간)

      # RDS 로 복제하기 위한 설정 (RDS 와 같은 값)
      binlog_row_image         = "full" # 바뀐 줄 전체를 기록한다 (Azure 기본값은 minimal). 놓친 데이터를 찾아 복구할 때 쓴다
      enforce_gtid_consistency = "ON"   # GTID 와 맞지 않는 SQL 을 막는다. gtid_mode 를 켜기 전에 필요하다
      gtid_mode                = "ON"   # 변경마다 고유 번호를 붙인다. ⚠ 한 번 켜면 끌 수 없다 (Azure 지원팀에 요청해야 한다)

      # 슬로 쿼리 로그 (모니터링 요청: 1초 이상 걸린 쿼리를 파일로 남겨 Azure Monitor 로 보낸다)
      slow_query_log  = "ON"
      long_query_time = "1"
      log_output      = "FILE"
    }
  }

  database = {
    name = "schedule" # 테이블은 WAS 의 Flyway 가 만든다

    # MySQL 기본 문자셋과 정렬 방식. 
    charset   = "utf8mb4"            # 글자 저장 방식
    collation = "utf8mb4_0900_ai_ci" # 정렬 방식
  }

  # dev-petclinic 전용 DB. 같은 서버를 쓰되 운영 DB(schedule)와 데이터를 나눈다. 문자셋 · 정렬은 운영과 같다
  database_dev = {
    name = "schedule_dev"
  }

  private_dns = {
    name = "mysql" # → doloop-dr-dnslink-mysql

    # 위임 서브넷에 넣은 서버는 전용 DNS Zone 이 필요하다. 이름은 .mysql.database.azure.com 으로 끝나야 한다
    zone_name = "${local.namespace}.private.mysql.database.azure.com"
  }

  # Azure Monitor(Log Analytics)로 보낼 로그 · 메트릭 (RDS 의 enabled_cloudwatch_logs_exports 에 해당)
  diagnostic = {
    name = "mysql" # → doloop-dr-diag-mysql

    log_categories    = ["MySqlSlowLogs", "MySqlAuditLogs"] # 슬로 쿼리 로그, 감사 로그
    metric_categories = ["AllMetrics"]
  }

  admin_password_secret = {
    # → doloop-dr-mysql-main-admin (External Secrets 가 이 이름으로 읽는다)
    name = "${local.namespace}-mysql-${local.mysql.name}-admin"
  }
}
