# Build a hub-and-spoke IBM Cloud VPC estate, step by step

These tutorials build one IBM Cloud VPC estate, from an empty account to a two-region hub-and-spoke network with Transit Gateways and FortiGate firewalls.

The series is written for infrastructure admins who know VMware. Each chapter adds to the same
estate, and together the chapters use every VPC product.

![The finished estate: a hub VPC with a FortiGate HA pair, three spoke VPCs joined by a Transit Gateway, a simulated on-premises site, and a recovery region in us-south](images/target-estate.drawio.svg)

[Download the diagram](images/target-estate.drawio.svg) to edit it in draw.io.

The diagram shows the estate when every series is done. A tag such as (S8) names the series that
builds an item.

- **Outside IBM Cloud:** internet users, remote admins, and a simulated on-premises site. The
  on-premises site connects through a site-to-site VPN. Direct Link is described but not built.
- **Account-wide services:** IAM, context-based restrictions, Key Protect, Secrets Manager,
  Object Storage, Monitoring, Cloud Logs, flow logs, Activity Tracker, Security and Compliance
  Center, Schematics, and IBM Cloud Backup and Recovery.
- **Hub VPC, us-east:** two zones. Each zone has a public, a private, an HA heartbeat and an HA
  management subnet for its FortiGate. Zone 1 also has a VPN subnet for the site-to-site VPN
  gateway and the client VPN server. FortiGate A is active and FortiGate B is standby. A public
  address range carries internet traffic to the active FortiGate. The hub's ingress route table
  sends traffic from the spokes to the active FortiGate.
- **Spoke VPCs, us-east:** prod (web and app tiers with load balancing, autoscaling, block and
  file storage), dev, and shared services (DNS, private endpoints, a bastion host, a Private
  Path service, and the Backup and Recovery connector). A local Transit Gateway joins them to
  the hub.
- **Recovery region, us-south:** a recovery hub with one FortiGate and a recovery spoke, joined
  to the primary hub by a global Transit Gateway. Snapshot copies and a file share replica arrive
  there from prod.

## New to IBM Cloud and no account yet?

Start with the [course](https://www.commsology.com/courses/vpc/video/): short interactive units that teach the same estate with real recorded output, and need no IBM Cloud account. Each unit ends by naming the chapter that builds what it taught.

## The series

The series and the chapters in each:

| Series | Chapters | What it adds to the estate |
|---|---|---|
| Getting started | 00–02 | how to use the series, how it was tested, VMware to VPC terms |
| 1. Foundations | 10–17 | account, access, CLI, Terraform and Schematics |
| 2. Your first VPC | 20–28 | the prod VPC: subnets, ACLs, security groups, gateways, a first server |
| 3. Compute | 30–38 | images, user data, placement, dedicated hosts, instance groups |
| 4. Storage and backup | 40–49 | block and file storage, encryption, snapshots, VPC Backup, Backup and Recovery |
| 5. Load balancing and DNS | 50–57 | load balancers, certificates, DNS Services, Private Path |
| 6. Private access and security | 60–67 | private endpoints, access restrictions, logs, monitoring, compliance, revoking client certificates |
| 7. Connecting VPCs and sites | 70–79 | VPNs, Transit Gateways, Direct Link, shared DNS |
| 8. Routing and firewalls | 80–89 | route tables, firewall options, the hub VPC, FortiGate, an HA pair and failover |
| 9. End-to-end | 90–96 | the recovery region, a recovery and failback, teardown |

Each series ends with a checkpoint: Terraform, run by Schematics, that builds the estate as it
stands at that point. Apply the checkpoint before a series to start there.

All of these chapters are written. Of the 84 chapters, 71 were run in a lab account, 10 are cited from IBM pages and were not run, and 3 are introductions with no steps. Chapter 01 explains the difference.
