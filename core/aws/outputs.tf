# 네트워크 모듈의 출력(vpc, subnet)을 통째로 밖으로 내보낸다
# → 다른 스택(EKS 등)이 VPC ID, 서브넷 ID 를 가져다 쓸 수 있다
output "network" {
  value = module.network
}

output "eks" {
  value = module.eks
}