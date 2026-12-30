variable "namespace" {
  description = "리소스 이름에 사용하는 공통 접두어"
  type        = string
}

variable "resource_group_name" {
  description = "관리 ID 를 만들 리소스 그룹"
  type        = string
}

variable "location" {
  description = "관리 ID 를 만들 리전"
  type        = string
}

variable "tags" {
  description = "공통 태그"
  type        = map(string)
}

variable "eks_oidc_issuer_url" {
  description = "EKS 가 파드 토큰을 발급하는 주소"
  type        = string
}

variable "mysql_dns_zone_id" {
  description = "Azure MySQL 의 Private DNS Zone ID (이 Zone 만 읽을 수 있다)"
  type        = string
}
