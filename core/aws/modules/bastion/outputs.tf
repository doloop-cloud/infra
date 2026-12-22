output "instance" {
  value = {
    id         = aws_instance.this.id
    private_ip = aws_instance.this.private_ip
    public_ip  = aws_eip.this.public_ip # SSH 접속 주소
  }
}

output "role" {
  value = {
    name = aws_iam_role.this.name
    arn  = aws_iam_role.this.arn
  }
}

# RDS 보안 그룹에서 이 SG 를 허용할 때 사용
output "security_group_id" {
  value = aws_security_group.this.id
}