# ------------------------------------------------------------
# IAM 역할 2개
# - cluster : EKS 제어 평면이 AWS 리소스(노드, LB, EBS)를 만들 때 쓰는 권한
# - node    : Auto Mode 가 띄우는 EC2 노드가 쓰는 권한
# 이름 규칙: ${namespace}-iamrole-<이름> (global 의 CI 역할과 같은 형식)
# ------------------------------------------------------------

# ===== 클러스터 역할 =====
resource "aws_iam_role" "cluster" {
  name = "${local.namespace}-iamrole-eks-cluster"

  # EKS 서비스가 이 역할을 맡을 수 있게 허용
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })

  tags = {
    Name = "${local.namespace}-iamrole-eks-cluster"
  }
}

# 클러스터 기본 권한
resource "aws_iam_role_policy_attachment" "cluster_0" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# Auto Mode: 노드(EC2) 자동 생성 · 삭제
resource "aws_iam_role_policy_attachment" "cluster_1" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSComputePolicy"
}

# Auto Mode: EBS 볼륨 자동 관리
resource "aws_iam_role_policy_attachment" "cluster_2" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSBlockStoragePolicy"
}

# Auto Mode: ALB · NLB 자동 생성 (Ingress → ALB)
resource "aws_iam_role_policy_attachment" "cluster_3" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSLoadBalancingPolicy"
}

# Auto Mode: 파드 네트워크(VPC CNI) 관리
resource "aws_iam_role_policy_attachment" "cluster_4" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSNetworkingPolicy"
}

# ===== 노드 역할 =====
resource "aws_iam_role" "node" {
  name = "${local.namespace}-iamrole-eks-node"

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
    Name = "${local.namespace}-iamrole-eks-node"
  }
}

# 노드가 클러스터에 참여하는 최소 권한
resource "aws_iam_role_policy_attachment" "node_0" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodeMinimalPolicy"
}

# ECR 에서 이미지 pull (petclinic-web / was)
resource "aws_iam_role_policy_attachment" "node_1" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly"
}