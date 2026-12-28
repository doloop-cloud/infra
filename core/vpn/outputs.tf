#
# Azure VPN Gateway
#

output "azure_vpn_gateway" {
  description = "Azure VPN Gateway 정보"
  value       = module.azure.gateway
}

output "azure_public_ips" {
  description = "Azure VPN Gateway 인스턴스별 Public IP"
  value       = module.azure.public_ips
}

output "gateway_subnet" {
  description = "Azure VPN Gateway 전용 서브넷 정보"
  value       = module.azure.gateway_subnet
}

#
# AWS Site-to-Site VPN
#

output "aws_vpn_gateway" {
  description = "AWS Virtual Private Gateway 정보"
  value       = module.aws.gateway
}

output "customer_gateways" {
  description = "AWS Customer Gateway 정보"
  value       = module.aws.customer_gateways
}

output "vpn_connections" {
  description = "AWS Site-to-Site VPN Connection ID 목록"
  value       = module.aws.vpn_connections
}

#
# Azure VPN Connection
#

output "local_network_gateways" {
  description = "AWS 터널별 Azure Local Network Gateway 정보"
  value       = module.connection.local_network_gateways
}

output "azure_connections" {
  description = "Azure VPN Connection 정보"
  value       = module.connection.connections
}