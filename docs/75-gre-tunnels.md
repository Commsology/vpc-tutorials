# Choosing a GRE tunnel type for Transit Gateway
<!-- evidence: cited -->
<!-- style: v1 -->

Compare unbound, redundant and bound GRE tunnels on IBM Cloud Transit Gateway, and learn which one IBM deprecated and which CLI commands carry the old name.

This is chapter 75 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It has no steps. The lab does not run a GRE tunnel, because a tunnel needs an appliance at the far end that speaks GRE and BGP, and the lab has none. The curriculum once named a product called "Transit Gateway Connect". IBM's pages, the Transit Gateway CLI and its connection types name no such product, so this chapter covers GRE tunnels.

![A transit gateway with three tunnel types: an unbound GRE tunnel to an overlay network on classic infrastructure, a redundant GRE tunnel to an appliance in a VPC, and a deprecated bound GRE tunnel over a classic connection.](images/75/gre-tunnels.drawio.svg)

[Download the diagram](images/75/gre-tunnels.drawio.svg) to open and edit it in draw.io.

The diagram shows what the page compares. Bold labels are the three tunnel types; the transit gateway is grey context.

1. Unbound GRE: a tunnel from the transit gateway to an overlay network on classic infrastructure.
2. Redundant GRE: tunnels from the transit gateway to an appliance in a VPC or classic network. The appliance runs BGP and needs IP spoofing on.
3. Bound GRE: a tunnel over a classic connection. IBM deprecated it.

## Terms used in this tutorial

- **GRE**: generic routing encapsulation. A way to carry one network's packets inside another's, as a tunnel.
- **Unbound GRE tunnel**: a tunnel from a transit gateway to an overlay network on classic infrastructure. It needs a zone.
- **Redundant GRE tunnel**: a connection that holds unbound tunnels to endpoints in VPC or classic networks, for redundancy.
- **Bound GRE tunnel**: a tunnel that sits over a classic connection. IBM deprecated it.
- **GRE enhanced route propagation**: a gateway setting that lets routes learned over GRE tunnels flow across all GRE tunnels on that gateway.

## The three types

How IBM describes them:

| | Unbound GRE | Redundant GRE | Bound GRE |
|---|---|---|---|
| Connection type | `unbound_gre_tunnel` | `redundant_gre` | `gre_tunnel` |
| What it joins | Classic overlay networks | Endpoints in VPC or classic networks | A tunnel over a classic connection |
| Status | Current | Current | Deprecated |
| Console | Yes | Yes | No |
| CLI command | `connection-gre-create` | `connection-rgre-create --file JSON` | `connection-create-gre` (deprecated) |

IBM's [GRE tunnel connections page](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-gre-connection) says to use unbound tunnels. The console cannot create a bound tunnel.

## What the CLI and IBM's pages disagree about

IBM's GRE pages show `connection-create-gre`. The installed plug-in marks that command deprecated and says to use `connection-gre-create`. A search for GRE can land on the full CLI, API and Terraform page for the bound type.

## When a GRE tunnel is the answer

IBM's ordering page lists these connection types for a transit gateway: classic infrastructure, Direct Link, Power Virtual Server, redundant GRE, unbound GRE, VPC and VPN gateway. A GRE tunnel is for an appliance that runs its own overlay: unbound tunnels reach classic infrastructure, and redundant tunnels reach classic or a VPC. A VPC that needs no appliance joins the gateway as a VPC connection, with no tunnel.

A GRE tunnel runs BGP between its two tunnel addresses, and a tunnel sits in one zone, so use tunnels in more than one zone for high availability. A redundant GRE to a VPC needs IP spoofing turned on for the appliance and a version 2 interface profile.

The gateway setting for enhanced route propagation lets GRE traffic flow across all GRE tunnels on the gateway. IBM's [planning page](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-helpful-tips) lists considerations to read before turning it on. With the setting off, tunnels in different zones, and tunnels inside one redundant GRE, do not learn each other's routes.

## What the lab does

The lab joins four VPCs with VPC connections (chapter 73) and a site with a VPN (chapter 71). It has no classic overlay network. The tunnels are not built.

## Next steps

Chapter 76 compares Direct Link. Chapter 79 puts every way to connect VPCs and sites in one table.

## Where these come from

- [Creating a transit gateway](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-ordering-transit-gateway): the connection types, GRE enhanced route propagation.
- [Creating an unbound GRE tunnel](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-unbound-gre-connection) and [GRE tunnel connections](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-gre-connection): the types and the deprecated command.
- [Planning for IBM Cloud Transit Gateway](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-helpful-tips): the GRE considerations.
- [Creating a redundant GRE tunnel](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-redundant-gre-connection): the redundant type.
