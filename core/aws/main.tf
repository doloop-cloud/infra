# ------------------------------------------------------------
# core/aws 루트 모듈
# - 실제 리소스는 ./modules/network 안에서 만들고, 여기서는 호출만 한다
# - namespace(= "doloop-dr")를 넘겨서 모든 이름 앞에 붙인다
# ------------------------------------------------------------
module "network" {
  source    = "./modules/network" # 네트워크 모듈 위치
  namespace = local.namespace     # 이름 접두어 (locals.tf 의 값)
}