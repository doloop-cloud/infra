# AKS 안의 Alertmanager 가 AWS SNS 로 이메일 알람을 보낼 때 쓰는 신원
# AKS 를 AWS 에 등록하는 부분은 main-aws.tf 에 있는 것을 같이 쓴다

# 지금 쓰는 AWS 계정 번호를 읽는다 (아래 SNS 주소를 만들 때 쓴다)
data "aws_caller_identity" "current" {}

# 1. Alertmanager 가 쓸 IAM 역할. 이 AKS 의 Alertmanager 서비스 계정만 쓸 수 있다
resource "aws_iam_role" "alertmanager" {
  name = "${var.namespace}-iamrole-alertmanager-aks" # doloop-dr-iamrole-alertmanager-aks

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.aks.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_issuer}:aud" = "sts.amazonaws.com"
          "${local.oidc_issuer}:sub" = "system:serviceaccount:monitoring:monitoring-kube-prometheus-alertmanager"
        }
      }
    }]
  })

  tags = {
    Name = "${var.namespace}-iamrole-alertmanager-aks"
  }
}

# 2. 우리 알림 통로(SNS) 하나에 보내기만 할 수 있다. SNS 는 core/aws 의 monitoring 모듈이 만든다
resource "aws_iam_role_policy" "alertmanager_sns" {
  name = "sns-publish"
  role = aws_iam_role.alertmanager.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "PublishAlarm"
      Effect   = "Allow"
      Action   = "sns:Publish"
      Resource = "arn:aws:sns:ap-northeast-2:${data.aws_caller_identity.current.account_id}:${var.namespace}-sns-alarm"
    }]
  })
}