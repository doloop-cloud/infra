# CI 용 관리 ID 를 둘 리소스 그룹
resource "azurerm_resource_group" "this" {
  name     = "${local.namespace}-rg-global"
  location = local.azure_location

  tags = local.tags
}

# CI 용 사용자 할당 관리 ID (plan, release)
resource "azurerm_user_assigned_identity" "ci" {
  for_each = local.ci

  name                = "${local.namespace}-id-github-actions-${each.key}"
  resource_group_name = azurerm_resource_group.this.name
  location            = azurerm_resource_group.this.location

  tags = local.tags
}

resource "azurerm_federated_identity_credential" "ci" {
  for_each = local.ci

  name                      = "github-${each.key}"
  user_assigned_identity_id = azurerm_user_assigned_identity.ci[each.key].id
  issuer                    = local.github.oidc_url
  audience                  = ["api://AzureADTokenExchange"]
  subject                   = each.value.subject
}

# plan: 구독 읽기 전용 (역할 할당이라 apply 관리 ID 에 구독 Owner 가 있어야 만들 수 있다)
resource "azurerm_role_assignment" "plan_reader" {
  scope                = data.azurerm_subscription.current.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["plan"].principal_id
  principal_type       = "ServicePrincipal"
}
