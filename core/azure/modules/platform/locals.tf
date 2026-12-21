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

    # Microsoft 공식 예제(AKS Automatic + 자체 VNet)가 쓰는 API 버전 ="2024-03-02-preview"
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

  identity = {
    name = "aks" # → doloop-dr-id-aks
  }
}