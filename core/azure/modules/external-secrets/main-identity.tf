#
# AKS 안의 External Secrets 파드가 Key Vault 를 읽을 때 쓰는 신원 (워크로드 ID)
# AWS 의 IAM 역할 + EKS Pod Identity 에 해당한다 (core/aws/modules/external-secrets)
#
# 흐름: 파드가 AKS 가 발급한 토큰을 내밀면 → Entra ID 가 아래 페더레이션 설정과 맞는지 확인하고
#       → 이 관리 ID 의 자격 증명을 잠깐 쓸 수 있게 준다. 액세스 키를 어디에도 저장하지 않는다

# 금고 출입증 (관리 ID)
resource "azurerm_user_assigned_identity" "this" {
  name                = "${local.namespace}-id-${local.identity.name}"
  resource_group_name = local.resource_group_name
  location            = local.location
  tags                = local.tags
}

# "이 AKS 의, 이 네임스페이스의, 이 서비스 계정 토큰만 믿는다"
resource "azurerm_federated_identity_credential" "this" {
  name                      = "aks-${local.service_account.namespace}-${local.service_account.name}"
  user_assigned_identity_id = azurerm_user_assigned_identity.this.id

  issuer   = local.oidc_issuer_url
  subject  = "system:serviceaccount:${local.service_account.namespace}:${local.service_account.name}"
  audience = ["api://AzureADTokenExchange"] # 워크로드 ID 가 쓰는 고정 값
}

# ⚠️ Key Vault 읽기 권한(Key Vault Secrets User)은 여기서 주지 않는다. 배포 뒤 Portal 에서 직접 할당한다
#    이유: apply ID 는 조건 때문에 4개 역할(AcrPull · AcrPush · Reader · AKS RBAC Cluster Admin)만 할당할 수 있다
#    방법: Key Vault(doloop-dr-kv-main) → 액세스 제어(IAM) → 역할 할당 추가
#          → Key Vault 비밀 사용자 → 관리 ID doloop-dr-id-external-secrets
#    이 관리 ID 나 Key Vault 를 다시 만들면 역할도 다시 할당해야 한다
