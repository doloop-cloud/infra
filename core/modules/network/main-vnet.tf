# Vnet 1개

resource "azure_vnet" "this" {
  name                = "${local.namespace}-vnet-${local.vnet.name}"
  
  resource_group      = var.resource_group
  location            = var.location
  cidr_block          = local.vnet.cidr_block # 예: ["10.0.0.0/16"], 리스트 형태
  tags                = var.tags
}