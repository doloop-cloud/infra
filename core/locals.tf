locals {
  location = "koreacentral"

  tags = {
    Organization = ""
    Project      = ""
    Environment  = var.env
    ManagedBy    = "Terraform"
  }
}