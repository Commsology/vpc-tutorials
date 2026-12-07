# Choosing a firewall for an IBM Cloud VPC hub network
<!-- evidence: cited -->
<!-- style: v1 -->

Compare IBM's FortiGate offerings for a VPC hub, and learn why the estate uses the cross-zone active-passive pair with its licence included.

This is chapter 83 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It has no steps. Chapters 84 to 89 build the hub and two firewalls. This chapter says what the choices were, which one the estate uses and why, and which IBM pages describe retired products.

![The hub VPC vpct-hub with two FortiGate firewalls in two zones, one active and one passive, joined by an FGCP heartbeat. A public address range moves between zones. A transit gateway connects the hub to the spoke VPCs.](images/83/firewall-options.drawio.svg)

[Download the diagram](images/83/firewall-options.drawio.svg) to open and edit it in draw.io.

The diagram shows the design the estate uses. Bold labels are the chosen offering; grey labels are context.

1. The cross-zone active-passive pair: a FortiGate in zone 1 and one in zone 2, joined by the FGCP heartbeat.
2. The public address range that moves between zones when the active firewall changes.

## Terms used in this tutorial

- **FortiGate**: Fortinet's firewall. IBM sells it in the catalogue as a virtual server image with an IBM-billed licence.
- **PayGo**: the licence is billed by the vCPU per hour with the server. IBM calls these tiles "IBM reseller".
- **BYOL**: bring your own licence. You buy the licence from Fortinet.
- **FGCP**: FortiGate Clustering Protocol. Fortinet's active-passive cluster.
- **SDN connector**: a FortiOS feature that calls the IBM Cloud API. In the active-passive tiles it moves routes, and an address, when the active firewall changes.
- **Public address range**: a block of public addresses reserved for one VPC zone, used as the destination of a route.
- **Route-mode network load balancer**: a load balancer that steers traffic to firewalls by routing, used for active-active designs.

## The choices

IBM's catalogue offerings and patterns for a FortiGate in a VPC, as read on 28 October 2026:

| Offering | Licence | High availability | Status |
|---|---|---|---|
| Cross Zone A/P HA (IBM reseller) | PayGo | FGCP active-passive across two zones, SDN connector, public address range | Current. The one this estate uses |
| A/P HA (IBM reseller) | PayGo | FGCP active-passive in one zone, floating IP moves | Current |
| Single (IBM reseller) | PayGo | None | Current |
| BYOL: single, A/P HA, cross-zone A/P HA | You buy it | Same as the PayGo tile of the same name | Still listed and updated; the options page puts PayGo first |
| Active-active with a route-mode load balancer | PayGo (the Single tile, two or three copies) | FGSP sync, load balancer steers | A documented pattern, not a tile. Private traffic only |
| Active-passive on bare metal with VNI mobility | Any | Gratuitous ARP moves the interface | A pattern, one zone |
| BGP over GRE | Any with BGP | Active-active over Transit Gateway tunnels | A pattern |
| FortiGate Security Appliance 10 Gbps (Classic) | Classic | Classic | Deprecated: no orders since 17 December 2025, no support after 31 December 2026 |
| Virtual FortiGate Security Appliance (Classic) | Classic | Classic | Classic, not VPC |

## Why this estate uses the cross-zone pair

- The [VPC firewall options page](https://cloud.ibm.com/docs/classic-to-vpc?topic=classic-to-vpc-vpc-firewall-options) labels the PayGo tiles "(recommended)" and says PayGo is the starting point for most workloads.
- The cross-zone tile is the only one with a public address range, which is what lets the public entry address move between zones. A floating IP cannot cross zones.
- IBM's transit VPC pattern says east-west inspection uses a Transit Gateway ingress route in the hub that points at the active firewall, and a spoke egress route that never changes. On failover only the hub's routes change.
- A route-mode load balancer is not needed for active-passive. IBM keeps it for active-active, and for one case in the active-passive pattern: a bypass-mode load balancer in front of a virtual private endpoint, so that return traffic follows the egress route.

## What it costs

The smallest plan on every PayGo tile is 2 vCPU, ATP, profile `cx2-2x4`. IBM's list price on its [plans page](https://cloud.ibm.com/docs/licensed-firewall?topic=licensed-firewall-about-firewall-license-plans-and-instance-profiles) is $0.17 per vCPU per hour for ATP, so $0.34 an hour per firewall. A pair is $0.68 an hour, plus four floating IPs and a public address range per pair. The catalogue lists a floating IP and a public address range at $0.006 an hour each in us-east. The plans page does not say whether the profile's own price is on top. Prices are FortiGate list prices at the time of writing; check the current price in the IBM Cloud catalog.

The ATP plan has no web or content filtering, and no secure DNS filtering. It does intrusion prevention, antivirus and routing. A goal of web filtering needs UTP, which IBM lists at $0.44 per vCPU per hour at 2 vCPU: more than twice the ATP price. **IBM says the licence plan cannot be changed after deployment.** The server's size can change. Choose the plan before the build.

## What the tile does not build

- The cross-zone tile creates one route table, for the public address range. It creates no hub ingress table and no spoke routes.
- The tile creates every network interface with IP spoofing off. IBM says spoofing must be on when a server is the next hop of a custom route, and only a user with the IAM role IP Spoofing Operator can change it.
- The tile's security groups let in only their own members. A rule for spoke traffic into port2 is needed.
- The connector's API key is written into the FortiGate. IBM documents no least-privilege role for it.
- Nobody documents that the connector updates a custom ingress table: IBM's pages and a 2 October 2026 IBM blog say it does, while Fortinet's guide for the bring-your-own-licence active-passive pair says "You cannot use non-default route tables for the internal subnet's route table failover in IBM VPC." Chapter 89 runs the test.

## IBM's pages and names that mislead

- The 2026 IBM blogs call the VPC PayGo FortiGate "vFSA". IBM's own `docs/vfsa` is the Classic gateway appliance, a different product.
- The repository `IBM-Cloud/vpc-transit` was archived on 1 September 2026 and is read-only. IBM's transit tutorial still links it.
- IBM's docs and the tile disagree on the security group rules for the heartbeat ports.
- The older pages and repositories, such as the 2022 `cloud-design-dev` lab repository, describe BYOL builds.

## Next steps

Chapter 84 builds the hub's subnets.

## Where these come from

- [VPC firewall options](https://cloud.ibm.com/docs/classic-to-vpc?topic=classic-to-vpc-vpc-firewall-options): the tiles, the recommendation, the cross-zone failover details.
- [Deploying a cross-zone HA pair](https://cloud.ibm.com/docs/licensed-firewall?topic=licensed-firewall-deploy-ha-cross-zone): the inputs and ports.
- [Licence plans and instance profiles](https://cloud.ibm.com/docs/licensed-firewall?topic=licensed-firewall-about-firewall-license-plans-and-instance-profiles): the plans and prices.
- [Transit VPC pattern](https://cloud.ibm.com/docs/pattern-transit-vpc?topic=pattern-transit-vpc-transit-vpc): east-west inspection and failover.
- [About IP spoofing](https://cloud.ibm.com/docs/vpc?topic=vpc-ip-spoofing-about): the role and the rule.
