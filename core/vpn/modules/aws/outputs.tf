#
# Virtual Private Gateway
#

output "gateway" {
  value = {
    id  = aws_vpn_gateway.this.id
    asn = aws_vpn_gateway.this.amazon_side_asn
  }
}

#
# Customer Gateway
#

output "customer_gateways" {
  value = {
    for key, cgw in aws_customer_gateway.this :
    key => {
      id         = cgw.id
      ip_address = cgw.ip_address
    }
  }
}

#
# VPN Connection
#

output "vpn_connections" {
  value = {
    for key, vpn in aws_vpn_connection.this :
    key => vpn.id
  }
}

#
# VPN Tunnel
#

# Azure Local Network Gateway 와 VPN Connection 생성에 필요한 터널 정보
# VGW Inside Address 는 AWS 측, CGW Inside Address 는 Azure 측 BGP 주소다
output "tunnels" {
  value = merge([
    for key, vpn in aws_vpn_connection.this : {
      "${key}-1" = {
        public_ip    = vpn.tunnel1_address
        aws_bgp_ip   = vpn.tunnel1_vgw_inside_address
        azure_bgp_ip = vpn.tunnel1_cgw_inside_address
      }

      "${key}-2" = {
        public_ip    = vpn.tunnel2_address
        aws_bgp_ip   = vpn.tunnel2_vgw_inside_address
        azure_bgp_ip = vpn.tunnel2_cgw_inside_address
      }
    }
  ]...)
}

#
# Pre-Shared Key
#

# PSK 는 일반 터널 정보와 분리하여 Azure Connection 모듈에 전달한다
# CLI 출력 및 Plan 에서 민감한 값이 노출되지 않도록 설정한다
output "tunnel_psks" {
  sensitive = true

  value = merge([
    for key, vpn in aws_vpn_connection.this : {
      "${key}-1" = vpn.tunnel1_preshared_key
      "${key}-2" = vpn.tunnel2_preshared_key
    }
  ]...)
}