#
# 공통 설정
#

variable "namespace" {
  description = "리소스 이름 접두어 (doloop-dr)"
  type        = string
}

variable "resource_group_name" {
  description = "VPN 리소스를 생성할 기존 Azure Resource Group 이름"
  type        = string
}

variable "location" {
  description = "Azure 리소스를 생성할 리전"
  type        = string
}

variable "tags" {
  description = "VPN 리소스에 적용할 공통 태그"
  type        = map(string)
}

#
# Network
#

variable "vnet_name" {
  description = "GatewaySubnet 을 생성할 기존 VNet 이름"
  type        = string
}

#
# VPN Gateway
#

# Root Module 의 local.azure_vpn 설정을 전달받는다
variable "azure_vpn" {
  description = "Azure VPN Gateway 및 BGP 설정"

  type = object({
    subnet_name   = string
    subnet_cidr   = string
    sku           = string
    vpn_type      = string
    generation    = string
    active_active = bool
    bgp_enabled   = bool
    asn           = number
  })
}

#
# BGP
#

# Gateway 인스턴스별 AWS VPN 터널 내부 주소 대역
variable "tunnel_inside_cidrs" {
  description = "VPN Connection 별 터널 내부 BGP CIDR 목록"
  type        = map(list(string))

  # Active-Active 구성은 인스턴스 2개와 각 인스턴스별 터널 2개가 필요하다
  validation {
    condition = (
      toset(keys(var.tunnel_inside_cidrs)) == toset(["01", "02"]) &&
      alltrue([
        for cidrs in values(var.tunnel_inside_cidrs) :
        length(cidrs) == 2
      ])
    )

    error_message = "01, 02 Gateway 인스턴스마다 터널 CIDR 2개가 필요합니다."
  }

  # 동일한 VGW 에 연결되는 VPN 터널은 서로 다른 내부 CIDR 을 사용해야 한다
  validation {
    condition = (
      length(distinct(flatten(values(var.tunnel_inside_cidrs)))) ==
      length(flatten(values(var.tunnel_inside_cidrs)))
    )

    error_message = "VPN 터널 내부 CIDR 은 서로 중복될 수 없습니다."
  }

  # Azure 가 지원하는 APIPA 범위와 AWS 터널의 /30 네트워크 주소를 검증한다
  validation {
    condition = alltrue([
      for cidr in flatten(values(var.tunnel_inside_cidrs)) :
      try(
        can(regex("^169\\.254\\.(21|22)\\.[0-9]+/30$", cidr)) &&
        cidr == "${cidrhost(cidr, 0)}/30",
        false
      )
    ])

    error_message = "169.254.21.0/24 또는 169.254.22.0/24 범위의 유효한 /30 네트워크 주소를 입력해야 합니다."
  }
}