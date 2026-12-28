locals {
  namespace = var.namespace

  vpc_id                    = var.vpc_id
  subnet_ids                = var.subnet_ids
  client_security_group_ids = var.client_security_group_ids
  replication_source_cidrs  = var.replication_source_cidrs
  failback_client_cidrs     = var.failback_client_cidrs

  mysql = {
    name = "main"
    port = 3306

    # 복제본이므로 원본(Azure MySQL)과 같은 메이저 버전을 쓴다. 마이너 버전은 AWS 가 고른다
    version                = "8.4"
    parameter_group_family = "mysql8.4"

    # t = Burstable(평소엔 적게 쓰다가 필요할 때 순간적으로 CPU 를 더 쓰는 저가형), t4g.small = 2 vCPU / 2GiB
    instance_class = "db.t4g.small"

    storage_type        = "gp3"
    storage_size_gb     = 20
    storage_max_size_gb = 100 # 용량이 부족해지면 여기까지 자동으로 늘린다

    # true 면 다른 가용 영역에 대기 서버를 하나 더 둔다 (비용 약 2배). 평소엔 복제만 받으므로 끈다
    multi_az = false

    backup_retention_days = 7
    deletion_protection   = true # 삭제하려면 먼저 false 로 apply 해야 한다

    admin_login = "dbadmin" # 생성 후 변경 불가 (바꾸면 서버가 새로 만들어진다)

    parameters = {
      require_secure_transport = "1"    # TLS 연결만 허용
      slow_query_log           = "1"    # 슬로 쿼리 로그 기록
      long_query_time          = "1"    # 1초 넘게 걸린 쿼리를 슬로 쿼리로 본다 (기본 10초)
      log_output               = "FILE" # CloudWatch 로 보내려면 테이블이 아니라 파일에 남겨야 한다
      character_set_server     = local.database.charset
      collation_server         = local.database.collation

      # 복제 (Azure → RDS)
      # Azure 전용 관리 테이블(mysql.__ 로 시작)은 RDS 에 없어서, 받으면 복제가 멈춘다 → 받지 않는다
      # 이름은 AWS 표기대로 하이픈을 쓴다. 값에 쉼표를 쓰면 안 된다 (쉼표는 여러 항목 구분용)
      # TODO: RDS 가 이 값을 거부해서(InvalidParameterValue) 꺼 둔다. Azure 복제를 연결하기 전에 RDS 가 받는 표기를 확인해 다시 켠다
      # "replicate-wild-ignore-table" = "mysql.__%"
      # TODO: dev DB(schedule_dev)도 받지 않게 한다. 첫 복제는 schedule 만 덤프하므로, 막지 않으면 RDS 에 없는 DB 의 변경이 넘어와 복제가 멈춘다
      # RDS 가 값을 받는지 확인한 뒤, 복제를 연결하기 전에 켠다
      # "replicate-ignore-db" = "schedule_dev"
      replica_parallel_workers      = "4" # 변경을 4개 스레드가 나눠 적용 (8.4 기본값과 같지만 의도를 드러내려고 적음)
      replica_preserve_commit_order = "1" # 나눠 적용해도 Azure 커밋 순서대로 완료 처리
    }
  }

  database = {
    name = "schedule" # Azure 와 같은 이름. 테이블과 데이터는 복제로 들어온다

    # utf8mb4 = 이모지까지 저장되는 UTF-8
    # 0900_ai_ci = 문자열 비교 시 악센트(ai)와 대소문자(ci)를 구분하지 않는다 (예: "Abc" = "abc")
    charset   = "utf8mb4"
    collation = "utf8mb4_0900_ai_ci"
  }

  log = {
    exports        = ["error", "slowquery"] # AWS 가 정한 로그 종류 이름
    retention_days = 30
  }
}
