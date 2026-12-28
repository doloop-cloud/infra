variable "namespace" {
  description = "리소스 이름 접두사 (예: doloop-dr)"
  type        = string
}

variable "cluster_name" {
  description = "External Secrets 가 설치될 EKS 클러스터 이름"
  type        = string
}

variable "secret_arns" {
  description = "읽기를 허용할 Secrets Manager 시크릿 ARN. 키는 구분용 이름"
  type        = map(string)
}
