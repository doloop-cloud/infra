variable "namespace" {
  description = "리소스 이름 접두사 (예: doloop-dr)"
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

variable "oidc_issuer_url" {
  description = "AKS 가 파드 토큰을 발급하는 주소"
  type        = string
}

variable "mysql_id" {
  description = "Grafana 가 메트릭을 읽을 MySQL 서버 ID"
  type        = string
}