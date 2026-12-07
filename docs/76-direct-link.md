# Choosing a Direct Link connection for a Transit Gateway
<!-- evidence: cited -->
<!-- style: v1 -->

Compare Direct Link Dedicated and Direct Link Connect, see how each joins a Transit Gateway, and tell them apart from the retired Direct Link on Classic.

This is chapter 76 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It has no steps. A Direct Link needs a physical cross-connect or a provider, which the lab does not have. The chapter compares the choices.

![An on-premises network reaching a transit gateway in IBM Cloud by Direct Link Dedicated through a cross-connect, or by Direct Link Connect through a network provider. The transit gateway joins a VPC.](images/76/direct-link.drawio.svg)

[Download the diagram](images/76/direct-link.drawio.svg) to open and edit it in draw.io.

The diagram shows what the page compares. Bold labels are the two current Direct Link offerings and the transit gateway connection; grey labels are context.

1. Direct Link Dedicated: a single-tenant cross-connect at 1, 2, 5 or 10 Gbps.
2. Direct Link Connect: a connection through a network provider, from 50 Mbps to 100 Gbps.
3. Either offering joins the transit gateway as a connection of type Direct Link.

## Terms used in this tutorial

- **Direct Link**: IBM Cloud's private network connection between an on-premises network and IBM Cloud, outside the public internet.
- **Direct Link Dedicated**: a single-tenant cross-connect at an IBM Cloud location.
- **Direct Link Connect**: a connection through a network provider.
- **Direct Link on Classic**: the first generation of the service. IBM has ended its marketing and gives no migration path.

## The two current offerings

IBM's current Direct Link pages are under `docs:dl`:

| | Dedicated | Connect |
|---|---|---|
| What it is | A single-tenant cross-connect | A connection through a provider |
| CLI command | `dl dedicated-gateway-create` | `dl connect-gateway-create` |
| Speeds | 1, 2, 5 and 10 Gbps | 50 Mbps to 100 Gbps |
| MACsec | Yes, at the speeds listed | No |
| Locations in the US East VPC region | Washington 5 and 6, New York City 2 and 3, Miami 1 | Washington 2, 4, 6 and 7, New York City 3, Miami 1 |

The speeds and locations come from `ibmcloud dl offering-speeds` and `ibmcloud dl locations`, which list what the account can order. Connect speeds over 10 Gbps are metered only. The page for each offering has the choices of port, location and routing.

## Direct Link and Transit Gateway

A Direct Link gateway joins a transit gateway as a connection of type Direct Link. IBM's ordering page says you must also log in to the Direct Link console and specify Transit Gateway as the type of network connection for your Direct Link. IBM says that connecting a Direct Link to a transit gateway lets the on-premises network access all networks that are connected to the transit gateway ([Interconnecting your VPC using IBM Cloud offerings](https://cloud.ibm.com/docs/vpc?topic=vpc-interconnectivity)).

A VPC learns routes from Direct Link through BGP, and it can advertise routes to a Direct Link or a transit gateway ([About routing tables and routes](https://cloud.ibm.com/docs/vpc?topic=vpc-about-custom-routes)). Chapter 82 returns to this.

## The retired generation

Direct Link on Classic (1.0) is end of marketing: since 15 September 2025 IBM no longer accepts new orders, and existing connections keep running ([IBM's announcement](https://cloud.ibm.com/docs/direct-link?topic=direct-link-eom-announcement)). IBM says to use Direct Link (2.0), Dedicated or Connect, for new connections. The older pages sit under `docs:direct-link`, and the current ones under `docs:dl`. A search can find the old pages first.

## What the lab does

The lab has no cross-connect and no provider, and the account has no Direct Link gateways. The commands that list speeds and locations run without one. Chapter 71 stands in for a private link with a VPN to a second VPC.

## Next steps

Chapter 77 builds a global Transit Gateway. Chapter 79 puts every way to connect VPCs and sites in one table.

## Where these come from

- [Getting started with IBM Cloud Direct Link](https://cloud.ibm.com/docs/dl?topic=dl-get-started-with-ibm-cloud-dl): the current offerings and the statement that no migration path exists from Direct Link on Classic.
- [Creating a transit gateway](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-ordering-transit-gateway): the Direct Link connection type and its extra step.
- [Interconnecting your VPC using IBM Cloud offerings](https://cloud.ibm.com/docs/vpc?topic=vpc-interconnectivity): what a Direct Link on a transit gateway reaches.
- [About routing tables and routes](https://cloud.ibm.com/docs/vpc?topic=vpc-about-custom-routes): advertising routes to a Direct Link.
