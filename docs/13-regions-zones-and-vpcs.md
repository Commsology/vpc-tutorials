# Choosing IBM Cloud VPC regions and zones for the estate
<!-- evidence: executed -->
<!-- style: v1 -->

List the IBM Cloud VPC regions and zones, see what a VPC contains, and see where each VPC of the estate is built and which zones it uses.

This is chapter 13 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 1, Foundations. It creates nothing. It starts with the CLI logged in and targeted at `us-east` and `vpct-lab`, as chapters 10 to 12 leave it.

By the end you can do three things:

- List the regions where VPC runs, and the zones in a region.
- Explain what belongs to a VPC, a zone and a subnet.
- Say which region and zones each VPC in the estate uses.

![Region us-east with five VPCs, vpct-prod, vpct-dev, vpct-shared, vpct-hub and vpct-onprem, and region us-south with two, vpct-dr-hub and vpct-dr-prod, each with its zones. A line marked recovery copy joins the primary region to the recovery region.](images/13/regions-and-vpcs.drawio.svg)

[Download the diagram](images/13/regions-and-vpcs.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows where each VPC of the estate is built and which zones it uses.

1. Region us-east is the primary region. Its names start with vpct-.
2. Region us-south is the recovery region. Its names start with vpct-dr-.
3. Each VPC is labelled with its zones and the chapter that builds it.

## Terms used in this tutorial

- **Region**: an independent geographic area that holds one or more zones. A VPC is deployed in one region.
- **Zone**: a fault-isolated data centre in a region, with its own infrastructure.
- **Multizone region**: a region with three or more zones, for high availability.
- **VPC**: a virtual private cloud, an isolated virtual network in one region. It can span all the zones of that region.
- **Subnet**: a range of IP addresses in a VPC, bound to one zone.
- **Address prefix**: an address range assigned to one zone of a VPC. Subnets in that zone are created inside it.
- **Implicit router**: the router IBM provides in every VPC. It connects all subnets of the VPC to each other with no routes to configure.

## Before you begin

You need the IBM Cloud CLI with the `vpc-infrastructure` plug-in, logged in, from chapter 10.

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What a VPC holds

A VPC is regional. Its subnets are zonal. Every subnet in a VPC reaches every other subnet through the implicit router, across zones, with no routes to add.

| Resource | Lives in | Notes |
|---|---|---|
| VPC | one region | Spans the region's zones |
| Address prefix | one zone of one VPC | Subnets in that zone come from it |
| Subnet | one zone | Cannot span zones or regions |
| Virtual server instance | one zone | `instance-create` takes a zone name |
| Load balancer | one or more zones of one region | Spreads traffic across servers in one zone or several |
| Transit Gateway | joins VPCs | Can join VPCs in different regions and accounts |

For orientation only, an approximate mapping to VMware terms:

| IBM Cloud VPC | Closest VMware idea (approximate) |
|---|---|
| Region | a separate site with its own vCenter |
| Zone | a separate cluster with its own power and network, in the same site |
| VPC | an NSX tenant network with its own routing, isolated from other tenants |
| Subnet | an NSX segment, but placed in one zone |

## Step 1: List the regions

```sh
ibmcloud is regions
```

```text
Listing regions under account <redacted> as user <redacted>...
Name       Endpoint                              Status
au-syd     https://au-syd.iaas.cloud.ibm.com     available
br-sao     https://br-sao.iaas.cloud.ibm.com     available
ca-mon     https://ca-mon.iaas.cloud.ibm.com     available
ca-tor     https://ca-tor.iaas.cloud.ibm.com     available
eu-de      https://eu-de.iaas.cloud.ibm.com      available
eu-es      https://eu-es.iaas.cloud.ibm.com      available
eu-gb      https://eu-gb.iaas.cloud.ibm.com      available
jp-osa     https://jp-osa.iaas.cloud.ibm.com     available
jp-tok     https://jp-tok.iaas.cloud.ibm.com     available
us-east    https://us-east.iaas.cloud.ibm.com    available
us-south   https://us-south.iaas.cloud.ibm.com   available
```

<!-- ev: regions -->

Each region has its own API endpoint, in the `Endpoint` column.

## Step 2: List the zones in us-east

`ibmcloud is zones` lists the zones of the targeted region only. It takes no region name.

```sh
ibmcloud is zones
```

```text
Listing zones in target region us-east under account <redacted> as user <redacted>...
Name        Region    Status      Data center   Universal name
us-east-1   us-east   available   WDC04         us-east-wdc04-a
us-east-2   us-east   available   WDC06         us-east-wdc06-a
us-east-3   us-east   available   WDC07         us-east-wdc07-a
```

<!-- ev: zones-us-east -->

The `Data center` column can differ in your account. IBM maps zone names such as `us-east-1` to physical zones separately for each account.

## Step 3: List the zones in us-south

Target us-south, list its zones, then target us-east again.

```sh
ibmcloud target -r us-south
ibmcloud is zones
ibmcloud target -r us-east
```

```text
Listing zones in target region us-south under account <redacted> as user <redacted>...
Name         Region     Status      Data center   Universal name
us-south-1   us-south   available   DAL10         us-south-dal10-a
us-south-2   us-south   available   DAL12         us-south-dal12-a
us-south-3   us-south   available   DAL14         us-south-dal14-a
```

<!-- ev: zones-us-south -->

The first line of the output names the region it lists. Check it says `us-south`. A region name after `zones`, such as `ibmcloud is zones us-south`, is ignored with no error, and the command lists the targeted region.

<!-- ev: zones-ignores-region -->

## Step 4: Where the estate goes

The estate uses two regions. us-east holds the estate. us-south receives the cross-region copies in series 4 and the recovery copy of the estate in series 9.

The estate's regions:

| Region | Role | Name prefix |
|---|---|---|
| us-east | primary | `vpct-` |
| us-south | recovery | `vpct-dr-` |

The estate's VPCs:

| VPC | Region | Zones | Built in |
|---|---|---|---|
| `vpct-prod` | us-east | 1, 2, 3 | chapter 20 |
| `vpct-dev` | us-east | 1, 2, 3 | chapter 73 |
| `vpct-shared` | us-east | 1, 2, 3 | chapter 54 |
| `vpct-hub` | us-east | 1, 2 | chapter 73 |
| `vpct-onprem` | us-east | 1 | chapter 70 |
| `vpct-dr-hub` | us-south | 1, 2 | chapter 91 |
| `vpct-dr-prod` | us-south | 1, 2, 3 | chapter 91 |

Each VPC gets one `/16` range, and each zone in it one `/18` address prefix, so no two VPCs overlap when the Transit Gateway joins them. Chapter 21 applies the plan to `vpct-prod`.

## If it fails

- `'is' is not a registered command`: the `vpc-infrastructure` plug-in is missing from your CLI configuration. Install it as chapter 10 does.
- The zones listed are not the region you expected: the CLI lists the targeted region. Run `ibmcloud target -r <region>` first.

## Next steps

Nothing to clean up: this chapter created nothing. Check that the CLI targets us-east again:

```sh
ibmcloud target
```

Next is chapter 14, Terraform with the IBM provider.

## Where these come from

- [About VPC networking](https://cloud.ibm.com/docs/vpc?topic=vpc-about-networking-for-vpc): regions, zones, subnets, the implicit router and per-account zone mapping.
- [IBM Cloud VPC overview](https://cloud.ibm.com/docs/vpc?topic=vpc-about-vpc): regions and zones for high availability, and load balancers across zones.
