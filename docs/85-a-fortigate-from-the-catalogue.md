# Deploying one FortiGate firewall in the hub VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Deploy IBM's single FortiGate into vpct-hub, switch on IP spoofing for its private port, open its security group to the spokes, and add a hub ingress table.

This is chapter 85 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It starts after chapter 84. One firewall is enough to learn what the tile builds and what it leaves for you. Chapters 86 and 87 inspect traffic through it. Chapter 88 replaces it with a pair.

By the end you can do six things:

- Deploy the Single (IBM reseller) tile into the hub's public and private subnets.
- Find the firewall's ports, addresses and floating IP.
- Switch IP spoofing on for the private port.
- Add the security group rules that let spoke traffic in.
- Create the hub ingress route table and a route that sends spoke traffic to the firewall.
- Say what the tile does not do.

![The hub VPC vpct-hub in us-east with one FortiGate firewall between the public and private subnets of zone 1. Traffic from the Transit Gateway reaches port2 through a new hub ingress table.](images/85/fortigate-single.drawio.svg)

[Download the diagram](images/85/fortigate-single.drawio.svg) to open and edit it in draw.io.

The diagram shows the hub at the end of this chapter. The VPC and its subnets were built in chapter 84; bold labels are created here.

1. The firewall is created by the tile; the tile sets its name, `vpct-hub-fgt-licensed-fortigate-<suffix>`.
2. The floating IP `vpct-hub-fgt-publicip-zjzv` is on port1, `10.10.0.4`.
3. Port2, `10.10.1.4`, has IP spoofing switched on.
4. The security group `vpct-hub-fgt-sg-private-zjzv` gets rules that let the spokes in.
5. The hub ingress table `vpct-hub-tgw-ingress-rt` is for traffic that arrives from the Transit Gateway.
6. The route `vpct-hub-tgw-to-fgt-rt` sends `10.0.0.0/8` to port2.

## Terms used in this tutorial

- **Tile**: an offering in the IBM Cloud catalogue that deploys infrastructure from a template. IBM names this one "Fortinet FortiGate VM NGFW - Single (IBM reseller)".
- **Port1 and port2**: the firewall's public and private interfaces.
- **IP spoofing**: letting an interface send or receive packets with addresses that are not its own. A firewall that routes traffic needs it on.
- **Hub ingress table**: the hub's route table for traffic that arrives from the Transit Gateway.

## Before you begin

- Chapter 84 done: `vpct-hub-public-z1` and `vpct-hub-private-z1`.
- The user who deploys needs the IAM role IP Spoofing Operator to change spoofing. IBM says only that role can, even for administrators.
- A temporary IBM Cloud API key for the deployment, created for it and deleted afterwards (step 1).
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Firewall | `vpct-hub-fgt-z1-01` |
| Hub ingress table | `vpct-hub-tgw-ingress-rt`, ingress source Transit Gateway |

## What the tile builds and leaves

IBM's page for the Single tile lists one server with two network interfaces, a floating IP on port1, a log disk and two security groups. The apply in the lab made 14 resources:

- The tile created the server, two virtual network interfaces, two security groups, a log disk and a floating IP on port1.
- It created every interface with IP spoofing off and infrastructure NAT on.
- Its private security group had one rule: outbound to its own members. No rule let anything in, and none let spoke traffic reach port2.
- It created no hub ingress table and no spoke routes.
- The tile asks for an IBM Cloud API key. IBM's page asks for "An IBM Cloud API key with sufficient permissions to create VPC resources".
- The licence is included, billed by the vCPU per hour. The plan decides the size (step 1).

## Other options

How to run a firewall in the hub:

| Option | When to pick it | Notes |
|---|---|---|
| Single tile (this chapter) | Learn the build, no high availability | One zone, no failover |
| Cross-zone A/P HA tile (chapter 88) | Production | Two firewalls, two zones |
| Active-active with a load balancer | Throughput | Private traffic only; not built |

## Step 1: Deploy the tile

IBM's page deploys the tile in the console. The catalogue plug-in does the same from the CLI. The tile is an offering in IBM's catalogue (`ibm-fortigate-terraform-payg`, version 8.0.2) that installs into a Schematics workspace.

Create a temporary API key for the deployment, and delete it when the firewall is gone. Write the inputs to a file that only you can read, and pass it:

```sh
ibmcloud iam api-key-create vpct-fortigate-tile --file fgt-apikey.json
ibmcloud catalog install --version-locator <version-locator> --override-values values.json \
  --workspace-name vpct-hub-fgt-ws --workspace-region us-east --workspace-rg-id <vpct-lab-group-id> \
  --workspace-tags project:vpc-tutorials,owner:<your-user-name>,series:8,chapter:85 --wait false
```

