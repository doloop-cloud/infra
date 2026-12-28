#
# 앱(was) 전용 DB 계정의 비밀번호 (RDS 용)
#
# Azure MySQL 과 다른 비밀번호를 쓴다. Azure 용은 core/azure/modules/db-app-account 가 Key Vault 에 만든다
# → EKS 의 External Secrets 가 읽어 was 에 주고, 복제 연결 Job(bootstrap-DB)이 이 값으로 RDS 에 계정을 만든다
# write-only 라 비밀번호가 state 에 남지 않고, plan 이 값을 다시 읽지도 않는다

# ephemeral = 실행하는 동안만 존재하고 state 에 남지 않는 값
# 실행할 때마다 새 값이 만들어지지만, password_version 을 올릴 때만 Secrets Manager 에 실제로 반영된다
ephemeral "random_password" "app" {
  length  = 32
  special = false # Job 이 SQL 문장에 넣으므로 따옴표 같은 특수문자를 쓰지 않는다
}

resource "aws_secretsmanager_secret" "this" {
  name        = local.secret.name
  description = "petclinic was DB account for RDS (username, password)"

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
    username = local.app_account.username
    password = ephemeral.random_password.app.result
  })
  secret_string_wo_version = local.app_account.password_version
}
