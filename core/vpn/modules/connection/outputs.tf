#
# Local Network Gateway
#

# AWS 터널별 Local Network Gateway 정보
output "local_network_gateways" {
  value = {
    for key, lng in azurerm_local_network_gateway.this :
    key => {
      id   = lng.id
      name = lng.name
    }
  }
}

#
# VPN Connection
#

# VPN 연결 상태 조회 및 모니터링에 사용할 리소스 정보
# PSK 와 같은 민감한 값은 출력하지 않는다
output "connections" {
  value = {
    for key, connection in azurerm_virtual_network_gateway_connection.this :
    key => {
      id   = connection.id
      name = connection.name
    }
  }
}