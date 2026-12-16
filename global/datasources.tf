# gallery-eks global 이 만든 GitHub Actions OIDC provider (계정에 하나만 만들 수 있다)
data "aws_iam_openid_connect_provider" "github" {
  url = local.github.oidc_url
}

data "aws_iam_policy" "readonly" {
  name = "ReadOnlyAccess"
}

data "azurerm_subscription" "current" {}
