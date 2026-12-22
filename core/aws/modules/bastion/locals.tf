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

    # SSM 접속 권한을 붙일 팀원 공용 역할 (팀장이 콘솔에서 만든 역할, 정책만 여기서 관리)
    member_role_name = "doloop-dr-iamrole-member-readonly"

    # 팀원 공용 역할로 전환할 수 있는 사람 (각자 aws sts get-caller-identity 의 Arn)
    member_arns = [
      "arn:aws:iam::796494496622:user/kdt20",
      "arn:aws:iam::903859731938:user/kdt1",
      "arn:aws:iam::856601641049:user/kdt10",
    ]
  }
}