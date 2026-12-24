#
# 앱(was) 전용 DB 계정의 비밀번호
#
# 비밀번호를 만들어 Key Vault 에 넣는다 → AKS 의 External Secrets 가 읽는다
# RDS 용 비밀번호는 다른 값이고 core/aws/modules/db-app-account 가 만든다 (한쪽이 유출돼도 다른 쪽 DB 는 안전하게)
# write-only 라 비밀번호가 state 에 남지 않고, plan 이 값을 다시 읽지도 않는다

# ephemeral = 실행하는 동안만 존재하고 state 에 남지 않는 값
# 실행할 때마다 새 값이 만들어지지만, password_version 을 올릴 때만 Key Vault 에 실제로 반영된다
ephemeral "random_password" "app" {
  length  = 32
  special = false # Job 이 SQL 문장에 넣으므로 따옴표 같은 특수문자를 쓰지 않는다
}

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
        username = local.app_account.username
        password = ephemeral.random_password.app.result
      })
    }
  }
  sensitive_body_version = {
    "properties.value" = tostring(local.app_account.password_version)
  }

  tags = local.tags

  lifecycle {
    prevent_destroy = true
  }
}
