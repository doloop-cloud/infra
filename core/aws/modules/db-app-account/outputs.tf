# 시크릿 이름과 ARN. 값은 내보내지 않는다
output "secret" {
  value = {
    name     = local.secret.name
    arn      = aws_secretsmanager_secret.this.arn
    username = local.app_account.username
  }
}
