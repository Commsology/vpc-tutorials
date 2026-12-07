# Transit Gateways (series 7). The local gateway joins the four VPCs of us-east; the global gateway
# joins the two hubs. The recovery hub is in us-south and is added by series 9.

resource "ibm_tg_gateway" "local" {
  count          = var.series >= 7 ? 1 : 0
  name           = "vpct-tgw-us-east"
  location       = var.region
  global         = false
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:7", "chapter:73"])
}

resource "ibm_tg_connection" "local" {
  for_each     = var.series >= 7 ? toset(["prod", "dev", "shared", "hub"]) : toset([])
  gateway      = ibm_tg_gateway.local[0].id
  name         = "vpct-tgw-us-east-${each.key}"
  network_type = "vpc"
  network_id   = ibm_is_vpc.this[each.key].crn
}
