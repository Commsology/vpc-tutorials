# Building a hub-and-spoke estate on IBM Cloud VPC
<!-- evidence: none -->
<!-- style: v1 -->

Learn what the series builds, how its checkpoints let you start at any series, what it costs to run once, and which rules keep the lab account tidy.

This is the introduction to a series of tutorials. The chapters build one estate on IBM Cloud VPC, from an empty account to a hub-and-spoke network with FortiGate firewalls in two regions. Each chapter has steps, and some compare options and have no steps. The readers are VMware administrators who know vSphere and NSX, so chapter 2 maps their terms to VPC terms.

![The nine series of the estate in build order, from series 1 Foundations to series 9 End to end, inside one IBM Cloud account and the resource group vpct-lab.](images/00/series-overview.drawio.svg)

[Download the diagram](images/00/series-overview.drawio.svg) to open and edit it in draw.io.

The diagram shows the series in the order the chapters build them. Each series adds to what the series before it built.

1. Series 1, Foundations, chapters 10 to 17.
2. Series 2, Your first VPC, chapters 20 to 28.
3. Series 3, Compute, chapters 30 to 38.
4. Series 4, Storage and backup, chapters 40 to 49.
5. Series 5, Load balancing and DNS, chapters 50 to 57.
6. Series 6, Private access and security, chapters 60 to 67.
7. Series 7, Connecting VPCs and sites, chapters 70 to 79.
8. Series 8, Routing and firewalls, chapters 80 to 89.
9. Series 9, End to end, chapters 90 to 96.

## Terms used in this tutorial

- **Estate**: everything the chapters build, taken together. A diagram of the finished estate is in the target estate image.
- **Series**: a group of chapters with one number. Series 4 is chapters 40 to 49.
- **Checkpoint**: the estate as it stands at the end of a series, built from one Terraform module.
- **Hub VPC**: the VPC that holds the firewalls and VPN gateways. Traffic between spokes, to and from the internet, and to and from the on-premises site passes through it.
- **Spoke**: a VPC joined to the hub through a Transit Gateway: prod, dev and shared services.
- **Recovery region**: us-south, where series 9 rebuilds the estate after a loss of us-east.

## What the series builds

The primary region is us-east and the recovery region is us-south. The names, the address plan and the lab rules are in the lab plan.

| Series | Chapters | What the reader ends with |
|---|---|---|
| 1 Foundations | 10 to 17 | A logged-in CLI, resource groups, IAM, Terraform and Schematics |
| 2 Your first VPC | 20 to 28 | A VPC, subnets, network ACLs, security groups, a server and a bastion |
| 3 Compute | 30 to 38 | Images, templates, instance groups, dedicated hosts |
| 4 Storage and backup | 40 to 49 | Block and file storage, snapshots, Backup for VPC, Backup and Recovery |
| 5 Load balancing and DNS | 50 to 57 | Load balancers, TLS, DNS Services, Private Path |
| 6 Private access and security | 60 to 67 | Private endpoints, restrictions, logs, monitoring, compliance, revoking client certificates |
| 7 Connecting VPCs and sites | 70 to 79 | A simulated site, VPNs, Transit Gateways, DNS sharing |
| 8 Routing and firewalls | 80 to 89 | Route tables, a hub, FortiGate firewalls and their failover |
| 9 End to end | 90 to 96 | The whole estate from code, the recovery region, and its deletion |

## How the checkpoints work

One Terraform module describes the whole estate. A variable called `series`, from 1 to 9, says how far to build it. A reader who wants to start at series 5 applies the module with `series = 4`. Moving on is a change to one variable, so the estate grows in place, as it does for a reader working by hand. A checkpoint is correct when applying it from an empty account gives the same estate the chapters built by hand.

The module is the folder `terraform/estate`, and the script that checks it is `tools/estate-check.sh`. Both are in one download: [vpc-tutorials-estate.tar.gz](vpc-tutorials-estate.tar.gz). Download it from this page and unpack it. The folder it makes holds `terraform/` and `tools/`.

## What it costs

The lab plan's estimate, for one run of every chapter that builds something, at IBM's list prices read on 28 October 2026: about $664 at the low end and $1,824 at the high end, without the firewall licence. The FortiGate licence is included in IBM's FortiGate offering and is billed by the vCPU per hour: $0.34 an hour for the smallest plan on one firewall, which adds about $88 to $297 over a run. Series 8 and 9 are about three quarters of the total, because they keep the whole estate up for days. The estimate is a reference figure, not a budget.

Each series ends with its own clean-up, so the account is empty between sessions. Chapter 96 deletes everything and checks.

## The rules of the lab

- One resource group, `vpct-lab`, for both regions. Nothing goes in the default group.
- Every resource that takes tags carries four: `project:vpc-tutorials`, `owner:<you>`, `series:<n>` and `chapter:<nn>`.
- Resource IDs, such as `r014-...` and the UUIDs, in command output are examples. Yours differ. Where a command needs an ID, use the one from your own earlier output.
- Every name starts with `vpct-`. The default security group, network ACL and routing table of each VPC are renamed straight after the VPC is created.
- Use your own CLI configuration, so another session cannot change your target.
- Pin the region and the resource group in the same command as any write.

## Where to start

- A reader new to IBM Cloud starts at chapter 10.
- A reader who knows the account basics starts at chapter 20.
- A reader who wants the finished estate applies the checkpoint, in chapter 90.

## Next steps

Chapter 1 says how the chapters were tested. Chapter 2 maps vSphere and NSX terms to VPC terms.

## Where these come from

- `research/2026-10-28-lab-and-address-plan.md` and `research/2026-10-28-cost-estimate.md` in the source files of this series: the address plan, the checkpoints and the cost figures.
- `research/2026-10-28-curriculum-spec.md` in the same repository: the chapters.
