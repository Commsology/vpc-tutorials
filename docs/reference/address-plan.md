# The address plan for the IBM Cloud VPC estate
<!-- evidence: none -->
<!-- style: v1 -->

Look up the address range, zone prefix and subnet of every VPC in the series, the client VPN pool and the ranges to avoid, so that no two networks overlap.

This page is a reference for the series on building a hub-and-spoke IBM Cloud VPC estate. Every VPC uses manual address prefix management, so IBM's default prefixes are not created and nothing overlaps when the VPCs are joined. Each VPC has one `/16`, each zone one `/18` prefix, and subnets are `/24`.

![Two regions. In us-east the VPCs vpct-hub, vpct-prod, vpct-dev, vpct-shared and vpct-onprem, each with one range. In us-south the VPCs vpct-dr-hub and vpct-dr-prod.](../images/ref/address-plan.drawio.svg)

[Download the diagram](../images/ref/address-plan.drawio.svg) to open and edit it in draw.io.

The diagram shows the VPC ranges of the plan. Nothing in it is built by this page.

1. Each VPC has one /16 range and each zone one /18 prefix.
2. The client VPN pool is 172.16.0.0/22.

## VPC ranges

How the VPCs are laid out:

| VPC | Region | VPC range | Zone 1 | Zone 2 | Zone 3 |
|---|---|---|---|---|---|
| `vpct-hub` | us-east | `10.10.0.0/16` | `10.10.0.0/18` | `10.10.64.0/18` | not used |
| `vpct-prod` | us-east | `10.20.0.0/16` | `10.20.0.0/18` | `10.20.64.0/18` | `10.20.128.0/18` |
| `vpct-dev` | us-east | `10.30.0.0/16` | `10.30.0.0/18` | `10.30.64.0/18` | `10.30.128.0/18` |
| `vpct-shared` | us-east | `10.40.0.0/16` | `10.40.0.0/18` | `10.40.64.0/18` | `10.40.128.0/18` |
| `vpct-onprem` | us-east | `192.168.0.0/16` | `192.168.0.0/18` | not used | not used |
| `vpct-dr-hub` | us-south | `10.110.0.0/16` | `10.110.0.0/18` | `10.110.64.0/18` | not used |
| `vpct-dr-prod` | us-south | `10.120.0.0/16` | `10.120.0.0/18` | `10.120.64.0/18` | `10.120.128.0/18` |

The client VPN pool is `172.16.0.0/22` (chapter 72).

The series builds only the zone prefixes it needs: one for `vpct-dev` (zone 1, chapter 73), one for `vpct-shared` (zone 1, chapter 54), two for `vpct-hub` and three for `vpct-prod`. The other ranges in the table are reserved by the plan.

## Subnets in zone 1

Zone 2 uses the third octet plus 64. Zone 3 uses plus 128.

| VPC | Subnet | Zone 1 range | Chapter |
|---|---|---|---|
| `vpct-hub` | public (firewall port1) | `10.10.0.0/24` | 84 |
| `vpct-hub` | private (port2) | `10.10.1.0/24` | 84 |
| `vpct-hub` | heartbeat (port3) | `10.10.2.0/24` | 84 |
| `vpct-hub` | management (port4) | `10.10.3.0/24` | 84 |
| `vpct-hub` | VPN gateways | `10.10.4.0/24` | 84 |
| `vpct-prod` | web | `10.20.0.0/24` | 21 |
| `vpct-prod` | app | `10.20.1.0/24` | 21 |
| `vpct-prod` | management (bastion) | `10.20.2.0/24` | 21 |
| `vpct-prod` | VPN gateway and VPN server | `10.20.3.0/24` | 71 |
| `vpct-dev` | app | `10.30.0.0/24` | 73 |
| `vpct-shared` | services | `10.40.0.0/24` | 54 |
| `vpct-onprem` | servers | `192.168.0.0/24` | 70 |
| `vpct-onprem` | VPN gateway | `192.168.1.0/24` | 71 |

## Fixed addresses

| What | Address |
|---|---|
| On-premises DNS server | `192.168.0.10` |
| Firewall node 1 ports (chapter 88) | `10.10.0.10`, `10.10.1.10`, `10.10.2.10`, `10.10.3.10` |
| Firewall node 2 ports (chapter 88) | `10.10.64.10`, `10.10.65.10`, `10.10.66.10`, `10.10.67.10` |

## Ranges to avoid

IBM reserves `161.26.0.0/16` and `166.8.0.0/14` for service networks that every VPC reaches. IBM's CLI reference also lists `127.0.0.0/8`, `169.254.0.0/16` and `224.0.0.0/4` as ranges the client VPN pool must not overlap.

## Where these come from

- `research/2026-10-28-lab-and-address-plan.md`: the address plan.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the reserved ranges of the client VPN pool.
- Chapters 21, 54, 70, 71, 72, 73, 84 and 88 of this series: the subnets added later.
