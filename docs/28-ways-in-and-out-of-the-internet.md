# Choosing how a VPC server reaches the internet
<!-- evidence: cited -->
<!-- style: v1 -->

Compare a public gateway, a floating IP, a public address range and a firewall, and learn what infrastructure NAT does, to choose a way to the internet.

This is chapter 28 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter of series 2, Your first VPC. It has no steps. Chapters 24 and 25 built a public gateway and a floating IP. This chapter puts them beside the other two ways IBM offers, and says which direction each one carries.

![The internet on the left and a VPC server on the right, joined by four routes: a public gateway for outbound traffic, a floating IP, a public address range and a firewall.](images/28/four-ways-to-the-internet.drawio.svg)

[Download the diagram](images/28/four-ways-to-the-internet.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows the direction each of the four ways carries traffic.

1. A public gateway carries outbound traffic only.
2. A floating IP carries traffic both ways for one server interface.
3. A public address range is the destination of a route, so traffic arrives inbound.
4. A firewall allows the traffic its rules allow.

## Terms used in this tutorial

- **NAT**: network address translation. A way of mapping private addresses to public ones. VPC resources use private RFC 1918 addresses, which are not routable on the internet.
- **Source NAT (SNAT)**: changes the source address of outbound traffic. Many servers share one public address.
- **Destination NAT (DNAT)**: changes the destination address of inbound traffic. Each public address maps to one private address.
- **Infrastructure NAT**: a setting on a virtual network interface. When it is on, the VPC infrastructure does the NAT for the interface's floating IP.
- **Public address range**: a contiguous block of public addresses reserved for a VPC zone. It is used only as the destination of a route.
- **Ingress custom route table**: a route table that directs traffic entering the VPC. A route in it can send traffic for a public address range to a next hop, such as a firewall.

## The four ways

How each way works:

| | Public gateway | Floating IP | Public address range | Firewall |
|---|---|---|---|---|
| Direction | Outbound only | Both | Inbound, to a next hop you choose | Whatever the firewall allows |
| Scope | The whole subnet | One server interface | A block of addresses for a zone | The traffic routed to it |
| NAT | Source NAT, many to one | Destination NAT, one to one | None by itself | Set up on the firewall |
| Servers can be reached from the internet | No | Yes | Yes, through the route you add | Yes, if the firewall allows |
| Chapter | 24 | 25 | Series 8 | Series 8 |

A public address range cannot be assigned to a resource. It is used as the destination of a route in an ingress custom route table, where the next hop is a firewall, a router, a load balancer or a similar server. IBM marks bring-your-own IPv4 addresses and public IPv6 address ranges as beta, limited to allowlisted accounts.

## What each way is for

- **Public gateway**: software updates and package downloads, outbound API calls, and outbound access for many servers without exposing them to inbound traffic.
- **Floating IP**: a web server, an application or API endpoint, SSH or RDP access to one server, and a bastion host.
- **Public address range**: sending incoming internet traffic through a central firewall or security appliance, and avoiding a floating IP for each server.
- **Firewall**: inspecting traffic before it reaches servers. Series 8 builds the FortiGate pair.

## Two ways at once

A public gateway and a floating IP are independent objects. If a server has both, the floating IP takes precedence. If you remove the floating IP, the server uses the public gateway again. Associating a floating IP with a server removes it from the gateway's many-to-one NAT.

A floating IP is bound to one interface or one public gateway at a time. It stays in the account after its server is deleted, and it is billed until you release it. A public gateway holds a floating IP of its own, and that address is billed as a monthly charge for the gateway.

## What infrastructure NAT does

A floating IP is a destination NAT. Infrastructure NAT is the setting that makes the VPC do that translation for a virtual network interface. IBM's description: with it on, "the VPC infrastructure performs any needed NAT operations on the VNI". With it off, the packet is passed unchanged to or from the interface, and the server must do any NAT it needs.

Two rules follow from IBM's pages:

- To attach a virtual network interface to a virtual server, infrastructure NAT must be on.
- A virtual network interface with infrastructure NAT on can have one floating IP. Several floating IPs need infrastructure NAT off and IP spoofing on, and such an interface can be used only by a bare metal server.

Chapter 25 created the server's interface with infrastructure NAT on.

## How the layers combine

Whichever way a packet takes, the network ACL of the subnet and the security group of the interface both apply (chapters 22 and 23). A floating IP exposes a server to inbound internet traffic, so IBM says to use security groups and network ACLs to control access.

## Next steps

Nothing to clean up. Series 2 is complete. Next is series 3, Compute, which starts with chapter 30, profiles and images.

## Where these come from

- [About VPC networking](https://cloud.ibm.com/docs/vpc?topic=vpc-about-networking-for-vpc): SNAT and DNAT, the comparison of public gateway and floating IP, public address ranges, use cases.
- [About public gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-about-public-gateways): outbound only, one per zone, the floating IP and precedence.
- [About floating IPs](https://cloud.ibm.com/docs/vpc?topic=vpc-fip-about): one interface, not released with the server, billed.
- [About virtual network interfaces](https://cloud.ibm.com/docs/vpc?topic=vpc-vni-about): infrastructure NAT and floating IP limits.
- [Getting started with public address ranges](https://cloud.ibm.com/docs/vpc?topic=vpc-about-par): what a public address range is and how ingress routing uses it.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the infrastructure NAT option text.
