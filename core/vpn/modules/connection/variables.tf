#
# 공통 설정
#

variable "namespace" {
  description = "리소스 이름 접두어 (doloop-dr)"
  type        = string
}

variable "resource_group_name" {
  description = "VPN 연결 리소스를 생성할 Azure Resource Group 이름"
  type        = string
}

variable "location" {
  description = "Azure 리소스를 생성할 리전"
  type        = string
}

variable "tags" {
  description = "VPN 연결 리소스에 적용할 공통 태그"
  type        = map(string)
}

#
# Azure VPN Gateway
#

variable "gateway_id" {
  description = "Azure VPN Gateway ID"
  type        = string
}

# Azure Gateway 인스턴스별 Custom BGP Address
variable "apipa_addresses" {
  description = "Azure VPN Gateway 인스턴스별 BGP APIPA 주소 목록"
  type        = map(list(string))
}

#
# AWS VPN Gateway
#

variable "aws_asn" {
  description = "AWS Virtual Private Gateway 의 BGP ASN"
  type        = number
}

# AWS VPN Connection 에서 생성된 터널별 공인 IP 와 내부 BGP 주소
variable "tunnels" {
  description = "AWS VPN 터널별 연결 정보"

  type = map(object({
    public_ip    = string
    aws_bgp_ip   = string
    azure_bgp_ip = string
  }))
}

# PSK 는 일반 터널 정보와 분리하여 민감한 값으로 관리한다
variable "tunnel_psks" {
  description = "AWS VPN 터널별 Pre-Shared Key"
  type        = map(string)
  sensitive   = true
}

#
# BGP
#

# AWS 가 할당한 터널 내부 IP 와 설계한 CIDR 의 일치 여부를 검증한다
variable "tunnel_inside_cidrs" {
  description = "VPN Connection 별 터널 내부 BGP CIDR 목록"
  type        = map(list(string))
}