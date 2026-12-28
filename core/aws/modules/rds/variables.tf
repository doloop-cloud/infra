variable "namespace" {
  description = "리소스 이름 접두사 (예: doloop-dr)"
  type        = string
}

variable "vpc_id" {
  description = "보안 그룹을 만들 VPC ID"
  type        = string
}

variable "subnet_ids" {
  description = "RDS 를 둘 프라이빗 서브넷 ID 목록 (서로 다른 가용 영역 2개 이상)"
  type        = list(string)

  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "RDS 서브넷 그룹에는 서로 다른 가용 영역의 서브넷이 2개 이상 필요하다."
  }
}

variable "client_security_group_ids" {
  description = "MySQL 접속을 허용할 보안 그룹 (예: { eks = \"sg-...\" }). 키는 구분용 이름"
  type        = map(string)
}

variable "replication_source_cidrs" {
  description = "Binlog 복제 원본인 Azure MySQL 위임 서브넷 CIDR. 비우면 복제용 아웃바운드 규칙을 만들지 않는다"
  type        = set(string)
  default     = []
}

# Failback 시 Azure MySQL 이 RDS 에 접속하여 Binlog 를 가져온다
variable "failback_client_cidrs" {
  description = "Failback 시 RDS 접속을 허용할 Azure MySQL 위임 서브넷 CIDR"
  type        = set(string)
  default     = []
}