# 이름 접두어 (예: "doloop-dr")
variable "namespace" {
  type = string
}

# EC2 를 둘 VPC · 서브넷 (network 모듈 출력)
variable "vpc_id" {
  type = string
}

variable "subnet_id" {
  type = string
}

# kubectl 로 관리할 클러스터 (eks 모듈 출력)
variable "cluster_name" {
  type = string
}

variable "cluster_arn" {
  type = string
}


# EKS 클러스터 보안 그룹 (private endpoint 443 을 bastion 에 열어 줄 대상)
variable "cluster_security_group_id" {
  type = string
}