The inputs in `values.json` are `CLUSTER_NAME` (`vpct-hub-fgt`), `IBMCLOUD_API_KEY`, `REGION` (`us-east`), `SSH_PUBLIC_KEY` (`vpct-lab-key`), `SUBNET1` and `SUBNET2` (the IDs of `vpct-hub-public-z1` and `vpct-hub-private-z1`), `VPC` (`vpct-hub`), `ZONE1` (`us-east-1`) and `RESOURCE_GROUP` (`vpct-lab`). The plan input keeps its default.

```text
$ ibmcloud catalog install --version-locator <version-locator> --override-values values.json --workspace-name vpct-hub-fgt-ws --workspace-region us-east --workspace-rg-id <vpct-lab-group-id> --workspace-tags project:vpc-tutorials,owner:<your-user-name>,series:8,chapter:85 --wait false
Attempting install of Fortinet FortiGate VM NGFW - Single (IBM reseller) version 8.0.2...
Schematics workspace:
<link to the workspace jobs page in the Schematics console>
Install request successful
OK
```
<!-- ev: s1 -->

**Protect the key.** The install put `IBMCLOUD_API_KEY` in the workspace as an ordinary value, and a read of the workspace showed it in clear text. Update the workspace and mark the variable secure with `ibmcloud schematics workspace update --id <workspace-id> --file vars.json`, and put `"secure": true` on that variable. **The file replaces the whole variable list.** A file with one variable leaves the workspace with one variable. The lab sent only the key, wiped all the other inputs, and a later destroy failed in its refresh step with "identifier value must not be empty". Send every input again, with the key marked secure. Check with `workspace get` that the key reads "Sensitive value stored on server" and that the other inputs are still there. A workspace that is applying is locked, so the update has to wait until the apply has finished.

The apply took about two minutes, 14 resources. Watch it with `ibmcloud schematics logs --id <workspace-id>`. The outputs are the floating IP, the two security group names and IDs, the user name `admin` and the profile the plan chose.

**The default plan is not the smallest.** The apply chose the profile `cx3d-8x20`: 8 vCPU. That is not the 2 vCPU ATP plan of chapter 83. At IBM's list prices the 8 vCPU choice costs several times as much an hour. The plan is an input, `CATALOG_OFFERING_PLAN_CRN`, and the catalogue gives no list of the plan CRNs through the CLI or API in this account, so the console's plan selector is the way to pick the small plan. The lab ran the default.

**Where the tile puts things.** The instance, both interfaces, the floating IP, the log disk and the boot volume were created in the `Default` resource group, although `RESOURCE_GROUP` was `vpct-lab`. Only the two security groups landed in `vpct-lab`. The names carry a random four-letter suffix, and the boot volume has a name IBM made up. None of it was tagged. Fix what you can after the apply: rename the boot volume (`volume-update --name`) and tag everything with `resource tag-attach`. A resource cannot change group, so it stays in `Default` until you delete it.

## Step 2: Find the firewall

```sh
ibmcloud is instance <fgt-instance-id> --output json | jq '.network_attachments'
ibmcloud is virtual-network-interface <vni-id> --output json
```

```text
$ ibmcloud is instance <fgt-instance-id> --output json | jq ...
{
  "name": "vpct-hub-fgt-licensed-fortigate-zjzv",
  "profile": "cx3d-8x20",
  "status": "running",
  "resource_group": "Default",
  "zone": "us-east-1",
  "network_attachments": [
    {
      "name": "vpct-hub-fgt-fgt-port1-zjzv",
      "primary_ip": "10.10.0.4",
      "vni": "vpct-hub-fgt-fgt-interface1-zjzv",
      "subnet": "vpct-hub-public-z1"
    },
    {
      "name": "vpct-hub-fgt-fgt-port2-zjzv",
      "primary_ip": "10.10.1.4",
      "vni": "vpct-hub-fgt-fgt-interface2-zjzv",
      "subnet": "vpct-hub-private-z1"
    }
  ]
}
$ ibmcloud is virtual-network-interface <port1-vni> / <port2-vni>   (port1, then port2 as read after step 3)
{"name":"vpct-hub-fgt-fgt-interface1-zjzv","resource_group":"Default","allow_ip_spoofing":false,"enable_infrastructure_nat":true,"security_groups":["vpct-hub-fgt-sg-public-zjzv"],"ips":["10.10.0.4"],"floating_ips":[]}
{"name":"vpct-hub-fgt-fgt-interface2-zjzv","resource_group":"Default","allow_ip_spoofing":true,"enable_infrastructure_nat":true,"security_groups":["vpct-hub-fgt-sg-private-zjzv"],"ips":["10.10.1.4"],"floating_ips":[]}
$ ibmcloud is floating-ip vpct-hub-fgt-publicip-zjzv --output json | jq ...
{"name":"vpct-hub-fgt-publicip-zjzv","resource_group":"Default","target":"vpct-hub-fgt-fgt-interface1-zjzv","target_type":"virtual_network_interface"}
```
<!-- ev: s2 -->

