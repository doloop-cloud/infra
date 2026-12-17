locals {
    namespace = var.namespace

    vnet = {
        name = "main"

        cidr_block = "10.0.0.0/16"
    }
}