output "mysql" {
  value = {
    id   = aws_db_instance.this.identifier
    name = aws_db_instance.this.identifier
    # 접속에 쓰는 서버 주소 (포트 제외)
    fqdn        = aws_db_instance.this.address
    port        = aws_db_instance.this.port
    admin_login = aws_db_instance.this.username
  }
}

output "database" {
  value = {
    name = aws_db_instance.this.db_name
  }
}

output "security_group" {
  value = {
    id = aws_security_group.this.id
  }
}

# 관리자 계정 시크릿 (이름은 AWS 가 정한다). 값은 {"username": "...", "password": "..."} 형식의 JSON
output "admin_password_secret" {
  value = {
    arn = aws_db_instance.this.master_user_secret[0].secret_arn
  }
}
