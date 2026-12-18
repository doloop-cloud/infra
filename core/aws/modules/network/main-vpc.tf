# ------------------------------------------------------------
# VPC + Internet Gateway
# ------------------------------------------------------------

# VPC: AWS 안의 우리 전용 네트워크 (172.16.0.0/16)
resource "aws_vpc" "this" {
  cidr_block           = local.vpc.cidr_block
  enable_dns_support   = local.vpc.enable_dns_support
  enable_dns_hostnames = local.vpc.enable_dns_hostnames

  tags = {
    Name = "${local.namespace}-vpc-${local.vpc.name}" # doloop-dr-vpc-main
  }
}

# Internet Gateway: VPC 와 인터넷을 잇는 출입문
# public 라우팅 테이블이 0.0.0.0/0 을 여기로 보낸다
resource "aws_internet_gateway" "this" {
  vpc_id = aws_vpc.this.id

  tags = {
    Name = "${local.namespace}-igw" # doloop-dr-igw
  }
}