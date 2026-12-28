# Azure 는 default_tags 가 없어 리소스마다 넣는다 (AWS 는 provider default_tags 로 붙는다)
variable "tags" {
  type = map(string)
}

# 비밀번호를 넣을 Key Vault (module.platform.key_vault.id)
variable "key_vault_id" {
  type = string
}

# 계정을 만들 MySQL 서버 이름 (module.mysql.mysql.name = doloop-dr-mysql-main). 접두어가 이미 들어 있어 시크릿 이름 앞에 그대로 쓴다
variable "mysql_name" {
  type = string
}

# DB 계정 이름. 운영과 dev 가 서로 다른 계정을 쓴다
variable "username" {
  type    = string
  default = "petclinic"
}

# 시크릿 이름의 끝부분 (app → doloop-dr-mysql-main-app, app-dev → doloop-dr-mysql-main-app-dev)
variable "secret_suffix" {
  type    = string
  default = "app"
}
