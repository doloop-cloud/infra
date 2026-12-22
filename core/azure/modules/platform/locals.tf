# ------------------------------------------------------------
# AKS 설정값 모음
# ------------------------------------------------------------
locals {
  namespace = var.namespace

  resource_group_name = var.resource_group_name
  resource_group_id   = var.resource_group_id
  location            = var.location
  tags                = var.tags

  aks = {
    name = "main" # → doloop-dr-aks-main (bootstrap-argocd/azure 가 이 이름으로 찾는다)

    # AKS Automatic · hostedSystemProfile · serviceCidr 를 지원하는 최신 GA API 버전
    api_version = "2026-09-01"

    sku_name = "Automatic"

    # k8s 버전
    kubernetes_version = "1.37"

    # 아웃바운드: AKS 가 로드밸런서 · 공인 IP 를 만들어 그걸로 나간다 (NAT Gateway 없음)
    outbound_type = "loadBalancer"

    # 클러스터 내부 가상 대역 (VNet 밖)
    service_cidr   = var.service_cidr
    dns_service_ip = var.dns_service_ip

    # 서브넷 (network 모듈)
    api_server_subnet_id  = var.api_server_subnet_id
    system_node_subnet_id = var.system_node_subnet_id
    user_node_subnet_id   = var.user_node_subnet_id
  }

  key_vault = {
    name     = "main" # → doloop-dr-kv-main (전 세계에서 유일해야 한다, 3~24자)
    sku_name = "standard"

    # 삭제해도 이 기간 동안은 복구할 수 있다 (7~90일, 생성 후 변경 불가)
    soft_delete_retention_days = 7

    # true 로 켜면 다시 끌 수 없고, 보관 기간이 끝나기 전에는 같은 이름으로 다시 만들 수 없다
    purge_protection_enabled = false

    # GitHub Actions 러너는 실행할 때마다 공인 IP 가 바뀐다
    # Deny 로 막으면 apply · plan 이 시크릿을 넣거나 읽을 때 403 이 난다 → 처음엔 Allow (나중에 Private Endpoint 로 막는다)
    network_default_action = "Allow"
  }
}
