# VPC (CI/CD 로 만들어지는지 확인용. 서브넷 · NAT 는 다음 단계에서 모듈에 추가한다)
module "network" {
  source = "./modules/network"

  namespace = local.namespace
}
