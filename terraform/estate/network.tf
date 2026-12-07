data "ibm_resource_group" "lab" {
  name = var.resource_group
}

resource "ibm_is_vpc" "this" {
  for_each                    = local.active_vpcs
  name                        = "vpct-${each.key}"
  resource_group              = data.ibm_resource_group.lab.id
  address_prefix_management   = "manual"
  default_security_group_name = "vpct-${each.key}-default-sg"
  default_network_acl_name    = "vpct-${each.key}-default-acl"
  default_routing_table_name  = "vpct-${each.key}-default-rt"
  tags                        = concat(local.tag_base, ["series:${each.value.first}", "chapter:${each.value.chapter}"])
}

# The default security group, ACL and route table accept user tags.
resource "ibm_resource_tag" "defaults" {
  for_each = merge([
    for k, v in ibm_is_vpc.this : {
      "${k}-sg"  = v.default_security_group_crn
      "${k}-acl" = v.default_network_acl_crn
      "${k}-rt"  = v.default_routing_table_crn
    }
  ]...)
  resource_id = each.value
  tags        = concat(local.tag_base, ["series:${local.vpcs[split("-", each.key)[0]].first}", "chapter:${local.vpcs[split("-", each.key)[0]].chapter}"])
}

resource "ibm_is_vpc_address_prefix" "this" {
  for_each = local.prefixes
  name     = each.value.name
  vpc      = ibm_is_vpc.this[each.value.vpc].id
  zone     = each.value.zone
  cidr     = each.value.cidr
}

resource "ibm_is_subnet" "this" {
  for_each        = local.subnets
  name            = each.value.name
  vpc             = ibm_is_vpc.this[each.value.vpc].id
  zone            = each.value.zone
  ipv4_cidr_block = each.value.cidr
  resource_group  = data.ibm_resource_group.lab.id
  network_acl     = each.value.vpc == "prod" ? ibm_is_network_acl.prod[each.value.sn].id : null
  tags            = concat(local.tag_base, ["series:${local.vpcs[each.value.vpc].first}", "chapter:${each.value.chapter}"])
  depends_on      = [ibm_is_vpc_address_prefix.this]
}
