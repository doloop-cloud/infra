# ------------------------------------------------------------
# Regional NAT Gateway
# - private 서브넷이 인터넷으로 "나가기만" 할 수 있게 해 주는 출구
#   (ECR 이미지 pull, 패키지 다운로드 등. 밖에서 안으로는 못 들어옴)
# - availability_mode = "regional" : AZ 별로 따로 안 만들고 VPC 에 1개
#   AWS 가 AZ 확장 · EIP · 경로를 알아서 관리 (서브넷 / EIP 지정 없음)
# ------------------------------------------------------------
resource "aws_nat_gateway" "this" {
  vpc_id            = aws_vpc.this.id
  availability_mode = "regional"

  tags = {
    Name = "${local.namespace}-natgw-${local.natgw.name}" # doloop-dr-natgw-main
  }

  # IGW 가 먼저 있어야 NAT 가 인터넷으로 나갈 수 있으므로 순서 지정
  depends_on = [aws_internet_gateway.this]
}