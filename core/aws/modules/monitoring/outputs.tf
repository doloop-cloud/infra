output "grafana_role" {
  value = {
    name = aws_iam_role.grafana.name #Grafana 역할 이름
    arn  = aws_iam_role.grafana.arn  #Grafana 역할 ARN
  }
}


# 알림 통로(SNS). Slack 을 연결할 때 쓴다
output "alarm_topic" {
  value = {
    name = aws_sns_topic.alarm.name
    arn  = aws_sns_topic.alarm.arn
  }
}