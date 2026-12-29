# AKS 안의 Grafana 가 Azure Monitor 를 읽을 때 쓰는 신원 (워크로드 ID)
# AWS 의 Grafana IAM 역할 + EKS Pod Identity 와 같은 역할이다. 비밀번호를 저장하지 않는다

# 1. Grafana 가 쓸 관리 ID
resource "azurerm_user_assigned_identity" "grafana" {
  name                = "${var.namespace}-id-grafana" # doloop-dr-id-grafana
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

# 2. 이 AKS 의 Grafana 서비스 계정만 위 관리 ID 를 쓸 수 있다
resource "azurerm_federated_identity_credential" "grafana" {
  name                      = "aks-${local.grafana.k8s_namespace}-${local.grafana.service_account}"
  user_assigned_identity_id = azurerm_user_assigned_identity.grafana.id

  issuer   = var.oidc_issuer_url
  subject  = "system:serviceaccount:${local.grafana.k8s_namespace}:${local.grafana.service_account}"
  audience = ["api://AzureADTokenExchange"] # 워크로드 ID 가 쓰는 고정 값
}

# 3. MySQL 서버 하나만 읽을 수 있다 (메트릭 포함, 수정 불가)
#    apply ID 가 줄 수 있는 역할이 정해져 있어 Monitoring Reader 대신 Reader 를 쓴다
resource "azurerm_role_assignment" "grafana_mysql_reader" {
  scope                = var.mysql_id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.grafana.principal_id
  principal_type       = "ServicePrincipal"
}