# 이름 접두어 (예: "doloop-dr")
variable "namespace" {
  type = string
}

# 관리 ID 를 넣을 리소스 그룹 (core/azure/main-rg.tf)
variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

# Azure 는 default_tags 가 없어 리소스마다 넣는다
variable "tags" {
  type = map(string)
}

# AKS 가 파드 토큰을 발급하는 주소. 이 주소가 발급한 토큰만 믿는다
variable "oidc_issuer_url" {
  type = string
}
