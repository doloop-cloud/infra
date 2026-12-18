# ------------------------------------------------------------
# core/aws 루트 모듈
# - 실제 리소스는 ./modules/network 안에서 만들고, 여기서는 호출만 한다
# - namespace(= "doloop-dr")를 넘겨서 모든 이름 앞에 붙인다
# ------------------------------------------------------------
module "network" {
  source    = "./modules/network" # 네트워크 모듈 위치
  namespace = local.namespace     # 이름 접두어 (locals.tf 의 값)
}

module "eks" {
  source    = "./modules/eks"
  namespace = local.namespace

  # 노드 · 파드가 들어갈 private 서브넷 2개 (network 모듈 출력에서 꺼냄)
  subnet_ids = [
    module.network.subnet["private-2a"].id,
    module.network.subnet["private-2c"].id,
  ]
}