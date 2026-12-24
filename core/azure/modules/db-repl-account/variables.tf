# 이름 접두어 (예: "doloop-dr")
variable "namespace" {
  type = string
}

# Azure 는 default_tags 가 없어 리소스마다 넣는다 (AWS 는 provider default_tags 로 붙는다)
variable "tags" {
  type = map(string)
}

# 비밀번호를 넣을 Key Vault (module.platform.key_vault.id)
variable "key_vault_id" {
  type = string
}

# 계정을 만들 MySQL 서버 이름 (module.mysql.mysql.name). 시크릿 이름에 쓴다
variable "mysql_name" {
  type = string
}
