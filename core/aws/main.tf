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

  # RDS 가 VPN 을 통해 Azure MySQL 에 접속하여 Binlog 를 가져온다
  # Azure MySQL Flexible Server 의 위임 서브넷 대역
  replication_source_cidrs = ["10.0.4.0/24"]

  # Failback 시 Azure MySQL 의 RDS 접속을 허용한다
  # 역방향 복제 전 ["10.0.4.0/24"] 로 변경한다
  failback_client_cidrs = []
}

module "monitoring" {                #모니터링 모듈 호출
  source    = "./modules/monitoring" #모니터링 모듈 위치
  namespace = local.namespace        #모니터링 모듈에 namespace 전달

  eks_cluster_name = module.eks.cluster.name #모니터링 모듈에 EKS 클러스터 이름 전달
  rds_instance_id  = module.rds.mysql.name   #알람을 걸 RDS 이름 전달
  #-------------------------------------------------수정---------
  alert_email = local.alert_email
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

# 앱(was) 전용 DB 계정 비밀번호 (RDS 용). Azure 와 다른 값이다
module "db_app_account" {
  source    = "./modules/db-app-account"
  namespace = local.namespace
}

# EKS 안의 External Secrets 가 Secrets Manager 를 읽을 권한. 프로그램 설치는 k8s 저장소(argocd/aws/external-secrets.yaml)
module "external_secrets" {
  source    = "./modules/external-secrets"
  namespace = local.namespace

  cluster_name = module.eks.cluster.name

  # 여기 적은 시크릿만 읽을 수 있다
  secret_arns = {
    rds_admin = module.rds.admin_password_secret.arn # RDS 관리자 시크릿. 복제 연결 Job(bootstrap-DB)이 External Secrets 로 받아 쓴다

    rds_app = module.db_app_account.secret.arn # was 전용 계정. was 와 복제 연결 Job 이 쓴다

    # Azure 복제 계정. core/azure(db-repl-account 모듈)가 만든다 → 다른 스택이라 이름으로 집는다
    # Secrets Manager ARN 은 이름 뒤에 임의 6글자(-XXXXXX)가 붙어서 ?????? 로 받는다
    azure_repl = "arn:aws:secretsmanager:${local.aws_region}:${data.aws_caller_identity.current.account_id}:secret:${local.namespace}-mysql-main-repl-??????"
  }
}
