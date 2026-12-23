# [이 파일이 하는 일] 지금 사용 중인 AWS 계정 번호를 가져온다 (SNS 권한을 우리 계정으로 제한할 때 쓴다)
data "aws_caller_identity" "current" {}