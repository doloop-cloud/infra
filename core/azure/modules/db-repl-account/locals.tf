locals {
  namespace    = var.namespace
  tags         = var.tags
  key_vault_id = var.key_vault_id

  repl_account = {
    username = "repl_user" # k8s 저장소 Job(addon/db-account/azure), bootstrap-DB/k8s/config.env 와 같은 이름

    # 올리면 비밀번호가 바뀐다. RDS 에 등록된 복제 설정은 저절로 바뀌지 않으니, 복제를 다시 연결할 때만 올린다
    password_version = 1
  }

  # 두 금고에 같은 이름으로 넣는다 → doloop-dr-mysql-main-repl
  secret = {
    name = "${local.namespace}-mysql-${var.mysql_name}-repl"
  }
}
