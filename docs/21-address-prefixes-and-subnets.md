# Creating address prefixes and subnets in an IBM Cloud VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Apply the estate's address plan to the vpct-prod VPC: one address prefix per zone, then a web, an app and a management subnet in each of the three zones.

This is chapter 21 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 2, Your first VPC. It starts where chapter 20 ends: `vpct-prod` exists in `vpct-lab` with manual address prefix management, so it has no address prefixes and no subnets.

By the end you can do three things:

- Create an address prefix for each zone of a VPC.
- Create subnets inside those prefixes, in a named resource group.
- Check that every subnet sits in the zone and range the plan gives it.

![The VPC vpct-prod in region us-east with three zones. Each zone has an address prefix, and inside each prefix sit a web, an app and a management subnet, nine subnets in all.](images/21/prefixes-and-subnets.drawio.svg)

[Download the diagram](images/21/prefixes-and-subnets.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. One address prefix is created in each zone: `vpct-prod-prefix-z1`, `vpct-prod-prefix-z2` and `vpct-prod-prefix-z3`, with the ranges 10.20.0.0/18, 10.20.64.0/18 and 10.20.128.0/18.
2. A web, an app and a management subnet are created in each zone, inside that zone's address prefix. Each is a `/24`, nine in all.

## Terms used in this tutorial

- **Address prefix**: an address range assigned to one zone of a VPC. Subnets in that zone are created inside it.
- **Subnet**: a range of IP addresses in a VPC, bound to one zone. Resources such as servers take their addresses from a subnet.
- **CIDR block**: an address range written as an address and a prefix length, such as `10.20.0.0/24`.

## Before you begin

- Chapter 20 done: `vpct-prod` exists in `vpct-lab`, with no address prefixes.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## The address plan for vpct-prod

The estate gives each VPC one `/16`, each zone one `/18`, and each subnet a `/24`, so that no two VPCs overlap when the Transit Gateway joins them in series 7.

The address prefixes:

| Zone | Address prefix | Name |
|---|---|---|
| us-east-1 | 10.20.0.0/18 | `vpct-prod-prefix-z1` |
| us-east-2 | 10.20.64.0/18 | `vpct-prod-prefix-z2` |
| us-east-3 | 10.20.128.0/18 | `vpct-prod-prefix-z3` |

The subnets:

| Subnet | Zone | CIDR block |
|---|---|---|
| `vpct-prod-web-z1` | us-east-1 | 10.20.0.0/24 |
| `vpct-prod-app-z1` | us-east-1 | 10.20.1.0/24 |
| `vpct-prod-web-z2` | us-east-2 | 10.20.64.0/24 |
| `vpct-prod-app-z2` | us-east-2 | 10.20.65.0/24 |
| `vpct-prod-web-z3` | us-east-3 | 10.20.128.0/24 |
| `vpct-prod-app-z3` | us-east-3 | 10.20.129.0/24 |
| `vpct-prod-mgmt-z1` | us-east-1 | 10.20.2.0/24 |
| `vpct-prod-mgmt-z2` | us-east-2 | 10.20.66.0/24 |
| `vpct-prod-mgmt-z3` | us-east-3 | 10.20.130.0/24 |

IBM reserves five addresses in every subnet: the first four and the last. A `/24` leaves 251 addresses for resources.

## Other options

How to give a subnet its range:

| Option | When to pick it | Notes |
|---|---|---|
| `--ipv4-cidr-block` (this chapter) | You follow an address plan | The block must sit inside an address prefix of the zone |
| `--zone` and `--ipv4-address-count` | You let IBM choose the range in a zone | Works with the default prefixes; the range is not under your control |

IBM's "Bring your own subnet" page shows `subnet-create my-subnet $vpc us-south-1 --ipv4-cidr-block ...`, with the zone as a third argument. The CLI help does not list that argument, but the command accepts it. The zone must be the zone of the address prefix that holds the block: a different zone is refused with `address prefix not associated with provided zone`. This chapter leaves the zone out, because the block's address prefix already sets it.

## Step 1: Create the address prefixes

```sh
ibmcloud is vpc-address-prefix-create vpct-prod-prefix-z1 vpct-prod us-east-1 10.20.0.0/18
ibmcloud is vpc-address-prefix-create vpct-prod-prefix-z2 vpct-prod us-east-2 10.20.64.0/18
ibmcloud is vpc-address-prefix-create vpct-prod-prefix-z3 vpct-prod us-east-3 10.20.128.0/18
```

```text
Creating address prefix vpct-prod-prefix-z1 of vpc vpct-prod under account <redacted> as user <redacted>...

ID            r014-00000009-0000-4000-8000-000000000009
Name          vpct-prod-prefix-z1
CIDR block    10.20.0.0/18
Zone          us-east-1
Has subnets   false
Is default    false
Created       2026-10-29T15:39:08+00:00
```
<!-- ev: prefix-create -->

An address prefix takes no resource group option: it belongs to the VPC.

## Step 2: Check the address prefixes

```sh
ibmcloud is vpc-address-prefixes vpct-prod
```

```text
Listing address prefixes of vpc vpct-prod under account <redacted> as user <redacted>...
ID                                          Name                  CIDR block       Zone        Has subnets   Is default   Created
r014-00000009-0000-4000-8000-000000000009   vpct-prod-prefix-z1   10.20.0.0/18     us-east-1   false         false        2026-10-29T15:39:08+00:00
r014-0000000a-0000-4000-8000-00000000000a   vpct-prod-prefix-z2   10.20.64.0/18    us-east-2   false         false        2026-10-29T15:39:10+00:00
r014-0000000b-0000-4000-8000-00000000000b   vpct-prod-prefix-z3   10.20.128.0/18   us-east-3   false         false        2026-10-29T15:39:12+00:00
```
<!-- ev: prefixes -->

Check that each zone has one prefix, with the range from the plan.

## Step 3: Create the subnets

Every subnet names the resource group, because without it the subnet goes to the targeted group or the Default group.

```sh
for z in 1 2 3; do
  case $z in 1) w=10.20.0.0/24;  a=10.20.1.0/24;   m=10.20.2.0/24 ;;
             2) w=10.20.64.0/24; a=10.20.65.0/24;  m=10.20.66.0/24 ;;
             3) w=10.20.128.0/24; a=10.20.129.0/24; m=10.20.130.0/24 ;; esac
  ibmcloud is subnet-create vpct-prod-web-z$z vpct-prod --ipv4-cidr-block $w --resource-group-name vpct-lab
  ibmcloud is subnet-create vpct-prod-app-z$z vpct-prod --ipv4-cidr-block $a --resource-group-name vpct-lab
  ibmcloud is subnet-create vpct-prod-mgmt-z$z vpct-prod --ipv4-cidr-block $m --resource-group-name vpct-lab
done
```

```text
Creating subnet vpct-prod-web-z1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                  0757-0000000c-0000-4000-8000-00000000000c
Name                vpct-prod-web-z1
CRN                 crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-0000000c-0000-4000-8000-00000000000c
Status              pending
IPv4 CIDR           10.20.0.0/24
Address available   251
Address total       256
Zone                us-east-1
Created             2026-10-29T15:39:18+00:00
ACL                 ID                                          Name
                    r014-0000000d-0000-4000-8000-00000000000d   vpct-prod-default-acl

Routing table       ID                                          Name
                    r014-0000000e-0000-4000-8000-00000000000e   vpct-prod-default-rt

Public Gateway      -
VPC                 ID                                          Name
                    r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Resource group      ID                                 Name
                    0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: subnet-create -->

Each new subnet takes the VPC's default network ACL and default route table, which chapter 20 renamed. Chapter 22 gives the subnets their own ACLs.

## Step 4: Tag the subnets

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:2,chapter:21"
for s in web-z1 app-z1 mgmt-z1 web-z2 app-z2 mgmt-z2 web-z3 app-z3 mgmt-z3; do
  CRN=$(ibmcloud is subnet vpct-prod-$s --output json | jq -r .crn)
  ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
done
```

```text
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
```
<!-- ev: tags -->

## Step 5: Check the subnets

```sh
ibmcloud is subnets --vpc vpct-prod --output json | \
  jq -r '.[] | [.name, .zone.name, .ipv4_cidr_block, .available_ipv4_address_count, .resource_group.name, .network_acl.name] | @tsv' | sort
```

```text
vpct-prod-app-z1	us-east-1	10.20.1.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-app-z2	us-east-2	10.20.65.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-app-z3	us-east-3	10.20.129.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-mgmt-z1	us-east-1	10.20.2.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-mgmt-z2	us-east-2	10.20.66.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-mgmt-z3	us-east-3	10.20.130.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-web-z1	us-east-1	10.20.0.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-web-z2	us-east-2	10.20.64.0/24	251	vpct-lab	vpct-prod-default-acl
vpct-prod-web-z3	us-east-3	10.20.128.0/24	251	vpct-lab	vpct-prod-default-acl
```
<!-- ev: subnets -->

Each row shows the zone and range from the plan, `vpct-lab`, and `vpct-prod-default-acl`.

## Next steps

To remove what this chapter built, delete the subnets, then the address prefixes. Later chapters build on them, so keep them until the series' teardown.

```sh
for s in web-z1 app-z1 mgmt-z1 web-z2 app-z2 mgmt-z2 web-z3 app-z3 mgmt-z3; do ibmcloud is subnet-delete vpct-prod-$s -f; done
for z in 1 2 3; do ibmcloud is vpc-address-prefix-delete vpct-prod vpct-prod-prefix-z$z -f; done
```

```text
Subnet vpct-prod-web-z1 is deleted.
Subnet vpct-prod-app-z1 is deleted.
Subnet vpct-prod-mgmt-z1 is deleted.
Subnet vpct-prod-web-z2 is deleted.
Subnet vpct-prod-app-z2 is deleted.
Subnet vpct-prod-mgmt-z2 is deleted.
Subnet vpct-prod-web-z3 is deleted.
Subnet vpct-prod-app-z3 is deleted.
Subnet vpct-prod-mgmt-z3 is deleted.
Address prefix vpct-prod-prefix-z1 is deleted.
Address prefix vpct-prod-prefix-z2 is deleted.
Address prefix vpct-prod-prefix-z3 is deleted.
```
<!-- ev: teardown -->

Next is chapter 22, network ACLs.

## Where these come from

- [Bring your own subnet](https://cloud.ibm.com/docs/vpc?topic=vpc-configuring-address-prefixes): address prefixes per zone, manual address prefix management, and creating subnets inside them.
- [About VPC networking](https://cloud.ibm.com/docs/vpc?topic=vpc-about-networking-for-vpc): subnets bound to one zone, and the reserved addresses.
- [About subnets](https://cloud.ibm.com/docs/vpc?topic=vpc-about-subnets-vpc): subnet sizes and what a subnet controls.
