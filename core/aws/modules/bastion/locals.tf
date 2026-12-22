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

    # SSH 공개 키 (~/.ssh/doloop-bastion.pub 내용). 비밀 키는 절대 코드에 넣지 않는다
    ssh_public_key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBPPVEeXfhpv1cRvf5LHeZ9yqhYMlUhqI4uNU+2OtwQ1 doloop-dr-bastion"

    # SSH(22) 를 허용할 IP. 팀원별 공인 IP /32. 최소 1개 이상 있어야 한다
    ssh_allowed_cidrs = [
      "203.234.10.108/32", # BITWS_1_2.4G
    ]
  }
}