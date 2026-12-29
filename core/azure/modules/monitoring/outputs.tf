# k8s 저장소 values-azure.yaml 의 Grafana 서비스 계정 annotation 에 넣는 값
output "grafana_identity" {
  value = {
    name      = azurerm_user_assigned_identity.grafana.name
    client_id = azurerm_user_assigned_identity.grafana.client_id
  }
}


# k8s 저장소 values-azure.yaml 의 AWS_ROLE_ARN 에 넣는 값
output "grafana_aws_role_arn" {
  value = aws_iam_role.grafana.arn
}