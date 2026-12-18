resource "aws_vpc" "this" {
  cidr_block = local.vpc.cidr

  # VPC 안에서 DNS 이름을 쓸 수 있게 한다 (RDS 주소 · EKS 가 필요로 한다)
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${local.namespace}-vpc-${local.vpc.name}"
  }
}
