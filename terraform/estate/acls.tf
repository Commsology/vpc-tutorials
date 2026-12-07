# ACLs of the prod VPC (chapter 22), read from the lab on 31 October 2026. The app ACL also lets the
# private ranges of the estate in and out (allow-estate-*): inspected traffic to other spokes needs it. It also allows the IBM service ranges (allow-ibm-*): a Red Hat server
# does not start without them (chapter 59, Step 1).
locals {
  # Rules that name ADMIN are written once for each address in var.admin_cidrs. SSH is never open to 0.0.0.0/0.
  prod_acl_rules = {
    app = [
      { name = "allow-vpc-in", direction = "inbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-web-replies-in-80", direction = "inbound", action = "allow", protocol = "tcp", source = "0.0.0.0/0", destination = "10.20.0.0/16", dmin = 1, dmax = 65535, smin = 80, smax = 80 },
      { name = "allow-web-replies-in-443", direction = "inbound", action = "allow", protocol = "tcp", source = "0.0.0.0/0", destination = "10.20.0.0/16", dmin = 1, dmax = 65535, smin = 443, smax = 443 },
      { name = "allow-dns-replies-in", direction = "inbound", action = "allow", protocol = "udp", source = "161.26.0.0/24", destination = "10.20.0.0/16", dmin = 1, dmax = 65535, smin = 53, smax = 53 },
      { name = "allow-estate-in", direction = "inbound", action = "allow", protocol = "all", source = "10.0.0.0/8", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-ibm-in-161", direction = "inbound", action = "allow", protocol = "all", source = "161.26.0.0/16", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-ibm-in-166", direction = "inbound", action = "allow", protocol = "all", source = "166.8.0.0/14", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "deny-all-in", direction = "inbound", action = "deny", protocol = "all", source = "0.0.0.0/0", destination = "0.0.0.0/0", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-vpc-out", direction = "outbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-web-out-80", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "0.0.0.0/0", dmin = 80, dmax = 80, smin = 1, smax = 65535 },
      { name = "allow-web-out-443", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "0.0.0.0/0", dmin = 443, dmax = 443, smin = 1, smax = 65535 },
      { name = "allow-dns-out", direction = "outbound", action = "allow", protocol = "udp", source = "10.20.0.0/16", destination = "161.26.0.0/24", dmin = 53, dmax = 53, smin = 1, smax = 65535 },
      { name = "allow-estate-out", direction = "outbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "10.0.0.0/8", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-ibm-out-161", direction = "outbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "161.26.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-ibm-out-166", direction = "outbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "166.8.0.0/14", dmin = null, dmax = null, smin = null, smax = null },
      { name = "deny-all-out", direction = "outbound", action = "deny", protocol = "all", source = "0.0.0.0/0", destination = "0.0.0.0/0", dmin = null, dmax = null, smin = null, smax = null },
    ]
    mgmt = [
      { name = "allow-ssh-in", direction = "inbound", action = "allow", protocol = "tcp", source = "ADMIN", destination = "10.20.0.0/16", dmin = 22, dmax = 22, smin = 1, smax = 65535 },
      { name = "allow-vpc-in", direction = "inbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-dns-replies-in", direction = "inbound", action = "allow", protocol = "udp", source = "161.26.0.0/24", destination = "10.20.0.0/16", dmin = 1, dmax = 65535, smin = 53, smax = 53 },
      { name = "deny-all-in", direction = "inbound", action = "deny", protocol = "all", source = "0.0.0.0/0", destination = "0.0.0.0/0", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-vpc-out", direction = "outbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-ssh-replies-out", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "ADMIN", dmin = 1, dmax = 65535, smin = 22, smax = 22 },
      { name = "allow-dns-out", direction = "outbound", action = "allow", protocol = "udp", source = "10.20.0.0/16", destination = "161.26.0.0/24", dmin = 53, dmax = 53, smin = 1, smax = 65535 },
      { name = "deny-all-out", direction = "outbound", action = "deny", protocol = "all", source = "0.0.0.0/0", destination = "0.0.0.0/0", dmin = null, dmax = null, smin = null, smax = null },
    ]
    web = [
      { name = "allow-vpc-in", direction = "inbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "0.0.0.0/0", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-estate-in", direction = "inbound", action = "allow", protocol = "all", source = "10.0.0.0/8", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-https-in", direction = "inbound", action = "allow", protocol = "tcp", source = "0.0.0.0/0", destination = "10.20.0.0/16", dmin = 443, dmax = 443, smin = 1, smax = 65535 },
      { name = "allow-http-in", direction = "inbound", action = "allow", protocol = "tcp", source = "0.0.0.0/0", destination = "10.20.0.0/16", dmin = 80, dmax = 80, smin = 1, smax = 65535 },
      { name = "allow-ssh-in", direction = "inbound", action = "allow", protocol = "tcp", source = "ADMIN", destination = "10.20.0.0/16", dmin = 22, dmax = 22, smin = 1, smax = 65535 },
      { name = "allow-web-replies-in-80", direction = "inbound", action = "allow", protocol = "tcp", source = "0.0.0.0/0", destination = "10.20.0.0/16", dmin = 1, dmax = 65535, smin = 80, smax = 80 },
      { name = "allow-web-replies-in-443", direction = "inbound", action = "allow", protocol = "tcp", source = "0.0.0.0/0", destination = "10.20.0.0/16", dmin = 1, dmax = 65535, smin = 443, smax = 443 },
      { name = "allow-dns-replies-in", direction = "inbound", action = "allow", protocol = "udp", source = "161.26.0.0/24", destination = "10.20.0.0/16", dmin = 1, dmax = 65535, smin = 53, smax = 53 },
      { name = "deny-all-in", direction = "inbound", action = "deny", protocol = "all", source = "0.0.0.0/0", destination = "0.0.0.0/0", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-vpc-out", direction = "outbound", action = "allow", protocol = "all", source = "0.0.0.0/0", destination = "10.20.0.0/16", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-estate-out", direction = "outbound", action = "allow", protocol = "all", source = "10.20.0.0/16", destination = "10.0.0.0/8", dmin = null, dmax = null, smin = null, smax = null },
      { name = "allow-web-out-80", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "0.0.0.0/0", dmin = 80, dmax = 80, smin = 1, smax = 65535 },
      { name = "allow-web-out-443", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "0.0.0.0/0", dmin = 443, dmax = 443, smin = 1, smax = 65535 },
      { name = "allow-replies-out-22", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "ADMIN", dmin = 1, dmax = 65535, smin = 22, smax = 22 },
      { name = "allow-replies-out-80", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "0.0.0.0/0", dmin = 1, dmax = 65535, smin = 80, smax = 80 },
      { name = "allow-replies-out-443", direction = "outbound", action = "allow", protocol = "tcp", source = "10.20.0.0/16", destination = "0.0.0.0/0", dmin = 1, dmax = 65535, smin = 443, smax = 443 },
      { name = "allow-dns-out", direction = "outbound", action = "allow", protocol = "udp", source = "10.20.0.0/16", destination = "161.26.0.0/24", dmin = 53, dmax = 53, smin = 1, smax = 65535 },
      { name = "deny-all-out", direction = "outbound", action = "deny", protocol = "all", source = "0.0.0.0/0", destination = "0.0.0.0/0", dmin = null, dmax = null, smin = null, smax = null },
    ]
  }
}

resource "ibm_is_network_acl" "prod" {
  for_each       = var.series >= 2 ? local.prod_acl_expanded : {}
  name           = "vpct-prod-${each.key}-acl"
  vpc            = ibm_is_vpc.this["prod"].id
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:2", "chapter:22"])

  dynamic "rules" {
    for_each = each.value
    content {
      name        = rules.value.name
      direction   = rules.value.direction
      action      = rules.value.action
      source      = rules.value.source
      destination = rules.value.destination

      dynamic "tcp" {
        for_each = rules.value.protocol == "tcp" ? [1] : []
        content {
          port_min        = rules.value.dmin
          port_max        = rules.value.dmax
          source_port_min = rules.value.smin
          source_port_max = rules.value.smax
        }
      }
      dynamic "udp" {
        for_each = rules.value.protocol == "udp" ? [1] : []
        content {
          port_min        = rules.value.dmin
          port_max        = rules.value.dmax
          source_port_min = rules.value.smin
          source_port_max = rules.value.smax
        }
      }
    }
  }
}

locals {
  prod_acl_expanded = {
    for acl, rules in local.prod_acl_rules : acl => flatten([
      for r in rules : (r.source == "ADMIN" || r.destination == "ADMIN") ? [
        for i, c in var.admin_cidrs : merge(r, {
          name        = "${r.name}-${i}"
          source      = r.source == "ADMIN" ? c : r.source
          destination = r.destination == "ADMIN" ? c : r.destination
        })
      ] : [r]
    ])
  }
}
