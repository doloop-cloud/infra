# CI 용 IAM 역할 (plan, release)
resource "aws_iam_role" "ci" {
  for_each = local.ci

  name = "${local.namespace}-iamrole-github-actions-${each.key}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Action = "sts:AssumeRoleWithWebIdentity"
      Effect = "Allow"

      Principal = {
        Federated = data.aws_iam_openid_connect_provider.github.arn
      }

      Condition = {
        StringEquals = {
          "token.actions.githubusercontent.com:aud" = "sts.amazonaws.com"
          "token.actions.githubusercontent.com:sub" = each.value.subject
        }
      }
    }]
  })

  tags = {
    Name = "${local.namespace}-iamrole-github-actions-${each.key}"
  }
}

# plan: 계정 전체 읽기 전용
resource "aws_iam_role_policy_attachment" "plan_readonly" {
  role       = aws_iam_role.ci["plan"].name
  policy_arn = data.aws_iam_policy.readonly.arn
}

# plan: state 버킷 읽기 (plan 은 -lock=false 라 lock 파일을 쓰지 않는다)
resource "aws_iam_role_policy" "plan_tfstate" {
  name = "tfstate-read"
  role = aws_iam_role.ci["plan"].id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Effect   = "Allow"
        Action   = ["s3:ListBucket"]
        Resource = "arn:aws:s3:::${local.tfstate_bucket}"
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject"]
        Resource = "arn:aws:s3:::${local.tfstate_bucket}/*"
      }
    ]
  })
}

# release: ECR 로그인 토큰 발급 (리소스를 지정할 수 없는 계정 단위 권한). 레포별 push 권한은 shared 에서 준다
resource "aws_iam_role_policy" "release_ecr_login" {
  name = "ecr-login"
  role = aws_iam_role.ci["release"].id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [{
      Effect   = "Allow"
      Action   = ["ecr:GetAuthorizationToken"]
      Resource = "*"
    }]
  })
}
