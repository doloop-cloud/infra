resource "aws_db_instance" "this" {
  identifier = "${local.namespace}-mysql-${local.mysql.name}"

  engine         = "mysql"
  engine_version = local.mysql.version
  instance_class = local.mysql.instance_class
  multi_az       = local.mysql.multi_az

  db_name  = local.database.name
  port     = local.mysql.port
  username = local.mysql.admin_login

  # 관리자 비밀번호는 RDS 가 만들어 Secrets Manager 에 저장하고 자동으로 교체한다 (기본 7일, DB 재시작 없음)
  # Terraform · GitHub Actions 는 비밀번호를 다루지 않는다. 앱은 이 계정 대신 전용 계정을 쓴다
  manage_master_user_password = true

  storage_type          = local.mysql.storage_type
  allocated_storage     = local.mysql.storage_size_gb
  max_allocated_storage = local.mysql.storage_max_size_gb
  storage_encrypted     = true

  db_subnet_group_name   = aws_db_subnet_group.this.name
  vpc_security_group_ids = [aws_security_group.this.id]
  publicly_accessible    = false

  parameter_group_name            = aws_db_parameter_group.replica.name
  enabled_cloudwatch_logs_exports = local.log.exports

  backup_retention_period = local.mysql.backup_retention_days
  copy_tags_to_snapshot   = true

  # 서버를 삭제할 때 마지막 스냅샷을 이 이름으로 남긴다
  deletion_protection       = local.mysql.deletion_protection
  skip_final_snapshot       = false
  final_snapshot_identifier = "${local.namespace}-mysql-${local.mysql.name}-final"

  # 로그 그룹을 먼저 만들지 않으면 RDS 가 보관 기간이 무제한인 로그 그룹을 직접 만든다
  depends_on = [aws_cloudwatch_log_group.this]

  # 파라미터 그룹만 바꾸면 Terraform 은 RDS 를 새로 만들지 않고 연결만 바꾼다
  # lower_case_table_names 는 새로 만들어야 적용되므로, 태그(RdsGeneration)가 바뀌면 교체하게 한다
  lifecycle {
    replace_triggered_by = [aws_db_parameter_group.replica.tags]
  }
}

# MySQL 서버 파라미터(my.cnf 설정에 해당)
resource "aws_db_parameter_group" "this" {
  name   = "${local.namespace}-mysql-${local.mysql.name}"
  family = local.mysql.parameter_group_family

  # dynamic = 목록의 항목 수만큼 블록을 반복해서 만든다
  dynamic "parameter" {
    for_each = local.mysql.parameters
    content {
      name  = parameter.key
      value = parameter.value
    }
  }
}

# RDS 가 쓰는 파라미터 그룹 (Azure 와 같은 대소문자 설정, GTID, 복제 필터)
resource "aws_db_parameter_group" "replica" {
  name   = "${local.namespace}-mysql-${local.replica_parameter_group.name}"
  family = local.mysql.parameter_group_family

  tags = {
    RdsGeneration = local.replica_parameter_group.rds_generation
  }

  dynamic "parameter" {
    for_each = local.replica_parameter_group.dynamic

    content {
      name  = parameter.key
      value = parameter.value
    }
  }

  dynamic "parameter" {
    for_each = local.replica_parameter_group.static

    content {
      name         = parameter.key
      value        = parameter.value
      apply_method = "pending-reboot"
    }
  }
}

#
# Network
#
# RDS 를 놓을 수 있는 서브넷 묶음. Azure 의 Private Endpoint 와 달리 RDS 는 서브넷 안에 바로 만들어진다
resource "aws_db_subnet_group" "this" {
  name       = "${local.namespace}-dbsubnet-${local.mysql.name}"
  subnet_ids = local.subnet_ids
}

resource "aws_security_group" "this" {
  name        = "${local.namespace}-sg-mysql-${local.mysql.name}"
  description = "RDS MySQL ${local.mysql.name}"
  vpc_id      = local.vpc_id

  tags = {
    Name = "${local.namespace}-sg-mysql-${local.mysql.name}"
  }
}

# EKS 등 허용한 보안 그룹에서만 MySQL 로 들어올 수 있다
resource "aws_vpc_security_group_ingress_rule" "client" {
  for_each = local.client_security_group_ids

  security_group_id            = aws_security_group.this.id
  description                  = "MySQL from ${each.key}"
  referenced_security_group_id = each.value
  ip_protocol                  = "tcp"
  from_port                    = local.mysql.port
  to_port                      = local.mysql.port
}

# 복제는 RDS 가 VPN 너머 Azure MySQL 로 접속해서 binlog 를 가져오는 방식이라 나가는 방향을 연다
resource "aws_vpc_security_group_egress_rule" "replication_source" {
  for_each = local.replication_source_cidrs

  security_group_id = aws_security_group.this.id
  description       = "MySQL replication source (Azure)"
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = 3306
  to_port           = 3306
}

# Failback 시 Azure MySQL 이 RDS 에 접속하여 Binlog 를 가져온다
# 평상시에는 허용 대역이 비어 있어 인바운드 규칙을 생성하지 않는다
resource "aws_vpc_security_group_ingress_rule" "failback" {
  for_each = local.failback_client_cidrs

  security_group_id = aws_security_group.this.id
  description       = "MySQL failback replication from Azure"
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = local.mysql.port
  to_port           = local.mysql.port
}

#
# Log
#
# 로그 그룹 이름은 RDS 가 정한 형식이라 바꾸면 안 된다
resource "aws_cloudwatch_log_group" "this" {
  for_each = toset(local.log.exports)

  name              = "/aws/rds/instance/${local.namespace}-mysql-${local.mysql.name}/${each.value}"
  retention_in_days = local.log.retention_days
}
