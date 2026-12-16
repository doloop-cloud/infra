# global 이 만든 이미지 push 용 AWS 역할
data "aws_iam_role" "release" {
  name = local.release.aws_role_name
}
