# 이름 접두어 (예: "doloop-dr")
variable "namespace" {
  type = string
}

# MySQL · Private DNS Zone 을 넣을 리소스 그룹 (core/azure/main-rg.tf)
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

# ===== network 모듈 출력에서 받는 값 =====

# Private DNS Zone 을 연결할 VNet (module.network.vnet.id)
variable "vnet_id" {
  type = string
}

# MySQL Flexible Server 전용 위임 서브넷 (module.network.mysql_subnet.id)
variable "mysql_subnet_id" {
  type = string
}

# ===== 다른 곳에서 만든 리소스 =====

# 관리자 비밀번호를 저장할 Key Vault
# ⚠️ 아직 core/azure 에 Key Vault 가 없다. 먼저 만들어야 이 모듈을 연결할 수 있다
variable "key_vault_id" {
  type = string
}

# 슬로 쿼리 로그 · 메트릭을 보낼 Log Analytics 작업 영역. 비우면 진단 설정을 만들지 않는다
variable "log_analytics_workspace_id" {
  type    = string
  default = null
}
