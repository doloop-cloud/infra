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

# plan: 구독 읽기 전용
#   역할 할당은 apply 관리 ID(kdt-github-action)의 User Access Administrator(구독 관리자가 직접 할당)로 만든다
resource "azurerm_role_assignment" "plan_reader" {
  scope                = data.azurerm_subscription.current.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.ci["plan"].principal_id
  principal_type       = "ServicePrincipal"
}

# bootstrap/main-rbac.tf 가 로컬에서 만든 기존 할당을 이 스택으로 가져온다 (2026-12-17)
#   import 가 끝난 뒤(main 배포 성공 후) 지워도 된다
import {
  to = azurerm_role_assignment.plan_reader
  id = "/subscriptions/11da5355-4123-4a28-81fe-903e0d3fa673/providers/Microsoft.Authorization/roleAssignments/3a3fd94b-2afa-5730-8f55-1a8fcbb7423f"
}
