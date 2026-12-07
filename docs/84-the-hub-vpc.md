# Building the subnets of the hub VPC for firewalls
<!-- evidence: executed -->
<!-- style: v1 -->

Add the public, private, heartbeat, management and VPN subnets to vpct-hub in zones 1 and 2, with the address plan's names, and check them.

This is chapter 84 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It starts after chapter 83. Chapter 73 created `vpct-hub` with a prefix in each of two zones and no subnets. The firewall tiles take subnet IDs, so all the subnets must exist first.

By the end you can do five things:

- Create four firewall subnets in each of two zones.
- Create a subnet for VPN gateways in each zone.
- Check that each subnet fits its zone's prefix.
- Say what each firewall port uses its subnet for.
- Say which zone the hub leaves out, and why.

![The VPC vpct-hub in region us-east with two zones. Each zone has an address prefix and five new subnets: public, private, heartbeat, management and VPN.](images/84/hub-subnets.drawio.svg)

[Download the diagram](images/84/hub-subnets.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-hub` at the end of this chapter. The VPC and its address prefixes were built in chapter 73; bold labels are created here.

1. The public subnets `vpct-hub-public-z1` and `vpct-hub-public-z2` are for firewall port1.
2. The private subnets `vpct-hub-private-z1` and `vpct-hub-private-z2` are for port2, which the estate uses as the next hop for routes.
3. The heartbeat subnets `vpct-hub-hb-z1` and `vpct-hub-hb-z2` are for port3, which the two firewalls use to see each other.
4. The management subnets `vpct-hub-mgmt-z1` and `vpct-hub-mgmt-z2` are for port4, which administers a firewall.
5. The VPN subnets `vpct-hub-vpn-z1` and `vpct-hub-vpn-z2` hold the hub's VPN gateways.

## Terms used in this tutorial

- **Port**: a network interface of the firewall. The cross-zone tile has four: port1 public, port2 private, port3 high-availability heartbeat, port4 high-availability management.
- **Heartbeat subnet**: the subnet the two firewalls use to see each other.
- **Management subnet**: the subnet for administering a firewall.
- **VPN subnet**: the subnet that holds VPN gateways of the hub.

## Before you begin

- Chapter 73 done: `vpct-hub` with prefixes `10.10.0.0/18` in us-east-1 and `10.10.64.0/18` in us-east-2.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

The names and ranges follow the lab plan. Zone 2 uses the third octet plus 64:

| Subnet | Zone 1 | Zone 2 | Use |
|---|---|---|---|
| `vpct-hub-public-z1`, `-z2` | `10.10.0.0/24` | `10.10.64.0/24` | port1 |
| `vpct-hub-private-z1`, `-z2` | `10.10.1.0/24` | `10.10.65.0/24` | port2 |
| `vpct-hub-hb-z1`, `-z2` | `10.10.2.0/24` | `10.10.66.0/24` | port3 |
| `vpct-hub-mgmt-z1`, `-z2` | `10.10.3.0/24` | `10.10.67.0/24` | port4 |
| `vpct-hub-vpn-z1`, `-z2` | `10.10.4.0/24` | `10.10.68.0/24` | VPN gateways |

## What IBM says about the subnets

- The cross-zone tile needs four subnets per zone, one per port, all in the same VPC, before it runs, because it takes subnet IDs.
- The firewall addresses are static inputs of the tile, and `NETMASK` defaults to `255.255.255.0`, so /24 subnets match it.
- Port1 is the public port and gets a floating IP. Port2 is the private port, and this estate uses it as the next hop for routes. Port3 is the heartbeat. Port4 is the HA management port and gets a floating IP.
- The single-zone tile also needs a public gateway on the port1 subnet, so that the second node can get its licence. The cross-zone tile does not.
- IBM's docs and the tile disagree on the heartbeat rules; chapter 88 returns to it.

## Other options

Where to put VPN gateways:

| Option | When to pick it | Notes |
|---|---|---|
| In the hub's VPN subnet (this chapter) | The hub holds the tunnels | The skill reports that a gateway in a hub VPC beats routes learned from BGP |
| In a separate VPC | IBM's transit pattern advises it | An extra VPC |
| In a spoke | A single spoke needs the VPN | Chapter 71 |

## Step 1: Create the subnets

```sh
for Z in 1 2; do
  if [ $Z = 1 ]; then O=0; else O=64; fi
  ibmcloud is subnet-create vpct-hub-public-z$Z  vpct-hub --ipv4-cidr-block 10.10.$((O+0)).0/24 --resource-group-name vpct-lab
  ibmcloud is subnet-create vpct-hub-private-z$Z vpct-hub --ipv4-cidr-block 10.10.$((O+1)).0/24 --resource-group-name vpct-lab
  ibmcloud is subnet-create vpct-hub-hb-z$Z      vpct-hub --ipv4-cidr-block 10.10.$((O+2)).0/24 --resource-group-name vpct-lab
  ibmcloud is subnet-create vpct-hub-mgmt-z$Z    vpct-hub --ipv4-cidr-block 10.10.$((O+3)).0/24 --resource-group-name vpct-lab
  ibmcloud is subnet-create vpct-hub-vpn-z$Z     vpct-hub --ipv4-cidr-block 10.10.$((O+4)).0/24 --resource-group-name vpct-lab
done
ibmcloud is subnets --vpc vpct-hub
```

```text
$ ibmcloud is subnet-create vpct-hub-public-z1 vpct-hub --ipv4-cidr-block 10.10.0.0/24 --resource-group-name vpct-lab
Name                vpct-hub-public-z1
Status              pending
IPv4 CIDR           10.10.0.0/24
Zone                us-east-1
$ ibmcloud is subnet-create vpct-hub-private-z1 vpct-hub --ipv4-cidr-block 10.10.1.0/24 --resource-group-name vpct-lab
Name                vpct-hub-private-z1
Status              pending
IPv4 CIDR           10.10.1.0/24
Zone                us-east-1
$ ibmcloud is subnet-create vpct-hub-hb-z1 vpct-hub --ipv4-cidr-block 10.10.2.0/24 --resource-group-name vpct-lab
Name                vpct-hub-hb-z1
Status              pending
IPv4 CIDR           10.10.2.0/24
Zone                us-east-1
$ ibmcloud is subnet-create vpct-hub-mgmt-z1 vpct-hub --ipv4-cidr-block 10.10.3.0/24 --resource-group-name vpct-lab
FAILED
Error code: validation_unique_failed
Error message: Provided Name (vpct-hub-mgmt-z1) is not unique
Error target name: name, type: field
Error target value: vpct-hub-mgmt-z1
$ ibmcloud is subnet-create vpct-hub-vpn-z1 vpct-hub --ipv4-cidr-block 10.10.4.0/24 --resource-group-name vpct-lab
Name                vpct-hub-vpn-z1
Status              pending
IPv4 CIDR           10.10.4.0/24
Zone                us-east-1
$ ibmcloud is subnet-create vpct-hub-public-z2 vpct-hub --ipv4-cidr-block 10.10.64.0/24 --resource-group-name vpct-lab
Name                vpct-hub-public-z2
Status              pending
IPv4 CIDR           10.10.64.0/24
Zone                us-east-2
$ ibmcloud is subnet-create vpct-hub-private-z2 vpct-hub --ipv4-cidr-block 10.10.65.0/24 --resource-group-name vpct-lab
Name                vpct-hub-private-z2
Status              pending
IPv4 CIDR           10.10.65.0/24
Zone                us-east-2
$ ibmcloud is subnet-create vpct-hub-hb-z2 vpct-hub --ipv4-cidr-block 10.10.66.0/24 --resource-group-name vpct-lab
Name                vpct-hub-hb-z2
Status              pending
IPv4 CIDR           10.10.66.0/24
Zone                us-east-2
$ ibmcloud is subnet-create vpct-hub-mgmt-z2 vpct-hub --ipv4-cidr-block 10.10.67.0/24 --resource-group-name vpct-lab
Name                vpct-hub-mgmt-z2
Status              pending
IPv4 CIDR           10.10.67.0/24
Zone                us-east-2
$ ibmcloud is subnet-create vpct-hub-vpn-z2 vpct-hub --ipv4-cidr-block 10.10.68.0/24 --resource-group-name vpct-lab
Name                vpct-hub-vpn-z2
Status              pending
IPv4 CIDR           10.10.68.0/24
Zone                us-east-2
```
<!-- ev: s1 -->

The block's address prefix sets the zone. The CLI takes no zone argument when a block is given (chapter 21).

## Step 2: Tag the subnets

```sh
for S in $(ibmcloud is subnets --vpc vpct-hub --output json | jq -r '.[].crn'); do
  ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:8,chapter:84" --resource-id "$S"
done
```

```text
$ ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:8,chapter:84" --resource-id <subnet-crn>   (for each of the 10 subnets)
The tags were attached
```
<!-- ev: s2 -->

The hub's default security group, network ACL and routing table are already renamed `vpct-hub-default-sg`, `-acl` and `-rt` (chapter 73). `subnet-create` takes no tag option in this plug-in, so tag after creating.

## Step 3: Check the fit

```sh
ibmcloud is vpc-address-prefixes vpct-hub
ibmcloud is subnets --vpc vpct-hub --output json | jq -r '.[] | [.name, .zone.name, .ipv4_cidr_block, .available_ipv4_address_count] | @tsv'
```

```text
$ ibmcloud is vpc-address-prefixes vpct-hub
ID                                          Name          CIDR block      Zone        Has subnets   Is default   Created
r014-00000197-0000-4000-8000-000000000197   vpct-hub-z1   10.10.0.0/18    us-east-1   true          false        2026-10-31T13:00:56+00:00
r014-00000198-0000-4000-8000-000000000198   vpct-hub-z2   10.10.64.0/18   us-east-2   true          false        2026-10-31T13:00:58+00:00
$ ibmcloud is subnets --vpc vpct-hub --output json | jq -r ".[] | [.name, .zone.name, .ipv4_cidr_block, .available_ipv4_address_count] | @tsv"
vpct-hub-hb-z1	us-east-1	10.10.2.0/24	251
vpct-hub-hb-z2	us-east-2	10.10.66.0/24	251
vpct-hub-mgmt-z1	us-east-1	10.10.3.0/24	251
vpct-hub-mgmt-z2	us-east-2	10.10.67.0/24	251
vpct-hub-private-z1	us-east-1	10.10.1.0/24	251
vpct-hub-private-z2	us-east-2	10.10.65.0/24	251
vpct-hub-public-z1	us-east-1	10.10.0.0/24	251
vpct-hub-public-z2	us-east-2	10.10.64.0/24	251
vpct-hub-vpn-z1	us-east-1	10.10.4.0/24	251
vpct-hub-vpn-z2	us-east-2	10.10.68.0/24	251
```
<!-- ev: s3 -->

Each subnet sits inside its zone's prefix, and a `/24` has 251 addresses free: IBM keeps five.

## What the hub leaves out

The hub uses two zones. The prefixes of the third zone are not created. A spoke uses three zones. IBM's cross-zone tile asks for two.

## What can go wrong

- A subnet that does not fit its zone's prefix. The zone comes from the prefix that holds the block.
- Overlap with the VPC ranges of the spokes. The address plan keeps them apart.
- A tile that takes a subnet from the wrong zone. Check the table before the deploy.

## Next steps

Chapter 85 deploys one firewall in these subnets. To remove the subnets while the series is paused:

```sh
for S in $(ibmcloud is subnets --vpc vpct-hub --output json | jq -r '.[].name'); do ibmcloud is subnet-delete $S --vpc vpct-hub -f; done
```

```text
$ for S in $(ibmcloud is subnets --vpc vpct-hub --output json | jq -r ".[].name"); do ibmcloud is subnet-delete $S --vpc vpct-hub -f; done
Subnet vpct-hub-hb-z1 is deleted.
Subnet vpct-hub-mgmt-z1 is deleted.
Subnet vpct-hub-private-z1 is deleted.
Subnet vpct-hub-public-z1 is deleted.
```
<!-- ev: s4 -->

## Where these come from

- [Deploying a cross-zone HA pair](https://cloud.ibm.com/docs/licensed-firewall?topic=licensed-firewall-deploy-ha-cross-zone): the subnets and the ports.
- `research/2026-10-28-fortigate-research.md`, section 5: the subnet counts and roles.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `subnet-create`.
