# 두 금고의 시크릿 이름 (같은 이름). 값은 내보내지 않는다
output "secret" {
  value = {
    name     = local.secret.name
    username = local.repl_account.username
  }
}
