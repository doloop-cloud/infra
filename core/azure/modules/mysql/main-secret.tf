# 비밀번호는 ephemeral 로 만들고 write-only 속성으로만 넘겨서 state 에 남기지 않는다
# 실행할 때마다 새 값이 만들어지지만, admin_password_version 을 올릴 때만 실제로 반영된다
ephemeral "random_password" "admin" {
  length = 32
  # 비밀번호에 쓸 특수문자를 이 문자들로 제한한다
  override_special = "!#%*-_=+"
}

# 서버와 같은 값을 같은 버전으로 Key Vault 에 저장한다
# azurerm_key_vault_secret 대신 azapi 를 쓰는 이유:
#   azurerm 은 plan 때마다 볼트 안쪽(데이터 영역)에서 시크릿을 값까지 읽어 와서, plan ID(구독 Reader)로는 403 이 난다
#   azapi 는 Azure 관리 API(ARM)로만 오가고, ARM 은 시크릿 값을 절대 돌려주지 않는다 → Reader 로 plan 이 되고 값도 보이지 않는다
#   쓰기는 apply ID 의 Contributor 권한(Microsoft.KeyVault/vaults/secrets/write)으로 한다
resource "azapi_resource" "admin_password" {
  type      = "Microsoft.KeyVault/vaults/secrets@2023-07-01"
  name      = local.admin_password_secret.name
  parent_id = local.key_vault_id

  # 값이 아닌 설정. 용도를 알아보기 위한 메모일 뿐 동작에는 영향이 없다
  body = {
    properties = {
      contentType = "password"
    }
  }

  # sensitive_body = write-only. Azure 에 보내기만 하고 state 에는 저장하지 않는다 (body 와 합쳐서 보낸다)
  sensitive_body = {
    properties = {
      value = ephemeral.random_password.admin.result
    }
  }
  # state 에 값이 없어 변경을 감지할 수 없으므로, 이 버전 문자열이 바뀔 때만 새 값을 보낸다
  sensitive_body_version = {
    "properties.value" = tostring(local.mysql.admin_password_version)
  }

  tags = local.tags

  # 관리자 비밀번호라 실수로 지우지 못하게 막는다 (지우려면 이 블록을 먼저 빼고 apply)
  lifecycle {
    prevent_destroy = true
  }
}
