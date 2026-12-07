# Glossary of terms for the IBM Cloud VPC estate series
<!-- evidence: none -->
<!-- style: v1 -->

Look up the term the series uses for each thing, what it means, and the shorter names IBM or the community use for the same thing.

This page is a reference. The series uses one word for each thing. Where IBM's pages use another word, the entry says so.

![The hub VPC vpct-hub holds the FortiGate. A Transit Gateway joins it to the prod, dev and shared spoke VPCs. The simulated site vpct-onprem reaches the firewall by VPN.](../images/ref/glossary.drawio.svg)

[Download the diagram](../images/ref/glossary.drawio.svg) to open and edit it in draw.io.

The diagram shows the terms in one picture. Nothing in it is built by this page.

1. The hub VPC holds the firewalls.
2. The spokes join the hub through the Transit Gateway.

## The estate

| Term | Meaning | Not used |
|---|---|---|
| estate | Everything the chapters build, taken together | the environment, the landing zone |
| lab | The IBM Cloud account and resource group the chapters are run in | the reader's account |
| series | A group of chapters with one number. Series 4 is chapters 40 to 49 | module, part, section |
| checkpoint | The estate as it stands at the end of a series, built by one Terraform module | snapshot, baseline |
| hub VPC (`vpct-hub`) | The VPC that holds the firewalls and VPN gateways | transit VPC, security VPC |
| spoke | A VPC joined to the hub through the Transit Gateway: prod, dev, shared services | workload VPC, edge VPC |
| on-premises site (`vpct-onprem`) | The VPC that stands in for a customer data centre. It is simulated | on-prem, the DC |
| recovery region, recovery hub, recovery spoke | us-south and what series 9 builds there | DR site, secondary |

## IBM Cloud products

| Term | Meaning | Short form | Not used |
|---|---|---|---|
| virtual server instance | A virtual machine in a VPC | server | VSI, VM |
| bare metal server | A dedicated physical server in a VPC | | BM, BMS |
| virtual network interface | An interface object that holds a server's address and its settings | network interface | VNI (except in a command) |
| reserved IP | An address in a subnet that you keep for one purpose | | static IP |
| security group | A stateful set of rules attached to an interface | | SG |
| network ACL | A stateless set of rules attached to a subnet | ACL | firewall |
| public gateway | Outbound-only internet access for a subnet | | NAT gateway |
| floating IP | A public address mapped to one interface | | elastic IP |
| public address range | A block of public addresses bound to one VPC zone, used as a route destination | | |
| route table | A set of routes. IBM uses "routing table" as well | | routing table |
| Transit Gateway | The service that joins VPCs and other networks | | TGW (except in a command) |
| virtual private endpoint | A private address in your VPC for an IBM Cloud service | endpoint | VPE (except in a command) |
| application load balancer | A layer 7 load balancer | ALB | |
| network load balancer | A layer 4 load balancer | NLB | |
| IBM Cloud Backup and Recovery | The backup service with agents and a connector | Backup and Recovery | BRS, BaaS |
| backup policy | A schedule that snapshots tagged volumes (Backup for VPC) | | "backup service" |
| FortiGate | The firewall the estate uses, from the IBM catalogue | the firewall | Fortinet (that is the company), NGFW |
| Schematics workspace | The Schematics object that holds a Terraform module and its state | workspace | |
| Workload Protection | IBM Cloud Security and Compliance Center Workload Protection | | |

## Words about the work

| Term | Meaning |
|---|---|
| evidence file | The test record of one chapter, in the repository folder `evidence/` |
| executed | The chapter's steps were run in the lab |
| cited | The chapter rests on IBM pages that were read and linked, and nothing was run |
| spoof, IP spoofing | Letting an interface send or receive packets with addresses that are not its own. A firewall that is the next hop of a route needs it on |
| ingress route table | A route table for traffic that enters a VPC from a source: the internet, a Transit Gateway, Direct Link or another zone |
| next hop | The address, or VPN connection, a route sends packets to |

## Where these come from

- `CONTEXT.md` in the source files of this series: the words the series uses.
- IBM's names are IBM's, as its documentation writes them.