The interfaces are virtual network interfaces, bound to the server as network attachments. Port1 is `10.10.0.4` and port2 is `10.10.1.4`.

The instance is called `vpct-hub-fgt-licensed-fortigate-<suffix>`, not `vpct-hub-fgt-z1-01`: the tile sets the name. It is in the `Default` group, so `ibmcloud is instances` does not list it under the lab's group; read it by ID from the apply output or the workspace. Write down the port2 address. It is the next hop of the route in Step 5.

## Step 3: Switch on IP spoofing for port2

IBM says that a server that is the next hop of a custom route needs spoofing on. If the tile made virtual network interfaces:

```sh
ibmcloud is virtual-network-interface-update <port2-vni-id> --allow-ip-spoofing true
```

```text
$ ibmcloud is virtual-network-interface-update vpct-hub-fgt-fgt-interface2-zjzv --allow-ip-spoofing true
Name                            vpct-hub-fgt-fgt-interface2-zjzv
Allow source IP spoofing        true
```
<!-- ev: s3 -->

The update was accepted with infrastructure NAT left on, for a user with the account's administrator access. A service ID with the Editor role on VPC infrastructure Services in the resource group, and no IP Spoofing Operator role, could read the interfaces and rename one, but its request to set `--allow-ip-spoofing true` failed with `not_authorized`: "The user is missing the following IAM permission: is.virtual-network-interface.virtual-network-interface.manage-ip-spoofing". The interface stayed unchanged.

The tile created the interface, so a later apply of the Schematics workspace can set spoofing back to off.

## Step 4: Open the security group to the spokes

The private group has one rule, outbound to its own members, so nothing can come in. Add the spoke ranges, and name each rule:

```sh
ibmcloud is security-group-rule-add <private-sg> inbound tcp --remote 10.20.0.0/16 --name hub-fgt-tcp-from-prod --vpc vpct-hub
ibmcloud is security-group-rule-add <private-sg> inbound tcp --remote 10.30.0.0/16 --name hub-fgt-tcp-from-dev --vpc vpct-hub
ibmcloud is security-group-rule-add <private-sg> inbound icmp --remote 10.0.0.0/8 --name hub-fgt-icmp-from-estate --vpc vpct-hub
```

```text
$ ibmcloud is security-group-rules vpct-hub-fgt-sg-private-zjzv   (as the tile made it)
outbound	icmp_tcp_udp	vpct-hub-fgt-sg-private-zjzv	allow-outbound-to-same-sg
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-private-zjzv inbound tcp --remote 10.20.0.0/16 --name hub-fgt-tcp-from-prod --vpc vpct-hub
Direction              inbound
Protocol               tcp
Name                   hub-fgt-tcp-from-prod
Remote                 10.20.0.0/16
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-private-zjzv inbound tcp --remote 10.30.0.0/16 --name hub-fgt-tcp-from-dev --vpc vpct-hub
Direction              inbound
Protocol               tcp
Name                   hub-fgt-tcp-from-dev
Remote                 10.30.0.0/16
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-private-zjzv inbound icmp --remote 10.0.0.0/8 --name hub-fgt-icmp-from-estate --vpc vpct-hub
Direction    inbound
Protocol     icmp
Name         hub-fgt-icmp-from-estate
Remote       10.0.0.0/8
$ ibmcloud is security-group-rules vpct-hub-fgt-sg-public-zjzv   (as the tile made it)
outbound	udp	53	0.0.0.0/0	allow-outbound-fortiguard-dns-udp-53
outbound	tcp	443	0.0.0.0/0	allow-outbound-fortiguard-licensing-tcp-443
outbound	tcp	8890	0.0.0.0/0	allow-outbound-fortiguard-updates-tcp-8890
outbound	tcp	853	0.0.0.0/0	allow-outbound-dns-over-tls-tcp-853
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-public-zjzv inbound tcp --port-min 443 --port-max 443 --remote <your-address>/32 --name hub-fgt-mgmt-443 --vpc vpct-hub
Direction              inbound
Protocol               tcp
Name                   hub-fgt-mgmt-443
Remote                 <your-address>/32
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-public-zjzv inbound tcp --port-min 22 --port-max 22 --remote <your-address>/32 --name hub-fgt-mgmt-22 --vpc vpct-hub
Direction              inbound
Protocol               tcp
Name                   hub-fgt-mgmt-22
Remote                 <your-address>/32
```
<!-- ev: s4 -->

The public group has outbound rules only (DNS, licensing on 443, updates on 8890 and DNS over TLS). The last two rules let your own address reach the firewall's web page and SSH.

## Step 5: Create the hub ingress table and the route

