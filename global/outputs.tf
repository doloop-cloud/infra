# GitHub 설정에 넣을 값
#   infra Environment plan  : AWS_ROLE_ARN = aws_role_arn.plan,    AZURE_CLIENT_ID = azure_client_id.plan
#   app   Environment release: AWS_ROLE_ARN = aws_role_arn.release, AZURE_CLIENT_ID = azure_client_id.release
output "aws_role_arn" {
  value = { for k, r in aws_iam_role.ci : k => r.arn }
}

output "azure_client_id" {
  value = { for k, id in azurerm_user_assigned_identity.ci : k => id.client_id }
}

# shared 가 레지스트리 push 권한을 줄 때 쓴다
output "release_principal" {
  value = {
    aws_role_name      = aws_iam_role.ci["release"].name
    azure_principal_id = azurerm_user_assigned_identity.ci["release"].principal_id
  }
}
