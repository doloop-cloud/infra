# ------------------------------------------------------------
# EKS 클러스터 (Auto Mode)
# - 제어 평면: AWS 가 관리 (API 서버, etcd)
# - 노드: Auto Mode 가 파드 수에 맞춰 자동으로 띄우고 줄임
# ------------------------------------------------------------
resource "aws_eks_cluster" "this" {
  name     = "${local.namespace}-eks-${local.eks.name}" # doloop-dr-eks-main
  role_arn = aws_iam_role.cluster.arn
  version  = local.eks.version

  # Auto Mode 에서는 기본 애드온(CoreDNS, kube-proxy, VPC CNI)을 따로 안 깐다
  bootstrap_self_managed_addons = false

  # 접근 권한: IAM Access Entry 방식
  # 클러스터를 만든 주체(GitHub Actions 역할)에게 관리자 권한 부여
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = true
  }

  # Auto Mode: 노드 자동 관리
  compute_config {
    enabled       = true
    node_pools    = local.eks.node_pools
    node_role_arn = aws_iam_role.node.arn
  }

  # Auto Mode: 로드밸런서 자동 관리 + Service IP 대역
  kubernetes_network_config {
    service_ipv4_cidr = local.eks.service_ipv4_cidr

    elastic_load_balancing {
      enabled = true
    }
  }

  # Auto Mode: EBS 볼륨 자동 관리
  storage_config {
    block_storage {
      enabled = true
    }
  }

  # 클러스터가 쓸 서브넷 + API 서버 접속 방식
  vpc_config {
    subnet_ids              = var.subnet_ids
    endpoint_public_access  = local.eks.endpoint_public_access
    endpoint_private_access = local.eks.endpoint_private_access
  }

  # IAM 권한이 먼저 붙어 있어야 클러스터 생성 · 삭제가 정상 동작
  depends_on = [
    aws_iam_role_policy_attachment.cluster_0,
    aws_iam_role_policy_attachment.cluster_1,
    aws_iam_role_policy_attachment.cluster_2,
    aws_iam_role_policy_attachment.cluster_3,
    aws_iam_role_policy_attachment.cluster_4,
  ]
}

# ------------------------------------------------------------
# 팀원 kubectl 접근 (조회만)
# - access entry : 이 역할을 클러스터 사용자로 등록
# - policy       : 등록한 역할에 View 권한 (노드 · 파드 조회, 변경 불가)
# ------------------------------------------------------------
resource "aws_eks_access_entry" "member" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = local.eks.member_role_arn
}

resource "aws_eks_access_policy_association" "member" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_eks_access_entry.member.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy"

  access_scope {
    type = "cluster"
  }
}

# ------------------------------------------------------------
# GitHub Actions plan 역할 접근 (argocd 네임스페이스 조회만)
# - bootstrap-argocd/aws 의 plan 이 Helm 설치 기록(argocd 의 Secret)을 읽는다
# - 이 권한이 없으면 설치된 Argo CD 가 없는 것으로 보여 plan 이 틀리게 나온다
# ------------------------------------------------------------
resource "aws_eks_access_entry" "plan" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = local.eks.plan_role_arn
}

resource "aws_eks_access_policy_association" "plan" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_eks_access_entry.plan.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy"

  access_scope {
    type       = "namespace"
    namespaces = ["argocd"]
  }
}
