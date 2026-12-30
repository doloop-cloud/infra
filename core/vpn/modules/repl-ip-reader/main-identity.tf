#
# EKS 의 CronJob(watch-source-ip)이 Azure MySQL 의 현재 IP 를 읽을 때 쓰는 신원 (워크로드 ID)
#
# 흐름: 파드가 EKS 가 발급한 토큰을 내밀면 → Entra ID 가 아래 페더레이션 설정과 맞는지 확인하고
#       → 이 관리 ID 의 자격 증명을 잠깐 쓸 수 있게 준다. 비밀번호를 어디에도 저장하지 않는다

resource "azurerm_user_assigned_identity" "this" {
  name                = "${local.namespace}-id-${local.identity.name}"
  resource_group_name = local.resource_group_name
  location            = local.location
  tags                = local.tags
}

# "이 EKS 의, 이 네임스페이스의, 이 서비스 계정 토큰만 믿는다"
resource "azurerm_federated_identity_credential" "this" {
  name                      = "eks-${local.service_account.namespace}-${local.service_account.name}"
  user_assigned_identity_id = azurerm_user_assigned_identity.this.id

  issuer   = var.eks_oidc_issuer_url
  subject  = "system:serviceaccount:${local.service_account.namespace}:${local.service_account.name}"
  audience = ["api://AzureADTokenExchange"] # 워크로드 ID 가 쓰는 고정 값
}

# MySQL 의 DNS Zone 하나만 읽을 수 있다 (수정 불가)
resource "azurerm_role_assignment" "dns_reader" {
  scope                = var.mysql_dns_zone_id
  role_definition_name = "Reader" # apply ID 가 줄 수 있는 4개 역할 중 하나
  principal_id         = azurerm_user_assigned_identity.this.principal_id
  principal_type       = "ServicePrincipal"
}
