# 이름 접두어 (예: "doloop-dr")
variable "namespace" {
  type = string
}

# 클러스터가 쓸 서브넷 ID 목록 (private-2a, private-2c)
variable "subnet_ids" {
  type = list(string)
}