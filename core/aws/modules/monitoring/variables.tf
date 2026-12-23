variable "namespace" {
  description = "리소스 이름 접두사 (예: doloop-dr)"
  type        = string
}

variable "eks_cluster_name" {
  description = "Grafana 가 설치된 EKS 클러스터 이름 (Pod Identity 연결 대상)"
  #설명
  type = string
  #문자열 타입
}



# 알람을 걸 RDS 이름을 밖에서 받는다
variable "rds_instance_id" {
  description = "알람을 걸 RDS 이름 (예: doloop-dr-mysql-main)"
  type        = string
}

# 알람을 받을 이메일
variable "alert_email" {
  description = "RDS 알람을 받을 이메일 주소"
  type        = string
}