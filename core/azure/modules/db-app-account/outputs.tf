# Key Vault 시크릿 이름. 값은 내보내지 않는다
output "secret" {
  value = {
    name     = local.secret.name
    username = local.app_account.username
  }
}
