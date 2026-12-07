# Choosing a way to connect IBM Cloud VPCs and sites
<!-- evidence: cited -->
<!-- style: v1 -->

Compare local and global Transit Gateways, prefix filters, GRE, Direct Link, VPN and the retired options, to choose a way to join VPCs, regions and sites.

This is chapter 79 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter of series 7, Connecting VPCs and sites. It has no steps. Chapters 70 to 78 built a site, two VPNs, two Transit Gateways and DNS sharing. This chapter puts all the ways side by side, and says what IBM has retired.

![Sites, users and appliances on the left reach IBM Cloud by site-to-site VPN, client-to-site VPN, Direct Link or a GRE appliance. A transit gateway joins VPCs in one or more regions, with DNS sharing and Private Path beside them.](images/79/ways-to-connect.drawio.svg)

[Download the diagram](images/79/ways-to-connect.drawio.svg) to open and edit it in draw.io.

The diagram shows what the page compares. Bold labels are the ways to connect; grey labels are context.

1. Site-to-site VPN: a VPC and a peer network over the internet (chapter 71).
2. Client-to-site VPN: one person's device and a VPC (chapter 72).
3. Direct Link: a private link between a site and IBM Cloud, joined to a transit gateway (chapter 76).
4. GRE appliance: an appliance that runs its own tunnels (chapter 75).
5. Transit gateway: local for one region (chapter 73), global for several (chapter 77).
6. The VPCs the gateway joins.
7. DNS sharing: names, not packets (chapter 78).
8. Private Path: one service to a consumer (chapter 56).

## Terms used in this tutorial

- **Transit Gateway**: an IBM Cloud service that joins VPCs, classic networks, Direct Link and other networks.
- **VPN gateway**: a VPC service that ends an IPsec tunnel to a peer.
- **Direct Link**: a private network connection between an on-premises network and IBM Cloud.
- **GRE tunnel**: a tunnel from a transit gateway to an overlay network on classic infrastructure.
- **Classic access**: the older way a VPC reached classic infrastructure resources.

## The ways

How IBM's offerings compare for joining networks:

| Option | Joins | Where it ends | Built in |
|---|---|---|---|
| Local Transit Gateway | VPCs in one region | Other VPCs, classic, Direct Link | Chapter 73 |
| Global Transit Gateway | VPCs in several regions | The same, across regions | Chapter 77 |
| Prefix filters | Decide what a connection exposes | A connection of a gateway | Chapter 74 |
| Site-to-site VPN, static | A VPC and a peer network | A peer VPN gateway | Chapter 71 |
| Site-to-site VPN, dynamic | A VPC and a peer, with BGP | A gateway through a Transit Gateway | Not built |
| Client-to-site VPN | One user's device and a VPC | A laptop | Chapter 72 |
| Unbound GRE | A gateway and a classic overlay | An appliance on classic infrastructure | Chapter 75 |
| Redundant GRE | A gateway and an appliance in classic or in a VPC | The appliance, with tunnels in two places | Chapter 75 |
| Direct Link Dedicated (1 to 10 Gbps) and Connect (50 Mbps to 100 Gbps) | On-premises network and IBM Cloud | A Direct Link gateway | Chapter 76 |
| DNS sharing | Names, not packets: many VPCs use one hub's resolver | A hub VPC | Chapter 78 |
| Private Path | One service to a consumer | An endpoint gateway | Chapter 56 |

## What to choose

- **VPCs in one region**: a local Transit Gateway. It needs no tunnel.
- **VPCs in several regions**: a global Transit Gateway. A VPC joins only one global gateway, and many local ones.
- **A site over the internet**: a route-mode VPN. Static for a few prefixes. Dynamic needs a Transit Gateway.
- **A site over a private link**: Direct Link Dedicated or Connect, joined to a Transit Gateway.
- **An appliance that runs its own tunnels**: a redundant GRE for a VPC, an unbound GRE for classic.
- **Names across VPCs**: DNS sharing, after the network path exists.
- **One person**: a client-to-site VPN.
- **One service, not a network**: Private Path.

## What IBM has retired or deprecated

| Retired | Use now | Source |
|---|---|---|
| Direct Link on Classic | Direct Link Dedicated or Connect | IBM's Direct Link on Classic end of marketing announcement: no new orders since 15 September 2025 |
| Bound GRE tunnel (`gre_tunnel`) | Unbound or redundant GRE | IBM's GRE pages |
| `connection-create-gre` | `connection-gre-create` | The plug-in's own help |
| `vpc-create --classic-access` | A Transit Gateway classic connection | The CLI help and IBM's classic access page |
| "Transit Gateway Connect" | Not an IBM product; there is no such page, command or type | IBM's pages, the CLI, the connection types |

IBM's page on access to classic infrastructure says that since 31 October 2024 the console has no classic access option. Accounts with no classic access VPC cannot create one after 31 December 2024, and accounts that have one can still create more by CLI and API. The CLI marks `--classic-access` deprecated and names Transit Gateway instead.

## What the lab showed

The chapters in this series ran each of these. Three things held every time:

- A gateway or tunnel only joins networks. The security groups and network ACLs of each subnet still decide what passes: a VPN, a Transit Gateway and DNS sharing each needed rules added before a test worked.
- A route report lists the address prefixes of each VPC, not the VPC's whole block.
- A prefix filter on one connection hides that connection's prefixes from every other connection on the gateway.

## IBM's pages that need care

- The VPN high availability page says a VPN gateway is confined to one zone, and then documents the regional gateway, which is route-based only.
- That page says a zonal gateway reaches servers only in its zone. The page "using-vpn" says it carries traffic from any zone.
- A route for a static route-based VPN gateway in the same VPC as a hub always has a higher priority than a route learned from BGP, such as a Direct Link route. IBM advises a dynamic route-based VPN, or a separate VPC for the gateway, joined by a Transit Gateway.
- A prefix filter on a connection applies to every other connection. IBM's page says so; a reader may expect a filter between two VPCs.

## Next steps

Series 8 builds routing and firewalls. It starts with chapter 80, VPC route tables.

## Where these come from

- [Creating a transit gateway](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-ordering-transit-gateway): connection types, local and global routing.
- [Creating and deleting prefix filters](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-adding-prefix-filters): the filter model.
- [Creating a VPN gateway](https://cloud.ibm.com/docs/vpc?topic=vpc-vpn-create-gateway): modes and the dynamic connection.
- [Getting started with IBM Cloud Direct Link](https://cloud.ibm.com/docs/dl?topic=dl-get-started-with-ibm-cloud-dl): the current offerings.
- [Direct Link on Classic (1.0) End of Marketing Announcement](https://cloud.ibm.com/docs/direct-link?topic=direct-link-eom-announcement): no new orders since 15 September 2025; existing connections keep running.
- [GRE tunnel connections](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-gre-connection): the deprecated bound type.
- [Understanding high availability for VPN for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-vpn-ha) and [About site-to-site VPN gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-using-vpn): the zone statements and the regional gateway.
- [Securing multiple landing zones with a transit VPC](https://cloud.ibm.com/docs/pattern-transit-vpc?topic=pattern-transit-vpc-transit-vpc): the VPN gateway route priority.
- [Setting up access to Classic infrastructure](https://cloud.ibm.com/docs/vpc?topic=vpc-setting-up-access-to-classic-infrastructure): the end of marketing for classic access.
- Chapters 56, 71 to 78 of this series.
