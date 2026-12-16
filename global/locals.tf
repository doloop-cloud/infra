locals {
  org     = "doloop"
  project = "dr"

  # 리소스 이름: ${local.namespace}-<종류>-<이름> (예: doloop-dr-vnet-main)
  # 하이픈을 못 쓰는 리소스(ACR · Storage Account)는 하이픈을 빼고 쓴다 (예: doloopdracr)
  # tflint-ignore: terraform_unused_declarations
  namespace = "${local.org}-${local.project}"

  # DR 리전 (도쿄)
  aws_region = "ap-northeast-1"

  # Active 리전 (한국 중부)
  # tflint-ignore: terraform_unused_declarations
  azure_location = "koreacentral"

  # AWS 는 provider default_tags 로 자동으로 붙는다. Azure 리소스는 tags = local.tags 를 직접 넣는다
  tags = {
    Organization = local.org
    Project      = local.project
    ManagedBy    = "Terraform"
    Stack        = "global"
  }
}
