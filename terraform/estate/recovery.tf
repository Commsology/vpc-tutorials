# The recovery region, us-south (chapters 77 and 91). Names start vpct-dr-.
# vpct-dr-hub exists from series 7 so the global Transit Gateway can join it; the rest is series 9.

locals {
  dr_vpcs = {
    hub  = { base = "10.110", zones = [1, 2], first = 7, chapter = 77 }
    prod = { base = "10.120", zones = [1, 2, 3], first = 9, chapter = 91 }
  }
  dr_active = { for k, v in local.dr_vpcs : k => v if var.series >= v.first }

  dr_subnet_plan = {
    hub  = { public = 0, private = 1, hb = 2, mgmt = 3, vpn = 4 }
    prod = { web = 0, app = 1 }
  }
  dr_subnet_zones = { hub = [1, 2], prod = [1] }

  dr_prefixes = merge([
    for k, v in local.dr_active : {
      for z in v.zones : "${k}-z${z}" => {
        vpc  = k
        zone = "${var.recovery_region}-${z}"
        cidr = "${v.base}.${local.zone_offset[z]}.0/18"
        name = "vpct-dr-${k}-prefix-z${z}"
      }
    }
  ]...)

  dr_subnets = var.series >= 9 ? merge([
    for k, v in local.dr_active : merge([
      for sn, octet in local.dr_subnet_plan[k] : {
        for z in local.dr_subnet_zones[k] : "${k}-${sn}-z${z}" => {
          vpc  = k
          zone = "${var.recovery_region}-${z}"
          cidr = "${v.base}.${local.zone_offset[z] + octet}.0/24"
          name = "vpct-dr-${k}-${sn}-z${z}"
        }
      }
    ]...)
  ]...) : {}
}

resource "ibm_is_vpc" "dr" {
  provider                    = ibm.south
  for_each                    = local.dr_active
  name                        = "vpct-dr-${each.key}"
  resource_group              = data.ibm_resource_group.lab.id
  address_prefix_management   = "manual"
  default_security_group_name = "vpct-dr-${each.key}-default-sg"
  default_network_acl_name    = "vpct-dr-${each.key}-default-acl"
  default_routing_table_name  = "vpct-dr-${each.key}-default-rt"
  tags                        = concat(local.tag_base, ["series:${each.value.first}", "chapter:${each.value.chapter}"])
}

resource "ibm_resource_tag" "dr_defaults" {
  for_each = merge([
    for k, v in ibm_is_vpc.dr : {
      "${k}-sg"  = v.default_security_group_crn
      "${k}-acl" = v.default_network_acl_crn
      "${k}-rt"  = v.default_routing_table_crn
    }
  ]...)
  resource_id = each.value
  tags        = concat(local.tag_base, ["series:${local.dr_vpcs[split("-", each.key)[0]].first}", "chapter:${local.dr_vpcs[split("-", each.key)[0]].chapter}"])
}

resource "ibm_is_vpc_address_prefix" "dr" {
  provider = ibm.south
  for_each = local.dr_prefixes
  name     = each.value.name
  vpc      = ibm_is_vpc.dr[each.value.vpc].id
  zone     = each.value.zone
  cidr     = each.value.cidr
}

resource "ibm_is_subnet" "dr" {
  provider        = ibm.south
  for_each        = local.dr_subnets
  name            = each.value.name
  vpc             = ibm_is_vpc.dr[each.value.vpc].id
  zone            = each.value.zone
  ipv4_cidr_block = each.value.cidr
  resource_group  = data.ibm_resource_group.lab.id
  tags            = concat(local.tag_base, ["series:9", "chapter:91"])
  depends_on      = [ibm_is_vpc_address_prefix.dr]
}

# The global gateway joins the two hubs (chapter 77).
resource "ibm_tg_gateway" "global" {
  count          = var.series >= 7 ? 1 : 0
  name           = "vpct-tgw-global"
  location       = var.region
  global         = true
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:7", "chapter:77"])
}

resource "ibm_tg_connection" "global" {
  for_each     = var.series >= 7 ? { hub = ibm_is_vpc.this["hub"].crn, dr-hub = ibm_is_vpc.dr["hub"].crn } : {}
  gateway      = ibm_tg_gateway.global[0].id
  name         = "vpct-tgw-global-${each.key}"
  network_type = "vpc"
  network_id   = each.value
}

# The local gateway in us-south joins the recovery hub and spoke (chapter 91).
resource "ibm_tg_gateway" "dr_local" {
  count          = var.series >= 9 ? 1 : 0
  name           = "vpct-dr-tgw-local"
  location       = var.recovery_region
  global         = false
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:9", "chapter:91"])
}

resource "ibm_tg_connection" "dr_local" {
  for_each     = var.series >= 9 ? { dr-hub = ibm_is_vpc.dr["hub"].crn, dr-prod = ibm_is_vpc.dr["prod"].crn } : {}
  gateway      = ibm_tg_gateway.dr_local[0].id
  name         = "vpct-dr-tgw-${each.key}"
  network_type = "vpc"
  network_id   = each.value
}
