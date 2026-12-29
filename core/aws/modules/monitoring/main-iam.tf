# ------------------------------------------------------------
# Grafana(EKS) 전용 IAM 역할
# - Grafana Pod 가 CloudWatch 에서 RDS 메트릭 · 로그를 읽을 때 쓴다 (읽기 전용)
# - 액세스 키 없이 EKS Pod Identity 로 Pod 에 연결한다 (Auto Mode 에 Pod Identity Agent 가 들어 있다)
# 이름 규칙: ${namespace}-iamrole-<이름> (eks 모듈의 IAM 역할과 같은 형식)
# ------------------------------------------------------------
resource "aws_iam_role" "grafana" {
  name = "${local.namespace}-iamrole-grafana-eks"

  # EKS Pod Identity 가 이 역할을 맡아 Pod 에 임시 자격 증명을 넘겨 줄 수 있게 허용
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"                                #허용
      Principal = { Service = "pods.eks.amazonaws.com" } #Pod Identity Agent 가 이 역할을 맡을 수 있게 허용
      Action    = ["sts:AssumeRole", "sts:TagSession"]   #Pod Identity Agent 가 이 역할을 맡을 수 있게 허용
    }]
  })

  tags = {
    Name = "${local.namespace}-iamrole-grafana-eks"
  }
}

# Grafana CloudWatch 데이터 소스가 쓰는 읽기 권한 (Grafana 공식 문서의 최소 권한 기준)
resource "aws_iam_role_policy" "grafana_cloudwatch" {
  name = "cloudwatch-read"
  role = aws_iam_role.grafana.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # 메트릭 조회 · 알람 표시. CloudWatch 메트릭 API 는 리소스 단위로 좁힐 수 없어 * 를 쓴다
        Sid    = "ReadMetrics"
        Effect = "Allow"
        Action = [
          "cloudwatch:ListMetrics",
          "cloudwatch:GetMetricData",
          "cloudwatch:GetMetricStatistics",
          #----메트릭 권한 부여 ------
          "cloudwatch:DescribeAlarms",
          "cloudwatch:DescribeAlarmsForMetric",
          "cloudwatch:DescribeAlarmHistory",
          #----알람 권한 부여 ------
        ]
        Resource = "*"
      },
      {
        # 데이터 소스 화면에서 리전 · 리소스(RDS 식별자) 목록을 채울 때 쓴다
        Sid    = "ReadResourceNames"
        Effect = "Allow"
        Action = [
          "ec2:DescribeRegions", #Grafana 화면에서 리전 고르기 목록
          "tag:GetResources",    #Grafana 화면에서 리소스 고르기 목록
        ]
        Resource = "*"
      },
      {
        # 로그 그룹 목록 · 쿼리 결과. 리소스 단위로 좁힐 수 없는 API 라 * 를 쓴다
        Sid    = "ListLogs"
        Effect = "Allow"
        Action = [
          "logs:DescribeLogGroups", #Grafana 화면에서 로그 그룹 고르기 목록
          "logs:GetQueryResults",   #Grafana 화면에서 쿼리 결과 표시
          "logs:StopQuery",         #Grafana 화면에서 쿼리 중단
        ]
        Resource = "*"
      },
      {
        # 로그 내용은 RDS 로그 그룹(error · slowquery)만 읽는다
        Sid    = "ReadRdsLogs"
        Effect = "Allow"
        Action = [
          "logs:GetLogGroupFields", #로그 그룹 필드 가져오기
          "logs:StartQuery",        #로그 쿼리 시작
          "logs:FilterLogEvents",   #로그 필터링
          "logs:GetLogEvents",      #로그 이벤트 가져오기
        ]
        Resource = "arn:aws:logs:*:*:log-group:${local.rds_log_group_prefix}*"
      },
    ]
  })
}

# ------------------------------------------------------------
# YACE(EKS) 전용 IAM 역할
# - CloudWatch 의 RDS 메트릭을 읽어 Prometheus 로 넘긴다 (읽기 전용)
# ------------------------------------------------------------
resource "aws_iam_role" "yace" {
  name = "${local.namespace}-iamrole-yace-eks"

  # EKS Pod Identity 가 이 역할을 맡아 Pod 에 임시 자격 증명을 넘겨 줄 수 있게 허용
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })

  tags = {
    Name = "${local.namespace}-iamrole-yace-eks"
  }
}

# YACE 가 쓰는 읽기 권한: 태그로 RDS 를 찾고, 메트릭을 읽는다
resource "aws_iam_role_policy" "yace_cloudwatch" {
  name = "cloudwatch-read"
  role = aws_iam_role.yace.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      # CloudWatch 메트릭 API 와 태그 조회는 리소스 단위로 좁힐 수 없어 * 를 쓴다
      Sid    = "ReadMetrics"
      Effect = "Allow"
      Action = [
        "cloudwatch:GetMetricData",
        "cloudwatch:GetMetricStatistics",
        "cloudwatch:ListMetrics",
        "tag:GetResources",
        "iam:ListAccountAliases", # 수치에 계정 별칭을 붙일 때 쓴다 (없으면 5분마다 경고 로그)
      ]
      Resource = "*"
    }]
  })
}

# ------------------------------------------------------------
# Alertmanager(EKS) 전용 IAM 역할
# - 위험 알람을 SNS 로 보내 이메일로 전달한다 (보내기만 가능)
# ------------------------------------------------------------
resource "aws_iam_role" "alertmanager" {
  name = "${local.namespace}-iamrole-alertmanager-eks"

  # EKS Pod Identity 가 이 역할을 맡아 Pod 에 임시 자격 증명을 넘겨 줄 수 있게 허용
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })

  tags = {
    Name = "${local.namespace}-iamrole-alertmanager-eks"
  }
}

# Alertmanager 가 쓰는 권한: 우리 알림 통로(SNS) 하나에만 보낼 수 있다
resource "aws_iam_role_policy" "alertmanager_sns" {
  name = "sns-publish"
  role = aws_iam_role.alertmanager.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "PublishAlarm"
      Effect   = "Allow"
      Action   = "sns:Publish"
      Resource = aws_sns_topic.alarm.arn
    }]
  })
}
