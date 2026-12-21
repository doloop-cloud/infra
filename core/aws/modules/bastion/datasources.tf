# Amazon Linux 2023 최신 AMI (x86_64, 표준판)
#   minimal · ecs 판은 이름이 al2023-ami-minimal-* / al2023-ami-ecs-* 라 제외된다
data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }
}