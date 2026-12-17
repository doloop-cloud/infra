# resource group 1개 (Vnet, Subnet, NSG, Application Gateway, AKS, DB 등 모든 리소스를 담는 리소스 그룹)

module "platform" {
  source    = "./modules/platform"
  namespace = local.namespace

  eks_version                 = local.infra.eks.version
  eks_subnet_ids              = [module.network.subnet["private-a"].id, module.network.subnet["private-b"].id]
  eks_access_admin_principals = local.infra.eks.access_admin_principals
}

module "network" {
  resource_group= resource_group.core.name  
  source    = "./modules/network"
  namespace = local.namespace
}
