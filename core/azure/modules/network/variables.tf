variable "namespace" {
  description = "리소스 이름 접두사 (예: doloop-dr)"
  type        = string
}

variable "resource_group_name" {
  description = "VNet 을 만들 리소스 그룹 이름 (루트에서 만든다)"
  type        = string
}

variable "location" {
  description = "리전 (예: koreacentral)"
  type        = string
}

variable "tags" {
  description = "공통 태그 (Azure 는 default_tags 가 없어 리소스마다 넣는다)"
  type        = map(string)
  default     = {}
}
