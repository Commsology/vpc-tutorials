# The FortiGate cross-zone active-passive pair (series 8, chapters 88 and 89).
# IBM's offering "Fortinet FortiGate VM NGFW - Cross Zone A/P HA (IBM reseller)" is installed by
# scripts/fgt.sh, which runs the catalogue install of chapter 88. A Schematics workspace made by
# Terraform cannot read the offering's source, and the source cannot be called as a module.
# So this part needs the ibmcloud CLI and cannot run inside a Schematics workspace.

locals {
  fgt = var.series >= 8

  # The two pairs: the primary hub (series 8) and the recovery hub (series 9). Static addresses as
  # chapter 88: .10 in each of the four subnets of each zone.
  fgt_pairs = merge(
    var.series >= 8 ? {
      hub = {
        region  = var.region, vpc = "vpct-hub", cluster = "vpct-hub-fgt", ws = "vpct-hub-fgt-ha-ws"
        ssh_key = var.ssh_key_name, series = 8, chapter = 88
        routes  = ["10.20.0.0/16", "10.30.0.0/16", "10.120.0.0/16"], spokes = ["10.20.0.0/16", "10.30.0.0/16", "10.120.0.0/16"]
        sn      = { for k, v in ibm_is_subnet.this : k => v.id if startswith(k, "hub-") }
        ips = {
          z1 = { p1 = "10.10.0.10", p2 = "10.10.1.10", p3 = "10.10.2.10", p4 = "10.10.3.10", gw2 = "10.10.1.1", gw4 = "10.10.3.1" }
          z2 = { p1 = "10.10.64.10", p2 = "10.10.65.10", p3 = "10.10.66.10", p4 = "10.10.67.10", gw2 = "10.10.65.1", gw4 = "10.10.67.1" }
        }
      }
    } : {},
    var.series >= 9 ? {
      "dr-hub" = {
        region  = var.recovery_region, vpc = "vpct-dr-hub", cluster = "vpct-dr-hub-fgt", ws = "vpct-dr-hub-fgt-ha-ws"
        ssh_key = "vpct-dr-lab-key", series = 9, chapter = 91
        routes  = ["10.20.0.0/16", "10.120.0.0/16"], spokes = ["10.120.0.0/16", "10.20.0.0/16"]
        sn      = { for k, v in ibm_is_subnet.dr : k => v.id if startswith(k, "hub-") }
        ips = {
          z1 = { p1 = "10.110.0.10", p2 = "10.110.1.10", p3 = "10.110.2.10", p4 = "10.110.3.10", gw2 = "10.110.1.1", gw4 = "10.110.3.1" }
          z2 = { p1 = "10.110.64.10", p2 = "10.110.65.10", p3 = "10.110.66.10", p4 = "10.110.67.10", gw2 = "10.110.65.1", gw4 = "10.110.67.1" }
        }
      }
    } : {},
  )

  # The hub routes use the primary pair's addresses.
  fgt_ip   = local.fgt ? local.fgt_pairs["hub"].ips : null
  fgt_tags = concat(local.tag_base, ["series:8", "chapter:88"])
}

# The recovery region has no SSH key of its own. Same public key, new name.
resource "ibm_is_ssh_key" "dr" {
  provider       = ibm.south
  count          = var.series >= 9 ? 1 : 0
  name           = "vpct-dr-lab-key"
  public_key     = data.ibm_is_ssh_key.lab[0].public_key
  type           = data.ibm_is_ssh_key.lab[0].type
  resource_group = data.ibm_resource_group.lab.id
  tags           = concat(local.tag_base, ["series:9", "chapter:91"])
}

# A key for the tile only. It is created with the estate and deleted with it (owner's rule:
# a new key, deleted after). Never the key in .env.
resource "ibm_iam_api_key" "fgt" {
  count       = local.fgt ? 1 : 0
  name        = "vpct-hub-fgt-tile-key"
  description = "Used by the FortiGate tile to create its servers. Deleted with the estate."
}

moved {
  from = terraform_data.fgt[0]
  to   = terraform_data.fgt["hub"]
}

