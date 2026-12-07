# IBM Cloud CLI cheat sheet for the VPC estate series
<!-- evidence: none -->
<!-- style: v1 -->

Find the command the chapters use for each common task, with the plug-in it needs, and the habits that keep the shared lab account safe.

This page is a reference. Each command is the one a chapter uses. The chapter named gives the full steps. A tester reads `-h` for each command first, because the options in the chapters come from IBM's CLI reference and not from the installed plug-in's help.

![A terminal with its own IBMCLOUD_HOME runs the ibmcloud CLI, pinned to a region and the resource group vpct-lab. The hygiene and cost scripts read the tagged resources.](../images/ref/cli-cheat-sheet.drawio.svg)

[Download the diagram](../images/ref/cli-cheat-sheet.drawio.svg) to open and edit it in draw.io.

The diagram shows where the commands act. Nothing in it is built by this page.

1. Every command is pinned to a region and the group vpct-lab.
2. The check scripts read the tagged resources and fail when something is outside the group.

## Habits

- Use your own CLI configuration: `export IBMCLOUD_HOME=<your own folder>` before `ibmcloud login`, and link `~/.bluemix/plugins` into it.
- Pin the region and the group in the same command as any write: `ibmcloud target -r us-east -g vpct-lab`.
- Pass `--resource-group-name vpct-lab` on every create.
- Tag every resource that takes tags: `project:vpc-tutorials`, `owner:<you>`, `series:<n>`, `chapter:<nn>`.
- Never swallow errors when you check that something exists.
- Read `ibmcloud resource search` with care: it shows `No resource group` for VPC resources.

## Plug-ins

| Plug-in | Install | Used for |
|---|---|---|
| VPC infrastructure | `ibmcloud plugin install vpc-infrastructure` | `ibmcloud is ...` |
| Transit Gateway | `ibmcloud plugin install tg-cli` | `ibmcloud tg ...` |
| DNS Services | `ibmcloud plugin install cloud-dns-services` | `ibmcloud dns ...` |
| Backup and Recovery | `ibmcloud plugin install backup-recovery` | `ibmcloud backup-recovery ...` |
| Activity Tracker Event Routing | `ibmcloud plugin install atracker` | `ibmcloud atracker ...` |
| Secrets Manager | `ibmcloud plugin install secrets-manager` | chapter 51 |
| Key Protect | `ibmcloud plugin install key-protect` | chapter 42 |
| Cloud Object Storage | `ibmcloud plugin install cloud-object-storage` | chapters 32, 46, 62 |
| Schematics | `ibmcloud plugin install schematics` | chapters 15, 90, 95, 96 |

## Commands by task

| Task | Command | Chapter |
|---|---|---|
| Create a VPC with manual prefixes | `ibmcloud is vpc-create NAME --address-prefix-management manual --resource-group-name vpct-lab` | 20 |
| Create an address prefix | `ibmcloud is vpc-address-prefix-create NAME VPC ZONE CIDR` | 21 |
| Create a subnet | `ibmcloud is subnet-create NAME VPC --ipv4-cidr-block CIDR --resource-group-name vpct-lab` | 21 |
| Attach a public gateway | `ibmcloud is subnet-update SUBNET --pgw PGW --vpc VPC` | 24 |
| Create a server | `ibmcloud is instance-create NAME VPC ZONE PROFILE SUBNET --image IMAGE --keys KEY --pnac-name ... --resource-group-name vpct-lab` | 25 |
| Create a security group rule | `ibmcloud is security-group-rule-add SG inbound tcp --port-min N --port-max N --remote SOURCE --vpc VPC` | 23 |
| Create a route table | `ibmcloud is vpc-routing-table-create VPC --name NAME [--transit-gateway-ingress true]` | 80, 81 |
| Create a route | `ibmcloud is vpc-routing-table-route-create VPC TABLE --zone ZONE --destination CIDR --action deliver --next-hop ADDRESS` | 80 |
| Advertise routes | `ibmcloud is vpc-routing-table-update VPC TABLE --advertise-routes-to transit_gateway` | 82 |
| Create a Transit Gateway | `ibmcloud tg gateway-create --name NAME --location REGION --routing local` | 73 |
| Create a VPN gateway | `ibmcloud is vpn-gateway-create NAME SUBNET --mode route` | 71 |
| Create an endpoint gateway | `ibmcloud is endpoint-gateway-create --vpc VPC --target TARGET --target-type provider_cloud_service --sg SG` | 60 |
| Create a flow log collector | `ibmcloud is flow-log-create --bucket BUCKET --target VPC --target-type vpc` | 62 |
| Create a snapshot | `ibmcloud is snapshot-create --volume VOLUME --name NAME` | 43 |
| Create a Schematics workspace | `ibmcloud schematics workspace new --file workspace.json` | 15 |
| Plan and apply | `ibmcloud schematics plan --id WS` and `ibmcloud schematics apply --id WS --force` | 15 |
| Check for drift | `ibmcloud schematics job run --command-object workspace --command-object-id WS --command-name drift` | 95 |

## Checks that run against the lab

| Check | Command |
|---|---|
| Guard around `ibmcloud` | `tools/ic` |
| Inventory of the lab | `bash tools/collect-inventory.sh` |
| Names, tags and group | `bash tools/hygiene-check.sh` |
| Resources that cost money | `bash tools/cost-guard.sh` |

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the `ibmcloud is` commands.
- The chapters named in the table, and `tools/README.md`.
