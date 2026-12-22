# ------------------------------------------------------------
# Key Vault: DB 접속 정보 등 민감한 값을 저장한다
# 시크릿 값은 여기서 만들지 않는다. 시크릿이 필요한 모듈(예: mysql)이 key_vault.id 를 받아서 넣는다
# ------------------------------------------------------------
resource "azurerm_key_vault" "this" {
  name                = "${local.namespace}-kv-${local.key_vault.name}"
  resource_group_name = local.resource_group_name
  location            = local.location
  tenant_id           = data.azurerm_client_config.current.tenant_id
  sku_name            = local.key_vault.sku_name

  # 권한은 액세스 정책이 아니라 Azure RBAC(역할 할당)으로 준다 → access_policy 블록을 쓰지 않는다
  # apply ID(kdt-github-action)에는 팀장이 Key Vault Administrator 를 할당했다
  rbac_authorization_enabled = true

  soft_delete_retention_days = local.key_vault.soft_delete_retention_days
  purge_protection_enabled   = local.key_vault.purge_protection_enabled

  # 인터넷에서 볼트 주소로 접근할 수 있다. 시크릿 값은 RBAC 권한이 있어야 읽을 수 있다
  public_network_access_enabled = true

  network_acls {
    default_action = local.key_vault.network_default_action
    bypass         = "AzureServices" # Azure 신뢰 서비스는 방화벽과 상관없이 접근할 수 있다
  }

  tags = local.tags

  # 시크릿이 든 볼트라 실수로 지우지 못하게 막는다 (지우려면 이 블록을 먼저 빼고 apply)
  lifecycle {
    prevent_destroy = true
  }
}
