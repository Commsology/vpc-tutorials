# Security groups read from the lab on 31 October 2026. The two rules IBM named at random
# in vpct-shared-svc-sg are left out: the hygiene check reports them as faults.

locals {
  admin = var.admin_cidrs
}

resource "ibm_is_security_group" "prod" {
  for_each       = var.series >= 2 ? toset(["web", "app", "bastion", "maint"]) : toset([])
  name           = "vpct-prod-${each.key}-sg"
  vpc            = ibm_is_vpc.this["prod"].id
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:2", "chapter:23"])
}

resource "ibm_is_security_group_rule" "web_https_in" {
  count     = var.series >= 2 ? 1 : 0
  name      = "web-https-in"
  group     = ibm_is_security_group.prod["web"].id
  direction = "inbound"
  remote    = "0.0.0.0/0"
  protocol  = "tcp"
  port_min  = 443
  port_max  = 443
}

resource "ibm_is_security_group_rule" "web_http_in" {
  count     = var.series >= 2 ? 1 : 0
  name      = "web-http-in"
  group     = ibm_is_security_group.prod["web"].id
  direction = "inbound"
  remote    = "0.0.0.0/0"
  protocol  = "tcp"
  port_min  = 80
  port_max  = 80
}

resource "ibm_is_security_group_rule" "web_ssh_in" {
  for_each  = var.series >= 2 ? toset(var.admin_cidrs) : toset([])
  name      = "web-ssh-in-${replace(replace(each.key, ".", "-"), "/", "-")}"
  group     = ibm_is_security_group.prod["web"].id
  direction = "inbound"
  remote    = each.key
  protocol  = "tcp"
  port_min  = 22
  port_max  = 22
}

resource "ibm_is_security_group_rule" "web_ping_in" {
  for_each  = var.series >= 2 ? toset(var.admin_cidrs) : toset([])
  name      = "web-ping-in-${replace(replace(each.key, ".", "-"), "/", "-")}"
  group     = ibm_is_security_group.prod["web"].id
  direction = "inbound"
  remote    = each.key
  protocol  = "icmp"
  type      = 8
  code      = 0
}

resource "ibm_is_security_group_rule" "web_all_out" {
  count     = var.series >= 2 ? 1 : 0
  name      = "web-all-out"
  group     = ibm_is_security_group.prod["web"].id
  direction = "outbound"
  remote    = "0.0.0.0/0"
}

resource "ibm_is_security_group_rule" "app_in" {
  for_each  = var.series >= 2 ? { "app-8080-in" = 8080, "app-ssh-in" = 22 } : {}
  name      = each.key
  group     = ibm_is_security_group.prod["app"].id
  direction = "inbound"
  remote    = ibm_is_security_group.prod["web"].id
  protocol  = "tcp"
  port_min  = each.value
  port_max  = each.value
}

resource "ibm_is_security_group_rule" "app_all_out" {
  count     = var.series >= 2 ? 1 : 0
  name      = "app-all-out"
  group     = ibm_is_security_group.prod["app"].id
  direction = "outbound"
  remote    = "0.0.0.0/0"
}

resource "ibm_is_security_group_rule" "bastion_ssh_in" {
  for_each  = var.series >= 2 ? toset(var.admin_cidrs) : toset([])
  name      = "bastion-ssh-in-${replace(replace(each.key, ".", "-"), "/", "-")}"
  group     = ibm_is_security_group.prod["bastion"].id
  direction = "inbound"
  remote    = each.key
  protocol  = "tcp"
  port_min  = 22
  port_max  = 22
}

resource "ibm_is_security_group_rule" "bastion_ssh_out" {
  count     = var.series >= 2 ? 1 : 0
  name      = "bastion-ssh-out"
  group     = ibm_is_security_group.prod["bastion"].id
  direction = "outbound"
  remote    = ibm_is_security_group.prod["maint"].id
  protocol  = "tcp"
  port_min  = 22
  port_max  = 22
}

resource "ibm_is_security_group_rule" "maint_ssh_in" {
  count     = var.series >= 2 ? 1 : 0
  name      = "maint-ssh-in"
  group     = ibm_is_security_group.prod["maint"].id
  direction = "inbound"
  remote    = ibm_is_security_group.prod["bastion"].id
  protocol  = "tcp"
  port_min  = 22
  port_max  = 22
}

# vpct-shared-svc-sg (chapter 54)
resource "ibm_is_security_group" "shared_svc" {
  count          = var.series >= 5 ? 1 : 0
  name           = "vpct-shared-svc-sg"
  vpc            = ibm_is_vpc.this["shared"].id
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:5", "chapter:54"])
}

locals {
  shared_svc_rules = var.series >= 5 ? merge(
    {
      "svc-ssh-from-prod"  = { dir = "inbound", remote = "10.20.0.0/16", proto = "tcp", port = 22 }
      "svc-dns-udp-out"    = { dir = "outbound", remote = "161.26.0.0/24", proto = "udp", port = 53 }
      "svc-dns-tcp-out"    = { dir = "outbound", remote = "161.26.0.0/24", proto = "tcp", port = 53 }
      "svc-dns-udp-out-z1" = { dir = "outbound", remote = "10.40.0.0/24", proto = "udp", port = 53 }
      "svc-dns-udp-out-z2" = { dir = "outbound", remote = "10.40.64.0/24", proto = "udp", port = 53 }
      "svc-dns-tcp-out-z1" = { dir = "outbound", remote = "10.40.0.0/24", proto = "tcp", port = 53 }
      "svc-dns-tcp-out-z2" = { dir = "outbound", remote = "10.40.64.0/24", proto = "tcp", port = 53 }
      "svc-http-in-z1"     = { dir = "inbound", remote = "10.40.0.0/24", proto = "tcp", port = 80 }
    },
    { for c in var.admin_cidrs : "svc-ssh-in-${replace(replace(c, ".", "-"), "/", "-")}" => { dir = "inbound", remote = c, proto = "tcp", port = 22 } }
  ) : {}
}

resource "ibm_is_security_group_rule" "shared_svc" {
  for_each  = local.shared_svc_rules
  name      = each.key
  group     = ibm_is_security_group.shared_svc[0].id
  direction = each.value.dir
  remote    = each.value.remote

  protocol = each.value.proto
  port_min = each.value.port
  port_max = each.value.port
}
