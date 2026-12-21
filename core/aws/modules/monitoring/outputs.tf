output "grafana_role" {
  value = {
    name = aws_iam_role.grafana.name #Grafana 역할 이름
    arn  = aws_iam_role.grafana.arn  #Grafana 역할 ARN
  }
}