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