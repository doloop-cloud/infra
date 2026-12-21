# ------------------------------------------------------------
# 관리용 EC2(bastion) 설정값
# ------------------------------------------------------------
locals {
  namespace = var.namespace

  bastion = {
    name          = "bastion"  # → doloop-dr-ec2-bastion
    instance_type = "t3.micro" # kubectl 작업용이라 가장 작은 크기
    volume_size   = 20         # GiB

    kubectl_version = "1.37" # 클러스터 버전과 맞춤

    # 클러스터 안 권한: 초기 셋업용 관리자 (임시)
    # TODO: 셋업이 끝나면 AmazonEKSViewPolicy 또는 AmazonEKSAdminViewPolicy 로 축소
    eks_access_policy = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  }
}