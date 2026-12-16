locals {
  org     = "doloop"
  project = "dr"

  # 리소스 이름: ${local.namespace}-<종류>-<이름> (예: doloop-dr-vnet-main)
  # 하이픈을 못 쓰는 리소스(ACR · Storage Account)는 하이픈을 빼고 쓴다 (예: doloopdracr)
  namespace = "${local.org}-${local.project}"

  # DR 리전 (도쿄)
  aws_region = "ap-northeast-1"

  # Active 리전 (한국 중부)
  azure_location = "koreacentral"

  # AWS 는 provider default_tags 로 자동으로 붙는다. Azure 리소스는 tags = local.tags 를 직접 넣는다
  tags = {
    Organization = local.org
    Project      = local.project
    ManagedBy    = "Terraform"
    Stack        = "global"
  }

  # bootstrap 이 만든 state 버킷. plan 역할이 state 를 읽을 수 있게 한다
  tfstate_bucket = "doloop-dr-tfstate-cloud"

  github = {
    owner    = "doloop-cloud"
    owner_id = "363945043"
    oidc_url = "https://token.actions.githubusercontent.com"

    repo_ids = {
      infra = "1497827117"
      app   = "1497820939"
    }
  }

  # GitHub Actions 가 OIDC 로 로그인할 CI 자격 증명 (apply 용은 bootstrap 이 만든다)
  # key 가 AWS 역할 · Azure 관리 ID 이름 끝에 붙는다
  # subject 는 불변 형식이고, Azure federated credential 은 와일드카드가 안 되므로 정확히 적는다
  ci = {
    # infra plan: dev → main PR 에서 바뀐 스택을 plan 한다 (읽기 전용)
    plan = {
      subject = "repo:${local.github.owner}@${local.github.owner_id}/infra@${local.github.repo_ids.infra}:environment:plan"
    }

    # app 이미지 push: main 병합 시 ECR · ACR 에 이미지를 올린다 (push 권한: ECR 은 shared, ACR AcrPush 는 bootstrap 이 로컬에서 할당)
    release = {
      subject = "repo:${local.github.owner}@${local.github.owner_id}/app@${local.github.repo_ids.app}:environment:release"
    }
  }
}
