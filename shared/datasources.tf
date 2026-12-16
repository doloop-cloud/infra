# global 이 만든 이미지 push 용 AWS 역할
data "aws_iam_role" "release" {
  name = local.release.aws_role_name
}

# global 이 만든 이미지 push 용 Azure 관리 ID
data "azurerm_user_assigned_identity" "release" {
  name                = local.release.azure_identity_name
  resource_group_name = local.release.azure_identity_rg
}