resource "terraform_data" "fgt" {
  for_each   = local.fgt_pairs
  depends_on = [ibm_is_ssh_key.dr]

  input = {
    script = "${path.module}/scripts/fgt.sh"
    region = each.value.region
    ws     = each.value.ws
    prefix = each.value.cluster
    values = nonsensitive(jsonencode({
      CLUSTER_NAME            = each.value.cluster
      REGION                  = each.value.region
      ZONE_1                  = "${each.value.region}-1"
      ZONE_2                  = "${each.value.region}-2"
      RESOURCE_GRP            = var.resource_group
      SSH_PUBLIC_KEY_NAME     = each.value.ssh_key
      VPC                     = each.value.vpc
      NETMASK                 = "255.255.255.0"
      PAR_ADDRESS_COUNT       = "1"
      SUBNET_1_Z1             = each.value.sn["hub-public-z1"]
      SUBNET_1_Z2             = each.value.sn["hub-public-z2"]
      SUBNET_2_Z1             = each.value.sn["hub-private-z1"]
      SUBNET_2_Z2             = each.value.sn["hub-private-z2"]
      SUBNET_3_Z1             = each.value.sn["hub-hb-z1"]
      SUBNET_3_Z2             = each.value.sn["hub-hb-z2"]
      SUBNET_4_Z1             = each.value.sn["hub-mgmt-z1"]
      SUBNET_4_Z2             = each.value.sn["hub-mgmt-z2"]
      FGT1_STATIC_IP_PORT1    = each.value.ips.z1.p1
      FGT1_STATIC_IP_PORT2    = each.value.ips.z1.p2
      FGT1_STATIC_IP_PORT3    = each.value.ips.z1.p3
      FGT1_STATIC_IP_PORT4    = each.value.ips.z1.p4
      FGT1_PORT4_MGMT_GATEWAY = each.value.ips.z1.gw4
      FGT2_STATIC_IP_PORT1    = each.value.ips.z2.p1
      FGT2_STATIC_IP_PORT2    = each.value.ips.z2.p2
      FGT2_STATIC_IP_PORT3    = each.value.ips.z2.p3
      FGT2_STATIC_IP_PORT4    = each.value.ips.z2.p4
      FGT2_PORT4_MGMT_GATEWAY = each.value.ips.z2.gw4
    }))
  }

  provisioner "local-exec" {
    command = "${self.input.script} install"
    environment = {
      FGT_VALUES          = jsonencode(merge(jsondecode(self.input.values), { IBMCLOUD_API_KEY = ibm_iam_api_key.fgt[0].apikey }, var.fgt_plan_crn == "" ? {} : { CATALOG_OFFERING_PLAN_CRN = var.fgt_plan_crn }))
      FGT_RG_ID           = data.ibm_resource_group.lab.id
      FGT_VERSION_LOCATOR = "1082e7d2-5e2f-0a11-a3bc-f88a8e1931fc.c6b0c4ef-f71e-4cb9-9b79-6e0343c6bd2f-global"
      FGT_TAGS            = join(",", concat(local.tag_base, ["series:${each.value.series}", "chapter:${each.value.chapter}"]))
      FGT_REGION          = self.input.region
      FGT_WS_NAME         = self.input.ws
      FGT_PREFIX          = self.input.prefix
    }
  }

  provisioner "local-exec" {
    when    = destroy
    command = "${self.input.script} destroy"
    environment = {
      FGT_REGION  = self.input.region
      FGT_WS_NAME = self.input.ws
      FGT_PREFIX  = self.input.prefix
    }
  }
}

# What chapters 88 and 91 do by hand after the install: IP spoofing, the tile's security group
# rules, the FortiGate's static routes and accept policy. Needs the lab's private key on this machine.
resource "terraform_data" "fgt_configure" {
  for_each   = local.fgt_pairs
  depends_on = [terraform_data.fgt]

  provisioner "local-exec" {
    command = "${path.module}/scripts/fgt.sh configure"
    environment = {
      FGT_REGION       = each.value.region
      FGT_PREFIX       = each.value.cluster
      FGT_SSH_KEY_FILE = var.fgt_ssh_private_key_file
      FGT_GATEWAY      = each.value.ips.z1.gw2
      FGT_GATEWAY_2    = each.value.ips.z2.gw2
      FGT_ROUTE_DSTS   = join(",", each.value.routes)
      FGT_SPOKE_CIDRS  = join(",", each.value.spokes)
      FGT_ADMIN_CIDRS  = join(",", var.admin_cidrs)
    }
  }
}
