# Routes that send spoke traffic through the active firewall (chapters 86 and 88).
# They name node 1's port2 address. After a failover, the connector updates its own
# table, not these; point them at the active node by hand (chapter 89).

resource "ibm_is_vpc_routing_table" "hub_tgw_ingress" {
  count                         = local.fgt ? 1 : 0
  name                          = "vpct-hub-tgw-ingress-rt"
  vpc                           = ibm_is_vpc.this["hub"].id
  route_transit_gateway_ingress = true
  advertise_routes_to           = ["transit_gateway"]
}

resource "ibm_is_vpc_routing_table_route" "hub_to_spoke" {
  for_each      = local.fgt ? { prod = "10.20.0.0/16", dev = "10.30.0.0/16" } : {}
  vpc           = ibm_is_vpc.this["hub"].id
  routing_table = ibm_is_vpc_routing_table.hub_tgw_ingress[0].routing_table
  name          = "vpct-hub-tgw-${each.key}-to-fgt-rt"
  zone          = "${var.region}-1"
  destination   = each.value
  action        = "deliver"
  next_hop      = local.fgt_ip.z1.p2
  advertise     = true
  depends_on    = [terraform_data.fgt_configure["hub"]]
}

# Each spoke reaches the other through the firewall.
resource "ibm_is_vpc_routing_table_route" "spoke_via_fgt" {
  for_each = local.fgt ? {
    prod = { other = "dev", cidr = "10.30.0.0/16" }
    dev  = { other = "prod", cidr = "10.20.0.0/16" }
  } : {}
  vpc           = ibm_is_vpc.this[each.key].id
  routing_table = ibm_is_vpc.this[each.key].default_routing_table
  name          = "vpct-${each.key}-to-${each.value.other}-via-fgt-rt"
  zone          = "${var.region}-1"
  destination   = each.value.cidr
  action        = "deliver"
  next_hop      = local.fgt_ip.z1.p2
  depends_on    = [terraform_data.fgt_configure["hub"]]
}

resource "ibm_resource_tag" "hub_tgw_ingress" {
  count       = local.fgt ? 1 : 0
  resource_id = ibm_is_vpc_routing_table.hub_tgw_ingress[0].crn
  tags        = local.fgt_tags
}

# The recovery region (series 9, chapter 91). The recovery hub advertises the recovery spoke's range
# to its Transit Gateways; the primary prod spoke and the recovery spoke reach each other through
# the firewalls. They name node 1's port2 address of the pair in their own region.
locals {
  dr_fgt_ip = var.series >= 9 ? local.fgt_pairs["dr-hub"].ips : null
}

resource "ibm_is_vpc_routing_table" "dr_hub_tgw_ingress" {
  provider                      = ibm.south
  count                         = var.series >= 9 ? 1 : 0
  name                          = "vpct-dr-hub-tgw-ingress-rt"
  vpc                           = ibm_is_vpc.dr["hub"].id
  route_transit_gateway_ingress = true
  advertise_routes_to           = ["transit_gateway"]
}

resource "ibm_is_vpc_routing_table_route" "dr_hub_to_spoke" {
  provider      = ibm.south
  count         = var.series >= 9 ? 1 : 0
  vpc           = ibm_is_vpc.dr["hub"].id
  routing_table = ibm_is_vpc_routing_table.dr_hub_tgw_ingress[0].routing_table
  name          = "vpct-dr-hub-tgw-prod-to-fgt-rt"
  zone          = "${var.recovery_region}-1"
  destination   = "10.120.0.0/16"
  action        = "deliver"
  next_hop      = local.dr_fgt_ip.z1.p2
  advertise     = true
  depends_on    = [terraform_data.fgt_configure["dr-hub"]]
}

resource "ibm_is_vpc_routing_table_route" "dr_prod_to_primary" {
  provider      = ibm.south
  count         = var.series >= 9 ? 1 : 0
  vpc           = ibm_is_vpc.dr["prod"].id
  routing_table = ibm_is_vpc.dr["prod"].default_routing_table
  name          = "vpct-dr-prod-to-primary-via-fgt-rt"
  zone          = "${var.recovery_region}-1"
  destination   = "10.20.0.0/16"
  action        = "deliver"
  next_hop      = local.dr_fgt_ip.z1.p2
  depends_on    = [terraform_data.fgt_configure["dr-hub"]]
}

resource "ibm_is_vpc_routing_table_route" "prod_to_dr" {
  count         = var.series >= 9 ? 1 : 0
  vpc           = ibm_is_vpc.this["prod"].id
  routing_table = ibm_is_vpc.this["prod"].default_routing_table
  name          = "vpct-prod-to-dr-prod-via-fgt-rt"
  zone          = "${var.region}-1"
  destination   = "10.120.0.0/16"
  action        = "deliver"
  next_hop      = local.fgt_ip.z1.p2
  depends_on    = [terraform_data.fgt_configure["hub"]]
}

resource "ibm_resource_tag" "dr_hub_tgw_ingress" {
  provider    = ibm.south
  count       = var.series >= 9 ? 1 : 0
  resource_id = ibm_is_vpc_routing_table.dr_hub_tgw_ingress[0].crn
  tags        = concat(local.tag_base, ["series:9", "chapter:91"])
}
