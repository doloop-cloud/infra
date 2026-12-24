#
# VPN Route Propagation
#

# VGW 가 학습한 Azure 네트워크 경로를 기존 Route Table 에 전파한다
# 현재는 RDS 가 사용하는 DB 전용 Route Table 에만 적용한다
resource "aws_vpn_gateway_route_propagation" "this" {
  for_each = local.route_table_ids

  vpn_gateway_id = aws_vpn_gateway.this.id
  route_table_id = each.value
}