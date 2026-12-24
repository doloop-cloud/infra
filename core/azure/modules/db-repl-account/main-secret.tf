#
# 복제 전용 DB 계정(repl_user)의 비밀번호
#
# RDS 가 이 계정으로 Azure MySQL 에 로그인해 변경 기록(binlog)을 가져간다
# 만드는 쪽(Azure)과 로그인하는 쪽(AWS)이 같은 값을 알아야 해서 두 금고에 넣는다
#   Azure Key Vault       → AKS 의 계정 등록 Job 이 Azure MySQL 에 계정을 만들 때 쓴다
#   AWS Secrets Manager   → EKS 의 복제 연결 Job(bootstrap-DB)이 덤프하고 RDS 에 등록할 때 쓴다
# 이 계정은 읽기와 복제만 할 수 있다 → AWS 가 유출돼도 Azure DB 를 바꾸거나 지울 수 없다
# 둘 다 write-only 라 비밀번호가 state 에 남지 않고, plan 이 값을 다시 읽지도 않는다

ephemeral "random_password" "repl" {
  length  = 32    # RDS 가 복제 계정 비밀번호를 32자까지만 받는다
  special = false # SQL 문장에 넣으므로 따옴표 같은 특수문자를 쓰지 않는다
}

# ===== Azure Key Vault =====
resource "azapi_resource" "key_vault" {
  type      = "Microsoft.KeyVault/vaults/secrets@2023-07-01"
  name      = local.secret.name
  parent_id = local.key_vault_id

  body = {
    properties = {
      contentType = "application/json"
    }
  }

  # 값은 state 에 저장되지 않는다. sensitive_body_version 이 바뀔 때만 다시 보낸다
  sensitive_body = {
    properties = {
      value = jsonencode({
        username = local.repl_account.username
        password = ephemeral.random_password.repl.result
      })
    }
  }
  sensitive_body_version = {
    "properties.value" = tostring(local.repl_account.password_version)
  }

  tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}

# ===== AWS Secrets Manager =====
resource "aws_secretsmanager_secret" "this" {
  name        = local.secret.name
  description = "Azure MySQL replication account for RDS (username, password)"

  # 지우면 바로 삭제한다. 기본값(30일 보관)이면 그동안 같은 이름으로 다시 만들 수 없다
  recovery_window_in_days = 0

  tags = {
    Name = local.secret.name
  }
}

# _wo = write-only. 값을 보내기만 하고 state 에 저장하지 않는다
resource "aws_secretsmanager_secret_version" "this" {
  secret_id = aws_secretsmanager_secret.this.id

  secret_string_wo = jsonencode({
    username = local.repl_account.username
    password = ephemeral.random_password.repl.result
  })
  secret_string_wo_version = local.repl_account.password_version
}
