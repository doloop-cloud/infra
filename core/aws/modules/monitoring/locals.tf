# ============================================================
# [이 파일이 하는 일] monitoring 모듈에서 쓰는 설정값 모음
# ============================================================
locals {
  namespace = var.namespace

  grafana = {
    k8s_namespace   = "monitoring"         #Grafana가 설치된 K8s 네임스페이스
    service_account = "monitoring-grafana" #Pod의 신분증 이름
  }

  rds_log_group_prefix = "/aws/rds/instance/${local.namespace}-mysql-" #로그 그룹 이름 앞부분

  # ----------------------------------------------------------
  # RDS 메트릭 알람 기준 (12개)
  # threshold = 기준 숫자, periods = 5분씩 몇 번 연속이면 알릴지 (3 = 15분)
  # ----------------------------------------------------------
  rds_alarms = {
    # 디스크: 전체 20GiB 중 남은 용량 (단위: 바이트)
    storage-warning = {
      description         = "[주의] RDS 디스크를 70% 이상 사용했습니다 (남은 용량 6GiB 이하)"
      metric_name         = "FreeStorageSpace"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 6 * 1024 * 1024 * 1024
      periods             = 3
    }
    storage-critical = {
      description         = "[위험] RDS 디스크를 80% 이상 사용했습니다 (남은 용량 4GiB 이하)"
      metric_name         = "FreeStorageSpace"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 4 * 1024 * 1024 * 1024
      periods             = 3
    }

    # 메모리: 전체 2GiB 중 남은 메모리 (단위: 바이트)
    memory-warning = {
      description         = "[주의] RDS 메모리를 80% 이상 사용했습니다 (남은 메모리 410MiB 이하)"
      metric_name         = "FreeableMemory"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 410 * 1024 * 1024
      periods             = 3
    }
    memory-critical = {
      description         = "[위험] RDS 메모리를 90% 이상 사용했습니다 (남은 메모리 205MiB 이하)"
      metric_name         = "FreeableMemory"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 205 * 1024 * 1024
      periods             = 3
    }

    # 연결 수: 최대 150개로 가정했다. 실제 max_connections 를 확인하면 숫자를 고친다
    connections-warning = {
      description         = "[주의] RDS 연결 수가 최대치의 70% 이상입니다 (105개)"
      metric_name         = "DatabaseConnections"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 105
      periods             = 3
    }
    connections-critical = {
      description         = "[위험] RDS 연결 수가 최대치의 80% 이상입니다 (120개)"
      metric_name         = "DatabaseConnections"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 120
      periods             = 3
    }

    # CPU 사용률 (단위: %)
    cpu-warning = {
      description         = "[주의] RDS CPU 사용률이 70% 이상입니다"
      metric_name         = "CPUUtilization"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 70
      periods             = 3
    }
    cpu-critical = {
      description         = "[위험] RDS CPU 사용률이 80% 이상입니다"
      metric_name         = "CPUUtilization"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 80
      periods             = 3
    }

    # CPU 크레딧: 다 쓰면 느려지거나 추가 비용이 나온다
    cpu-credit-low = {
      description         = "[주의] RDS CPU 크레딧이 50 이하입니다"
      metric_name         = "CPUCreditBalance"
      comparison_operator = "LessThanOrEqualToThreshold"
      threshold           = 50
      periods             = 3
    }

    # 복제 지연 (단위: 초). Azure 와 복제가 연결된 뒤부터 작동한다
    replica-lag-warning = {
      description         = "[주의] RDS 복제가 30분 이상 늦습니다"
      metric_name         = "ReplicaLag"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 30 * 60
      periods             = 3
    }
    replica-lag-critical = {
      description         = "[위험] RDS 복제가 1시간 이상 늦습니다"
      metric_name         = "ReplicaLag"
      comparison_operator = "GreaterThanOrEqualToThreshold"
      threshold           = 1 * 60 * 60
      periods             = 3
    }

    # 복제 중단: 복제가 멈추면 ReplicaLag 가 -1 이 된다. 30분(5분 x 6번) 계속되면 알린다
    replica-stopped = {
      description         = "[위험] RDS 복제가 30분 동안 멈춰 있습니다"
      metric_name         = "ReplicaLag"
      comparison_operator = "LessThanThreshold"
      threshold           = 0
      periods             = 6
    }
  }

  # ----------------------------------------------------------
  # RDS 로그 알람 기준 (2개)
  # threshold = 5분 동안 몇 건 이상이면 알릴지
  # ----------------------------------------------------------
  rds_log_alarms = {
    error-log = {
      description = "RDS 에러 로그가 5분 동안 1건 이상 나왔습니다"
      log_type    = "error"
      pattern     = "\"[ERROR]\"" # 안내나 경고는 빼고 [ERROR] 만 센다
      threshold   = 1
    }
    slow-query = {
      description = "RDS 느린 쿼리(1초 이상)가 5분 동안 20건 이상 나왔습니다"
      log_type    = "slowquery"
      pattern     = "\"Query_time\"" # 느린 쿼리 하나마다 한 번 나오는 글자
      threshold   = 20
    }
  }

  yace = {
    k8s_namespace   = "monitoring"
    service_account = "yace"
  }

  alertmanager = {
    k8s_namespace   = "monitoring"
    service_account = "monitoring-kube-prometheus-alertmanager" # kube-prometheus-stack 이 만드는 이름
  }
}