```sh
ibmcloud is vpc-routing-table-create vpct-hub --name vpct-hub-tgw-ingress-rt --transit-gateway-ingress true
ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.0.0.0/8 --action deliver --next-hop 10.10.1.4 --name vpct-hub-tgw-to-fgt-rt
```

```text
$ ibmcloud is vpc-routing-table-create vpct-hub --name vpct-hub-tgw-ingress-rt --transit-gateway-ingress true
Name                                       vpct-hub-tgw-ingress-rt
Status                                     pending
Route Transit Gateway Ingress              true
$ ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.0.0.0/8 --action deliver --next-hop 10.10.1.4 --name vpct-hub-tgw-to-fgt-rt
Name          vpct-hub-tgw-to-fgt-rt
Action        deliver
Status        stable
Destination   10.0.0.0/8
Priority      2
Next hop      10.10.1.4
Zone          us-east-1
```
<!-- ev: s5 -->

Traffic from the Transit Gateway to the hub's range reaches the firewall's port2. Chapter 86 sends spoke traffic here and sets the firewall's rules.

## What the tile does not do

It does not set IP spoofing, open port2 to the spokes, create a hub ingress table or routes, or add the spoke routes. Steps 3 to 5 do the first four. Chapter 86 adds the spoke routes. It also does not honour the lab's group rule, as step 1 shows.

## What can go wrong

- Traffic arrives at the firewall and is dropped. Spoofing is off, or the security group has no rule.
- A route to a next hop that is not an address of the firewall. The API accepts it and packets vanish.
- A later Schematics apply changes the interface back. Keep the workspace unchanged until you finish.
- The default plan is far larger than the one chapter 83 describes. Read `selected_vsi_profile` in the apply output.
- The key sits in clear text in the workspace until you mark it secure.

## Next steps

Chapter 86 inspects traffic between the spokes. To remove the firewall while the series is paused, delete the deployment from its Schematics workspace, then the ingress table:

```sh
ibmcloud is vpc-routing-table-delete vpct-hub vpct-hub-tgw-ingress-rt -f
```

A FortiGate costs $0.34 an hour for its licence plus the server. Do not leave it running.

```text
$ ibmcloud schematics destroy --id <workspace-id> --force
Initiating destroy... OK
$ ibmcloud schematics workspace get --id <workspace-id>   (after the destroy finished)
Status: FAILED
$ ibmcloud is instance <fgt-instance-id>   (the firewall was still there, in the Default group)
vpct-hub-fgt-licensed-fortigate-<suffix>   running
$ ibmcloud is floating-ip-release <floating-ip-id> -f
Floating IP vpct-hub-fgt-publicip-<suffix> is deleted.
$ ibmcloud is instance-delete <fgt-instance-id> -f
Deletion request for instance vpct-hub-fgt-licensed-fortigate-<suffix> has been accepted.
$ ibmcloud is virtual-network-interface-delete <port1-vni-id> -f ; ibmcloud is virtual-network-interface-delete <port2-vni-id> -f
virtual network interface <port1-vni-id> is deleted.
virtual network interface <port2-vni-id> is deleted.
$ ibmcloud is volume-delete <log-disk-id> -f
$ ibmcloud is security-group-delete <private-sg-id> -f ; ibmcloud is security-group-delete <public-sg-id> -f
Security group vpct-hub-fgt-sg-private-<suffix> is deleted.
Security group vpct-hub-fgt-sg-public-<suffix> is deleted.
$ ibmcloud is vpc-routing-table-delete vpct-hub vpct-hub-tgw-ingress-rt -f
Routing table vpct-hub-tgw-ingress-rt is deleted.
```
<!-- ev: s6 -->

**The destroy failed in the lab, and the firewall was still running.** The workspace ended in `FAILED` and none of the 14 resources was gone. The lab deleted the workspace before reading its log. The cause is almost certainly the one chapter 88 found in its own failed destroy: the workspace update in step 1 had replaced the whole variable list with the API key alone. Read the log with `ibmcloud schematics logs --id <workspace-id>` before you delete the workspace. Then delete by hand: the instance, its interfaces, the floating IP, the log disk and the security groups. The resources are in the `Default` group, so `ibmcloud is instances` does not list them under `vpct-lab`; use their IDs. A group cannot be deleted while an interface still uses it, so delete the interfaces first.

## Where these come from

- [VPC firewall options](https://cloud.ibm.com/docs/classic-to-vpc?topic=classic-to-vpc-vpc-firewall-options): the tiles.
- [About IP spoofing](https://cloud.ibm.com/docs/vpc?topic=vpc-ip-spoofing-about): the role and the rule.
- `research/2026-10-28-fortigate-research.md`, sections 2 and 5: what the tile builds, from its Terraform source.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `virtual-network-interface-update`, `vpc-routing-table-create`, `vpc-routing-table-route-create`.
