#
# 공통 설정
#

variable "namespace" {
  description = "리소스 이름 접두어 (doloop-dr)"
  type        = string
}

#
# Network
#

variable "vpc_id" {
  description = "Virtual Private Gateway 를 연결할 기존 VPC ID"
  type        = string
}

variable "route_table_ids" {
  description = "VPN 경로를 전파할 기존 Route Table ID 목록"
  type        = map(string)
}

#
# Azure VPN Gateway
#

# Azure VPN Gateway 의 공인 IP 를 AWS Customer Gateway 에 등록한다
variable "azure_public_ips" {
  description = "Azure VPN Gateway 인스턴스별 Public IP 목록"
  type        = map(string)
}

variable "azure_asn" {
  description = "Azure VPN Gateway 의 BGP ASN"
  type        = number
}

variable "active_active" {
  description = "Azure VPN Gateway 의 Active-Active 사용 여부"
  type        = bool
}

#
# AWS Site-to-Site VPN
#

# Root Module 의 local.aws_vpn 설정을 전달받는다
variable "aws_vpn" {
  description = "AWS Virtual Private Gateway 및 VPN Connection 설정"

  type = object({
    asn                = number
    static_routes_only = bool
    ike_versions       = list(string)
  })
}

variable "tunnel_inside_cidrs" {
  description = "VPN Connection 별 터널 내부 BGP CIDR 목록"
  type        = map(list(string))
}