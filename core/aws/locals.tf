locals {
  org     = "doloop"
  project = "dr"

  # 리소스 이름: ${local.namespace}-<종류>-<이름> (예: doloop-dr-vnet-main)
  # 하이픈을 못 쓰는 리소스(ACR · Storage Account)는 하이픈을 빼고 쓴다 (예: doloopdracr)
  namespace = "${local.org}-${local.project}"

  # DR 리전 (서울). Azure(Active)와 같은 한국에 둔다
  aws_region = "ap-northeast-2"
  # RDS 알람을 받을 이메일 (공개 저장소라 팀 공용 주소를 쓴다)
  #-------------------------------------------------수정---------
  alert_email = "gksthf6424@naver.com"
  #---------------수정----------------------------

  # AWS 는 provider default_tags 로 자동으로 붙는다. Azure 리소스는 tags = local.tags 를 직접 넣는다
  tags = {
    Organization = local.org
    Project      = local.project
    ManagedBy    = "Terraform"
    Stack        = "core/aws"
  }
}

