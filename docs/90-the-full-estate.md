# Building the full estate from the series 9 checkpoint
<!-- evidence: executed -->
<!-- style: v1 -->

Apply the estate module at series 9 to build the whole IBM Cloud VPC estate from code, check it against the address plan, and run the hygiene and cost checks.

This is chapter 90 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the first chapter of series 9, End to end. Chapters 20 to 89 built the estate by hand. This chapter builds the same estate from code, in one go, and checks it. A reader who skipped the series starts here.

![The finished estate: the account-wide services, the primary region us-east with the hub VPC, the prod, dev and shared spoke VPCs and the Transit Gateway, the recovery region us-south, the public network and the simulated on-premises site.](images/target-estate.drawio.svg)

[Download the diagram](images/target-estate.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate this chapter builds from code. Each label ends with the series (S1 to S9) that builds it.

1. S1, Foundations: IAM and Schematics.
2. S2, Your first VPC: the prod spoke VPC, security groups and ACLs, and the bastion host.
3. S3, Compute: the dev spoke VPC, servers, instance templates and groups, custom images and bare metal.
4. S4, Storage and backup: block volumes, file shares, Key Protect, Object Storage, snapshots, replicas and Backup and Recovery.
5. S5, Load balancing and DNS: the shared-services spoke VPC, the application load balancer, DNS Services, Secrets Manager and Private Path.
6. S6, Private access and security: private endpoints, context-based restrictions, Monitoring, Cloud Logs, flow logs, Activity Tracker and Security and Compliance.
7. S7, Connecting VPCs and sites: the simulated on-premises site, VPN, the local and global Transit Gateways and Direct Link.
8. S8, Routing and firewalls: the hub VPC with its FortiGate pair, the ingress route table and the public address range.
9. S9, End to end: the recovery region with its hub and spoke VPCs.

By the end you can do six things:

- Set the module's variables.
- Plan the module at `series = 9`.
- Apply the plan.
- Check the estate against the series 9 list.
- Run the hygiene check and the cost guard.
- Say what the module does not build.

## Terms used in this tutorial

- **Checkpoint**: the whole estate up to the end of a series, described by one Terraform module and built by applying it.
- **`series`**: the module's variable. Each resource is created only when `series` is at or past the series that introduces it.
- **Estate check**: the script `tools/estate-check.sh`, which lists what a series must have produced and checks it with the CLI.

## Before you begin

- Terraform 1.x and the IBM Cloud CLI installed, with the CLI logged in. The module installs and configures the firewalls with a zsh script that calls the CLI. A Schematics job has the CLI, `jq`, `python3` and `ssh` but no zsh, so the module runs with local Terraform.
- `IC_API_KEY` set in your shell. The module creates its own short-lived key for the firewall tile and deletes it when the module is destroyed.
- The module in the folder `terraform/estate` and the checks in the folder `tools`. Download both from this page.
- An SSH key named `vpct-lab-key` in us-east, which the module's `ssh_key_name` variable names by default, and the path to its private key for the firewall steps, which the `fgt_ssh_private_key_file` variable takes.
- The CLI targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

Everything in the lab plan up to series 9 that the module covers: the VPCs `vpct-prod`, `vpct-dev`, `vpct-shared` and `vpct-hub`, their subnets, the three prod servers, the security groups and ACLs, the Transit Gateways, the recovery region's `vpct-dr-hub` and `vpct-dr-prod`, and the two FortiGate pairs.

| What | Name |
|---|---|
| Module | `terraform/estate/` |
| Variable | `series = 9` |
| State | local, in the module folder |

## What the lab plan says about the checkpoint

- One Terraform root module describes the whole estate. A reader who wants to start at series 5 applies it with `series = 4`.
- Moving on is a change to one variable, so the estate grows in place.
- A checkpoint is done when applying it from an empty account gives the same estate the chapters built by hand. `tools/estate-check.sh <n>` checks it.
- The FortiGate is billed by the vCPU per hour. Destroy the firewalls whenever series 8 or 9 is paused.

## Other options

How to build the estate:

| Option | When to pick it | Notes |
|---|---|---|
| Terraform on your machine (this chapter) | The module installs the firewalls with the CLI | Chapter 14; you keep the state |
| Schematics workspace | A module that needs no CLI | Chapter 15; this module does not fit |
| By hand, chapters 20 to 89 | You want to learn each part | Hours of work |

## Step 1: Set the variables and plan

Write a variables file named `my.tfvars` in `terraform/estate` with your own public address as a `/32` in `admin_cidrs`, and the path to the private key in `fgt_ssh_private_key_file`. The module needs the key from series 8. SSH is never open to `0.0.0.0/0`.

```hcl
admin_cidrs              = ["<your-public-ip>/32"]
fgt_ssh_private_key_file = "<path-to-your-private-key>"
```

Then run the plan from the module folder:

```sh
cd terraform/estate
terraform init
terraform plan -input=false -var series=9 -var-file=my.tfvars -out=estate.tfplan
```

Without `-input=false` and `-var series=9` the command waits at a prompt.

## Step 2: Apply

```sh
terraform apply -input=false estate.tfplan
```

The firewall pairs take the longest, because each is installed from the catalogue and then waits for its virtual servers.

```text
$ terraform state list | wc -l
137
$ terraform state list | sed -E 's/\[.*//' | sort | uniq -c | sort -rn | head -8
  22 ibm_is_subnet.this
  12 ibm_resource_tag.defaults
  12 ibm_is_subnet.dr
  11 ibm_is_security_group_rule.shared_svc
   8 ibm_is_vpc_address_prefix.this
   6 ibm_resource_tag.dr_defaults
   5 ibm_is_vpc_address_prefix.dr
   4 ibm_tg_connection.local
```
<!-- ev: s1 -->

## Step 3: Check the estate

```sh
bash tools/estate-check.sh 9
```

```text
$ bash tools/estate-check.sh 9
estate-check: series 9: all present (58 items)
```
<!-- ev: s2 -->

## Step 4: Run the lab checks

```sh
bash tools/hygiene-check.sh
bash tools/cost-guard.sh
```

```text
$ bash tools/hygiene-check.sh      (after chapters 90 to 95, with the lab standing)
hygiene-check: 163 resources checked, 16 violations
$ bash tools/cost-guard.sh
us-east instance vpct-prod-web-z1-01 ... (the servers, volumes, snapshots, file share and balancer of the estate)
us-south instance vpct-dr-hub-fgt-fortigate1-eppk, vpct-dr-hub-fgt-fortigate2-eppk, vpct-dr-prod-test-z1-01 ...
global transit-gateway vpct-tgw-us-east, vpct-tgw-global, vpct-dr-tgw-local
cost-guard: FAIL: these cost money and no chapter is in progress. Tear them down.
```
<!-- ev: s3 -->

The hygiene violations that remain are the firewall tile's: it puts its floating IPs and log disks in the Default resource group and makes names of its own. The module tags the rest.

## What the module does not build

- DNS, load balancers, storage, snapshots and images (chapters 92 and 93 build them by hand).
- Custom ACLs on the dev, shared, hub and recovery subnets. They use their VPC's default ACL, which allows all traffic in and out, and rely on their security groups. Only the prod subnets have the custom ACLs of chapter 22.
- The chapter 47 and 48 connector and the backup source need agents installed on servers.
- Manual console steps: the Secrets Manager authorizations and the DNS sharing authorization.

## What can go wrong

- The apply fails on a quota. The account's limit on VPCs.
- The firewall tile needs a user API key, not a service ID. The module makes one.
- A resource has a name IBM made up. The hygiene check reports it.
- The module's local state is the only record. Keep the folder.

## Next steps

Chapter 91 builds the recovery region's path from the primary. To stop the cost while you read, destroy the firewalls first. Chapter 96 does it in order.

## Where these come from

- `research/2026-10-28-lab-and-address-plan.md`: the checkpoints, the address plan and the cost control.
- [Getting started with Terraform on IBM Cloud](https://cloud.ibm.com/docs/ibm-cloud-provider-for-terraform?topic=ibm-cloud-provider-for-terraform-getting-started): the provider and how it is configured.
- Chapter 14 of this series: Terraform with the IBM provider.
