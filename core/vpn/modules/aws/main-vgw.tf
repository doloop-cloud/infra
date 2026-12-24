#
# Virtual Private Gateway
#

# 기존 DR VPC 에 VPN Gateway 를 연결한다
# 두 개의 Site-to-Site VPN Connection 이 하나의 VGW 를 공유한다
resource "aws_vpn_gateway" "this" {
  vpc_id          = local.vpc_id
  amazon_side_asn = local.aws_vpn.asn

  tags = {
    Name = "${local.namespace}-vgw-main"
  }
}