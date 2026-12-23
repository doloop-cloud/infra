# ============================================================
# [이 파일이 하는 일] RDS 에 문제가 생기면 알림을 보낸다 (모두 15개)
#
# 1. 메트릭 알람 12개: 디스크, 메모리, 연결 수, CPU, CPU 크레딧, 복제
# 2. 로그 알람 2개: 에러 로그, 느린 쿼리
# 3. RDS 이벤트 1개: 재시작, 장애, 디스크 부족
#
# 모두 SNS 로 모이고, SNS 에 등록된 이메일로 전달된다
# 기준 숫자는 locals.tf 에 있다
# ============================================================

# ------------------------------------------------------------
# 알림 통로 (SNS)
# ------------------------------------------------------------

# 암호화하지 않는 이유: AWS 기본 키(alias/aws/sns)로 암호화하면 CloudWatch 알람이 보내지 못한다
# 알림에는 메트릭 이름과 값만 들어가고 비밀 정보는 없다
#trivy:ignore:AVD-AWS-0095
resource "aws_sns_topic" "alarm" {
  name = "${local.namespace}-sns-alarm" # doloop-dr-sns-alarm

  tags = {
    Name = "${local.namespace}-sns-alarm"
  }
}

# 이 통로에 알림을 넣을 수 있는 서비스: CloudWatch 알람, RDS 이벤트 (우리 계정 것만)
resource "aws_sns_topic_policy" "alarm" {
  arn = aws_sns_topic.alarm.arn

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "AllowAlarmPublish"
      Effect = "Allow"
      Principal = {
        Service = ["cloudwatch.amazonaws.com", "events.rds.amazonaws.com"]
      }
      Action   = "sns:Publish"
      Resource = aws_sns_topic.alarm.arn
      Condition = {
        StringEquals = {
          "aws:SourceAccount" = data.aws_caller_identity.current.account_id
        }
      }
    }]
  })
}

# ------------------------------------------------------------
# 1. 메트릭 알람: locals.tf 의 rds_alarms 목록만큼 만든다 (12개)
# ------------------------------------------------------------
resource "aws_cloudwatch_metric_alarm" "rds" {
  for_each = local.rds_alarms

  alarm_name        = "${local.namespace}-alarm-rds-${each.key}" # 예: doloop-dr-alarm-rds-cpu-warning
  alarm_description = each.value.description                     # 메일에 같이 나오는 설명

  # 무엇을 볼지
  namespace   = "AWS/RDS"
  metric_name = each.value.metric_name
  dimensions = {
    DBInstanceIdentifier = var.rds_instance_id # 우리 RDS 만 본다
  }

  # 언제 알릴지: 5분 평균이 periods 번 연속으로 기준을 벗어나면
  statistic           = "Average"
  period              = 300
  evaluation_periods  = each.value.periods
  comparison_operator = each.value.comparison_operator
  threshold           = each.value.threshold

  # 어디로 알릴지
  alarm_actions = [aws_sns_topic.alarm.arn] # 문제가 생겼을 때
  ok_actions    = [aws_sns_topic.alarm.arn] # 정상으로 돌아왔을 때

  tags = {
    Name = "${local.namespace}-alarm-rds-${each.key}"
  }
}

# ------------------------------------------------------------
# 2. 로그 알람: locals.tf 의 rds_log_alarms 목록만큼 만든다 (2개)
# ------------------------------------------------------------

# 로그에서 특정 글자가 나온 횟수를 숫자(메트릭)로 바꾼다
resource "aws_cloudwatch_log_metric_filter" "rds" {
  for_each = local.rds_log_alarms

  name           = "${local.namespace}-logfilter-rds-${each.key}"
  log_group_name = "/aws/rds/instance/${var.rds_instance_id}/${each.value.log_type}"
  pattern        = each.value.pattern # 세려는 글자

  metric_transformation {
    namespace = "${local.namespace}/RDS"
    name      = each.key
    value     = "1" # 한 줄 나올 때마다 1건
  }
}

# 5분 동안 센 횟수가 기준 이상이면 알린다
resource "aws_cloudwatch_metric_alarm" "rds_log" {
  for_each = local.rds_log_alarms

  alarm_name        = "${local.namespace}-alarm-rds-${each.key}"
  alarm_description = each.value.description

  namespace   = aws_cloudwatch_log_metric_filter.rds[each.key].metric_transformation[0].namespace
  metric_name = aws_cloudwatch_log_metric_filter.rds[each.key].metric_transformation[0].name

  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  threshold           = each.value.threshold
  treat_missing_data  = "notBreaching" # 로그가 없으면 정상으로 본다

  alarm_actions = [aws_sns_topic.alarm.arn]

  tags = {
    Name = "${local.namespace}-alarm-rds-${each.key}"
  }
}

# ------------------------------------------------------------
# 3. RDS 이벤트: AWS 가 알려주는 재시작, 장애, 디스크 부족
# ------------------------------------------------------------
resource "aws_db_event_subscription" "rds" {
  name      = "${local.namespace}-rds-event"
  sns_topic = aws_sns_topic.alarm.arn

  source_type = "db-instance"
  source_ids  = [var.rds_instance_id] # 우리 RDS 만

  event_categories = [
    "availability", # 재시작, 중지 등
    "failure",      # 장애
    "low storage",  # 디스크 부족
  ]

  # RDS 가 SNS 에 보낼 수 있게 허용한 뒤에 만든다
  depends_on = [aws_sns_topic_policy.alarm]

  tags = {
    Name = "${local.namespace}-rds-event"
  }
}

# 알림을 받을 이메일. 만들면 확인 메일이 가고, 받은 사람이 Confirm 을 눌러야 알림이 온다
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alarm.arn
  protocol  = "email"
  endpoint  = var.alert_email
}