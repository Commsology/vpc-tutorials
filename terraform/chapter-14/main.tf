locals {
  tags = ["project:vpc-tutorials", "owner:${var.owner}", "series:1", "chapter:14"]
}

data "ibm_resource_group" "lab" {
  name = var.resource_group
}

resource "ibm_is_vpc" "test" {
  name                        = "vpct-tf-test"
  resource_group              = data.ibm_resource_group.lab.id
  address_prefix_management   = "manual"
  default_security_group_name = "vpct-tf-test-default-sg"
  default_network_acl_name    = "vpct-tf-test-default-acl"
  default_routing_table_name  = "vpct-tf-test-default-rt"
  tags                        = local.tags
}

resource "ibm_resource_tag" "defaults" {
  for_each = {
    security_group = ibm_is_vpc.test.default_security_group_crn
    network_acl    = ibm_is_vpc.test.default_network_acl_crn
    routing_table  = ibm_is_vpc.test.default_routing_table_crn
  }
  resource_id = each.value
  tags        = local.tags
}

output "vpc_id" {
  value = ibm_is_vpc.test.id
}
