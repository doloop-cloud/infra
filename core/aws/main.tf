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

module "rds" {
  source    = "./modules/rds"
  namespace = local.namespace

  vpc_id = module.network.vpc.id

  # DB 전용 서브넷 2개 (인터넷 경로 없음)
  subnet_ids = [
    module.network.subnet["db-2a"].id,
    module.network.subnet["db-2c"].id,
  ]

  # EKS 노드 · 파드에서만 3306 접속 허용
  client_security_group_ids = {
    eks = module.eks.cluster.security_group_id
  }

  # Azure 복제를 붙일 때 replication_source_cidrs 에 Azure Private Endpoint 서브넷 대역을 넣는다
}

module "monitoring" {                #모니터링 모듈 호출
  source    = "./modules/monitoring" #모니터링 모듈 위치
  namespace = local.namespace        #모니터링 모듈에 namespace 전달

  eks_cluster_name = module.eks.cluster.name #모니터링 모듈에 EKS 클러스터 이름 전달
  rds_instance_id  = module.rds.mysql.name   #알람을 걸 RDS 이름 전달
  #-------------------------------------------------수정---------
  alert_email      = local.alert_email
}

module "bastion" {
  source    = "./modules/bastion"
  namespace = local.namespace

  vpc_id    = module.network.vpc.id
  subnet_id = module.network.subnet["public-2a"].id # SSH 접속용 public 서브넷

  cluster_name              = module.eks.cluster.name
  cluster_arn               = module.eks.cluster.arn
  cluster_security_group_id = module.eks.cluster.security_group_id
}

