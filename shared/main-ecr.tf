# ECR (도쿄): 앱마다 저장소 하나. EKS 노드의 pull 권한은 core/aws 에서 준다
resource "aws_ecr_repository" "app" {
  for_each = toset(local.apps)

  name = "${local.image_prefix}-${each.key}"

  # 태그는 커밋 sha 7자리라 덮어쓰지 않는다
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = {
    Name = "${local.image_prefix}-${each.key}"
  }
}

# 오래된 이미지 정리: 저장소마다 최근 50개만 남긴다
resource "aws_ecr_lifecycle_policy" "app" {
  for_each = aws_ecr_repository.app

  repository = each.value.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "최근 이미지 50개만 남긴다"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 50
      }
      action = {
        type = "expire"
      }
    }]
  })
}

# app 빌드 워크플로(release 역할)가 저장소에 이미지를 push 한다
# 로그인 토큰(ecr:GetAuthorizationToken)은 global 에서 준다
resource "aws_iam_role_policy" "release_ecr_push" {
  name = "ecr-push"
  role = data.aws_iam_role.release.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = [
        "ecr:BatchCheckLayerAvailability",
        "ecr:BatchGetImage",
        "ecr:GetDownloadUrlForLayer",
        "ecr:InitiateLayerUpload",
        "ecr:UploadLayerPart",
        "ecr:CompleteLayerUpload",
        "ecr:PutImage",
      ]
      Resource = [for r in aws_ecr_repository.app : r.arn]
    }]
  })
}
