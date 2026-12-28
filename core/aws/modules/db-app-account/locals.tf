locals {
  namespace = var.namespace

  # 앱(was)이 쓰는 DB 계정. 관리자 계정(dbadmin)은 앱에 주지 않는다
  app_account = {
    username         = "petclinic" # bootstrap-DB/k8s/config.env 의 APP_USER 와 같은 이름
    password_version = 1           # 올리면 비밀번호 교체 (교체 후 복제 연결 Job 을 다시 돌려 RDS 에 반영한다)
  }

  # → doloop-dr-mysql-main-app. 값 형식: {"username": "...", "password": "..."}
  secret = {
    name = "${local.namespace}-mysql-main-app"
  }
}
