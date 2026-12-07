# Servers of the prod VPC (chapters 25 and 27). The web and app servers also join the maintenance
# group, which is what lets the bastion reach them over SSH. Each has a virtual network interface with
# IP spoofing off, as the chapters create them.

data "ibm_is_image" "os" {
  count = var.series >= 2 ? 1 : 0
  name  = var.image_name
}

data "ibm_is_ssh_key" "lab" {
  count = var.series >= 2 ? 1 : 0
  name  = var.ssh_key_name
}

locals {
  servers = var.series >= 2 ? {
    "web-z1-01"     = { subnet = "prod-web-z1", sg = "web", chapter = 25 }
    "app-z1-01"     = { subnet = "prod-app-z1", sg = "app", chapter = 25 }
    "bastion-z1-01" = { subnet = "prod-mgmt-z1", sg = "bastion", chapter = 27 }
  } : {}
}

resource "ibm_is_instance" "server" {
  for_each       = local.servers
  name           = "vpct-prod-${each.key}"
  vpc            = ibm_is_vpc.this["prod"].id
  zone           = "${var.region}-1"
  profile        = "bx2-2x8"
  image          = data.ibm_is_image.os[0].id
  keys           = [data.ibm_is_ssh_key.lab[0].id]
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:2", "chapter:${each.value.chapter}"])

  boot_volume {
    name = "vpct-prod-${each.key}-boot"
    tags = concat(local.tag_base, ["series:2", "chapter:${each.value.chapter}"])
  }

  primary_network_attachment {
    name = "vpct-prod-${each.key}-nic0"
    virtual_network_interface {
      name                      = "vpct-prod-${each.key}-vni0"
      subnet                    = ibm_is_subnet.this[each.value.subnet].id
      resource_group            = data.ibm_resource_group.lab.id
      security_groups           = each.value.sg == "bastion" ? [ibm_is_security_group.prod["bastion"].id] : [ibm_is_security_group.prod[each.value.sg].id, ibm_is_security_group.prod["maint"].id]
      allow_ip_spoofing         = false
      enable_infrastructure_nat = true
      auto_delete               = true
    }
  }
}

# The interface block inside the instance takes no tags, so tag the interface afterwards.
resource "ibm_resource_tag" "server_vni" {
  for_each    = local.servers
  resource_id = ibm_is_instance.server[each.key].primary_network_attachment[0].virtual_network_interface[0].crn
  tags        = concat(local.tag_base, ["series:2", "chapter:${each.value.chapter}"])
}
