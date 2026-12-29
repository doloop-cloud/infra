# AKS 안의 Grafana 가 AWS CloudWatch 에서 RDS, VPN 메트릭을 읽을 때 쓰는 신원
# 액세스 키를 저장하지 않는다. AKS 가 발급한 토큰을 AWS 가 확인하고 임시 권한을 준다

locals {
  # AWS 는 조건을 적을 때 https:// 를 뺀 주소를 쓴다
  oidc_issuer = trimprefix(var.oidc_issuer_url, "https://")
}

# 1. AWS 에 우리 AKS 를 등록한다. 등록한 곳의 토큰만 확인해 준다
resource "aws_iam_openid_connect_provider" "aks" {
  url            = var.oidc_issuer_url
  client_id_list = ["sts.amazonaws.com"] # AWS 로그인에 쓰는 고정 값

  tags = {
    Name = "${var.namespace}-oidc-aks"
  }
}

# 2. Grafana 가 쓸 IAM 역할. 이 AKS 의 Grafana 서비스 계정만 쓸 수 있다
resource "aws_iam_role" "grafana" {
  name = "${var.namespace}-iamrole-grafana-aks" # doloop-dr-iamrole-grafana-aks

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Federated = aws_iam_openid_connect_provider.aks.arn }
      Action    = "sts:AssumeRoleWithWebIdentity"
      Condition = {
        StringEquals = {
          "${local.oidc_issuer}:aud" = "sts.amazonaws.com"
          "${local.oidc_issuer}:sub" = "system:serviceaccount:${local.grafana.k8s_namespace}:${local.grafana.service_account}"
        }
      }
    }]
  })

  tags = {
    Name = "${var.namespace}-iamrole-grafana-aks"
  }
}

# 3. CloudWatch 메트릭을 읽기만 할 수 있다 (수정 불가)
resource "aws_iam_role_policy" "grafana_cloudwatch" {
  name = "cloudwatch-read"
  role = aws_iam_role.grafana.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      # 이 API 들은 리소스 하나로 좁힐 수 없어 * 를 쓴다
      Sid    = "ReadMetrics"
      Effect = "Allow"
      Action = [
        "cloudwatch:ListMetrics",
        "cloudwatch:GetMetricData",
        "cloudwatch:GetMetricStatistics",
        "ec2:DescribeRegions", # Grafana 화면의 리전 목록
        "tag:GetResources",    # Grafana 화면의 리소스 목록
      ]
      Resource = "*"
    }]
  })
}