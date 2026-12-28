# External Secrets 파드가 쓰는 IAM 역할 (금고 출입증)
resource "aws_iam_role" "this" {
  name = "${local.namespace}-iamrole-external-secrets"

  # EKS Pod Identity 가 이 역할을 파드에 줄 수 있게 허용한다
  # sts:TagSession 은 EKS Pod Identity 가 역할을 파드에 붙일 때, 태그를 붙일 수 있게 허용하는 권한이다.
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      # AssumeRole 은 EKS Pod Identity 가 역할을 파드에 붙일 때 사용하는 권한이다
      # sts:TagSession 은 EKS Pod Identity 가 역할을 파드에 붙일 때, 태그를 붙일 수 있게 허용하는 권한이다.
      # EKS가 자동으로 정보를 붙이기 때문도 있고 pod identity-webhook 가 역할을 빌릴 때 이름표를 기본으로 붙이기 때문에 사용
      Action = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })

  tags = {
    Name = "${local.namespace}-iamrole-external-secrets"
  }
}

# 정해 준 시크릿만 읽을 수 있다. GetSecretValue 는 Secrets Manager 의 시크릿 값을 읽는 권한이다. 
resource "aws_iam_role_policy" "read_secrets" {
  name = "read-secrets"
  role = aws_iam_role.this.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = ["secretsmanager:GetSecretValue"]
      Resource = values(local.secret_arns)
    }]
  })
}

# "이 네임스페이스의 이 서비스 계정을 쓰는 파드에게 위 역할을 준다"
# 액세스 키를 저장하지 않고, EKS 가 잠깐만 쓸 수 있는 자격 증명을 파드에 넣어 준다 (Auto Mode 에 기본 내장)
resource "aws_eks_pod_identity_association" "this" {
  cluster_name    = local.cluster_name
  namespace       = local.service_account.namespace
  service_account = local.service_account.name
  role_arn        = aws_iam_role.this.arn
}
