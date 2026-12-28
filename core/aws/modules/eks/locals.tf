# ------------------------------------------------------------
# EKS 설정값 모음
# ------------------------------------------------------------
locals {
  namespace = var.namespace

  eks = {
    name = "main" # → doloop-dr-eks-main (팀 고정 이름)

    # Kubernetes 버전 (AKS 와 맞춤). 올리기만 가능, 내릴 수 없음
    version = "1.37"

    # Service(ClusterIP) 가 쓰는 가상 IP 대역
    # VPC(172.16.0.0/16) · Azure(10.x) 와 겹치지 않게 지정. 만든 뒤에는 못 바꿈
    service_ipv4_cidr = "172.20.0.0/16"

    # API 서버 접속 방식
    endpoint_public_access  = true # GitHub Actions · 로컬 kubectl 에서 접속
    endpoint_private_access = true # 노드는 VPC 안에서 바로 접속

    # Auto Mode 기본 노드 풀
    # system          : 시스템 파드용 (CoreDNS 등)
    # general-purpose : 일반 앱 파드용 (web, was, Argo CD 등)
    node_pools = ["general-purpose", "system"]

    member_role_arn = "arn:aws:iam::369992801287:role/doloop-dr-iamrole-member-readonly"

    # PR 에서 plan 을 돌리는 GitHub Actions 역할 (global 이 만든다)
    plan_role_arn = "arn:aws:iam::369992801287:role/doloop-dr-iamrole-github-actions-plan"
  }
}