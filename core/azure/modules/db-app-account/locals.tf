locals {
  namespace    = var.namespace
  tags         = var.tags
  key_vault_id = var.key_vault_id

  # 앱(was)이 쓰는 DB 계정. 관리자 계정(dbadmin)은 앱에 주지 않는다
  # DB 안에 계정을 등록하는 일은 k8s 저장소의 Job(addon/db-account/azure)이 한다
  # 계정은 RDS 로 복제되지 않는다 (RDS 복제 필터 mysql.%) → RDS 에는 다른 비밀번호로 따로 만든다
  app_account = {
    username         = "petclinic" # k8s 저장소 Job 의 SQL 과 같은 이름
    password_version = 1           # 올리면 비밀번호 교체 (교체 후 Azure Job 을 다시 돌리고 AKS 의 was 를 재시작한다)
  }

  # 시크릿 이름 → doloop-dr-mysql-main-app (AWS Secrets Manager 도 같은 이름을 쓴다. 비밀번호만 다르다)
  # 값 형식: {"username": "...", "password": "..."}
  secret = {
    name = "${local.namespace}-mysql-${var.mysql_name}-app"
  }
}
