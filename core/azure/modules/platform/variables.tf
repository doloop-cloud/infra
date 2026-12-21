# 이름 접두어 (예: "doloop-dr")
variable "namespace" {
  type = string
}

# 클러스터 · 관리 ID 를 넣을 리소스 그룹 (core/azure/main-rg.tf)
variable "resource_group_name" {
  type = string
}

# azapi 는 리소스 그룹을 이름이 아니라 ID(parent_id)로 받는다
variable "resource_group_id" {
  type = string
}

variable "location" {
  type = string
}

variable "tags" {
  type = map(string)
}

# ===== network 모듈 출력에서 받는 값 =====

# 클러스터 관리 ID 에 Network Contributor 를 줄 범위
variable "vnet_id" {
  type = string
}

variable "api_server_subnet_id" {
  type = string
}

variable "system_node_subnet_id" {
  type = string
}

variable "user_node_subnet_id" {
  type = string
}

# ===== 클러스터 내부 가상 대역 (core/azure/locals.tf 의 aks_network) =====

variable "service_cidr" {
  type = string
}

variable "dns_service_ip" {
  type = string
}