# ------------------------------------------------------------
# bastion 의 IAM 역할 + 클러스터 접근 권한
# - SSM        : 세션 매니저 접속 (SSH 키 · 열린 포트 없이)
# - EKS        : kubeconfig 만들 때 필요한 DescribeCluster (우리 클러스터만)
# - access entry : 클러스터 안 권한 (locals 의 eks_access_policy)
# ------------------------------------------------------------
resource "aws_iam_role" "this" {
  name = "${local.namespace}-iamrole-${local.bastion.name}"

  # EC2 가 이 역할을 맡을 수 있게 허용
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action    = ["sts:AssumeRole"]
    }]
  })

  tags = {
    Name = "${local.namespace}-iamrole-${local.bastion.name}"
  }
}

# SSM 세션 매니저 접속에 필요한 기본 권한
resource "aws_iam_role_policy_attachment" "this_0" {
  role       = aws_iam_role.this.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

# kubeconfig 생성용: 우리 클러스터 조회만
resource "aws_iam_role_policy" "eks_describe" {
  name = "eks-describe"
  role = aws_iam_role.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["eks:DescribeCluster"]
      Resource = var.cluster_arn
    }]
  })
}

# EC2 에 역할을 붙이기 위한 인스턴스 프로파일
resource "aws_iam_instance_profile" "this" {
  name = "${local.namespace}-iamprofile-${local.bastion.name}"
  role = aws_iam_role.this.name

  tags = {
    Name = "${local.namespace}-iamprofile-${local.bastion.name}"
  }
}

# 클러스터 사용자로 등록
resource "aws_eks_access_entry" "this" {
  cluster_name  = var.cluster_name
  principal_arn = aws_iam_role.this.arn
}

# 등록한 역할에 클러스터 권한 연결 (클러스터 전체 범위)
resource "aws_eks_access_policy_association" "this" {
  cluster_name  = var.cluster_name
  principal_arn = aws_eks_access_entry.this.principal_arn
  policy_arn    = local.bastion.eks_access_policy

  access_scope {
    type = "cluster"
  }
}