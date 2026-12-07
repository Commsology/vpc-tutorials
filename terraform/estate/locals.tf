locals {
  # Tags every resource carries (the lab plan's four).
  tag_base = ["project:vpc-tutorials", "owner:${var.owner}"]

  zone_offset = { 1 = 0, 2 = 64, 3 = 128 }

  # One /16 per VPC, one /18 per zone, /24 subnets. "first" is the series that creates the VPC.
  vpcs = {
    prod   = { base = "10.20", zones = [1, 2, 3], first = 2, chapter = 20 }
    dev    = { base = "10.30", zones = [1], first = 3, chapter = 30 }
    shared = { base = "10.40", zones = [1, 2], first = 5, chapter = 54 }
    hub    = { base = "10.10", zones = [1, 2], first = 7, chapter = 73 }
  }

  # Subnet name suffix => third octet within the zone's /18, and the series that introduces it.
  subnet_plan = {
    prod   = { web = 0, app = 1, mgmt = 2 }
    dev    = { app = 0 }
    shared = { services = 0 }
    hub    = { public = 0, private = 1, hb = 2, mgmt = 3, vpn = 4 }
  }
  subnet_first_series = {
    prod   = { web = 2, app = 2, mgmt = 2 }
    dev    = { app = 3 }
    shared = { services = 5 }
    hub    = { public = 8, private = 8, hb = 8, mgmt = 8, vpn = 8 }
  }
  subnet_chapter = {
    prod   = { web = 21, app = 21, mgmt = 27 }
    dev    = { app = 30 }
    shared = { services = 54 }
    hub    = { public = 84, private = 84, hb = 84, mgmt = 84, vpn = 84 }
  }

  active_vpcs = { for k, v in local.vpcs : k => v if var.series >= v.first }

  prefixes = merge([
    for k, v in local.active_vpcs : {
      for z in v.zones : "${k}-z${z}" => {
        vpc  = k
        zone = "${var.region}-${z}"
        cidr = "${v.base}.${local.zone_offset[z]}.0/18"
        name = "vpct-${k}-prefix-z${z}"
      }
    }
  ]...)

  subnets = merge([
    for k, v in local.active_vpcs : merge([
      for sn, octet in local.subnet_plan[k] : {
        for z in v.zones : "${k}-${sn}-z${z}" => {
          vpc     = k
          zone    = "${var.region}-${z}"
          cidr    = "${v.base}.${local.zone_offset[z] + octet}.0/24"
          name    = "vpct-${k}-${sn}-z${z}"
          sn      = sn
          chapter = local.subnet_chapter[k][sn]
        } if var.series >= local.subnet_first_series[k][sn]
      }
    ]...)
  ]...)

  # Which ACL a subnet uses: prod subnets have their own, others keep the VPC default.
  prod_acl = { web = "web", app = "app", mgmt = "mgmt" }
}
