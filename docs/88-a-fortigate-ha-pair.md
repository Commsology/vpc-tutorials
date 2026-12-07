# Deploying a cross-zone FortiGate HA pair in the hub
<!-- evidence: executed -->
<!-- style: v1 -->

Replace the single firewall with IBM's cross-zone active-passive pair, switch on IP spoofing for both private ports, and route the hub to the active one.

This is chapter 88 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It starts after chapter 87. The single firewall of chapter 85 has no failover. The pair runs one firewall in each of two zones. The active one carries traffic. If it fails, the passive one takes over.

By the end you can do six things:

- Remove the single firewall and its routes.
- Deploy the Cross Zone A/P HA (IBM reseller) tile into the eight hub subnets.
- Check the pair's high availability status.
- Switch on IP spoofing on both private ports.
- Point the hub routes at the active firewall's private port.
- Say what the connector changes when the active firewall changes.

![The hub VPC vpct-hub in two zones, each with one FortiGate and its four ports. The two firewalls see each other over the heartbeat on port3, and a new hub ingress table sends traffic from the Transit Gateway to port2 of node 1.](images/88/fortigate-ha-pair.drawio.svg)

[Download the diagram](images/88/fortigate-ha-pair.drawio.svg) to open and edit it in draw.io.

The diagram shows the hub at the end of this chapter. The VPC and its subnets were built in chapter 84; bold labels are created here.

1. The firewalls `vpct-hub-fgt-fortigate1-<suffix>` in zone 1 and `vpct-hub-fgt-fortigate2-<suffix>` in zone 2 are created by the tile, each with four ports in the public, private, heartbeat and management subnets.
2. Port2 of each node, `10.10.1.10` and `10.10.65.10`, has IP spoofing switched on.
3. The hub ingress table `vpct-hub-tgw-ingress-rt` is made again, and its routes name node 1 port2, `10.10.1.10`, as the next hop.
4. The tile makes a public address range with its own route table.

## Terms used in this tutorial

- **Active-passive pair**: two firewalls of which one carries traffic. FortiGate calls the cluster protocol FGCP.
- **Primary and secondary node**: the two members. The tile calls them FGT1 and FGT2.
- **SDN connector**: the FortiOS feature that calls the IBM Cloud API on failover to move routes and the public address range.
- **Heartbeat**: the traffic on port3 by which the nodes see each other.
- **Session pickup**: the secondary keeps the primary's sessions, so open connections can survive a failover.

## Before you begin

- Chapters 84 to 87 done, and their undo steps run. The single firewall of chapter 85 is deployed, or removed as in step 1.
- The IAM role IP Spoofing Operator for the user.
- An API key for the connector. IBM documents no least-privilege role for it. In a run with a service ID's key on the connector, the hub routes and the public address range's route followed a failover when the service ID held the Viewer and Editor roles on all VPC infrastructure Services in the resource group. They did not follow with the Viewer role alone, or with Viewer plus Editor on routing tables only. The tile asks for one `IBMCLOUD_API_KEY`, and the cluster keeps it. Create a temporary key for this chapter, as in chapter 85, and mark the workspace variable secure. Delete the key when the pair is gone.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Firewalls | `vpct-hub-fgt-fortigate1-<suffix>`, `vpct-hub-fgt-fortigate2-<suffix>` |
| Ports of node 1 | `10.10.0.10`, `10.10.1.10`, `10.10.2.10`, `10.10.3.10` |
| Ports of node 2 | `10.10.64.10`, `10.10.65.10`, `10.10.66.10`, `10.10.67.10` |
| Public address range | made by the tile, with its own route table |
| Hub ingress table | `vpct-hub-tgw-ingress-rt`, made in step 5 |

The addresses sit in the subnets of chapter 84 and are the static inputs of the tile. The tile adds a random four-letter suffix to every name it makes.

## What IBM says about the pair

From the research note:

- The tile is the only current FortiGate tile with a public address range. The pair uses FGCP with a unicast heartbeat, with session pickup on.
- The connector needs FortiOS 7.6.3 or later for the range.
- The tile creates one route table, for the range, and no hub ingress table or spoke routes.
- The tile creates every interface with IP spoofing off.
- The tile's security groups let in only their own members. IBM's docs and the tile disagree about the heartbeat ports: the docs say TCP and UDP 703 from the heartbeat subnet in one place, and all protocols from the port3 addresses in another.
- A failover took 15 to 70 seconds in the IBM blog of 2 October 2026.

## Other options

How to run two firewalls:

| Option | When to pick it | Notes |
|---|---|---|
| Cross-zone active-passive (this chapter) | A pair, with public and private traffic | Failover by the connector |
| Single-zone active-passive | A pair in one zone | A floating IP moves; no range |
| Active-active with a route-mode load balancer | Throughput, private traffic only | Chapter 83 |

## Step 1: Remove the single firewall

Chapter 86 and 87's undo steps remove their routes. Destroy the single firewall's Schematics workspace, and read its log before you delete the workspace. Chapter 85 shows the run: the destroy ended `FAILED`, the firewall was still there, and everything had to be deleted by ID.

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
<!-- ev: s1 -->

## Step 2: Deploy the pair

The cross-zone tile installs the same way as in chapter 85. Its inputs are different. `values.json` holds:

| Input | Value |
|---|---|
| `CLUSTER_NAME` | `vpct-hub-fgt` |
| `REGION`, `ZONE_1`, `ZONE_2` | `us-east`, `us-east-1`, `us-east-2` |
| `RESOURCE_GRP` | `vpct-lab` |
| `SSH_PUBLIC_KEY_NAME` | `vpct-lab-key` |
| `VPC` | `vpct-hub` |
| `SUBNET_1_Z1`, `SUBNET_1_Z2` | the IDs of the public subnets (port1) |
| `SUBNET_2_Z1`, `SUBNET_2_Z2` | the private subnets (port2) |
| `SUBNET_3_Z1`, `SUBNET_3_Z2` | the heartbeat subnets (port3) |
| `SUBNET_4_Z1`, `SUBNET_4_Z2` | the management subnets (port4) |
| `FGT1_STATIC_IP_PORT1` to `PORT4` | `10.10.0.10`, `10.10.1.10`, `10.10.2.10`, `10.10.3.10` |
| `FGT2_STATIC_IP_PORT1` to `PORT4` | `10.10.64.10`, `10.10.65.10`, `10.10.66.10`, `10.10.67.10` |
| `FGT1_PORT4_MGMT_GATEWAY`, `FGT2_PORT4_MGMT_GATEWAY` | `10.10.3.1`, `10.10.67.1` |
| `NETMASK` | `255.255.255.0` |
| `PAR_ADDRESS_COUNT` | `1` |
| `IBMCLOUD_API_KEY` | the temporary key |

The tile also has a `PROFILE` input, and a plan input like chapter 85's. The lab left both at their defaults. The apply chose the profile `cx3d-8x20` for both nodes: 8 vCPU, not the 2 vCPU of chapter 83. Mark the key secure as soon as the apply has finished: the workspace is locked while it runs, and an update during the apply fails with a `409`. **Send every input in the update file, not the key alone.** The update replaces the whole variable list; the lab sent the key alone, and the later destroy failed (step 7 of this chapter's run).

```text
$ ibmcloud catalog install --version-locator <version-locator> --override-values values.json --workspace-name vpct-hub-fgt-ha-ws --workspace-region us-east --workspace-rg-id <vpct-lab-group-id> --workspace-tags project:vpc-tutorials,owner:<your-user-name>,series:8,chapter:88 --wait false
Attempting install of Fortinet FortiGate VM NGFW - Cross Zone A/P HA (IBM reseller) version 8.0.2...
Schematics workspace:
<link to the workspace jobs page in the Schematics console>
Install request successful
OK
$ ibmcloud schematics logs --id <workspace-id> | grep -E "Apply complete|_Public_IP|Security_Group"
Apply complete! Resources: 34 added, 0 changed, 0 destroyed.
FGT1_Port1_Public_IP = "<fgt1-port1-ip>"
FGT1_Port4_Public_IP = "<fgt1-port4-ip>"
FGT2_Port1_Public_IP = "<fgt2-port1-ip>"
FGT2_Port4_Public_IP = "<fgt2-port4-ip>"
Private_Security_Group_Name = "vpct-hub-fgt-sg-private-jkcw"
Public_Security_Group_Name = "vpct-hub-fgt-sg-public-jkcw"
$ ibmcloud is instances | grep fortigate
vpct-hub-fgt-fortigate1-jkcw   cx3d-8x20   us-east-1   running   vpct-lab
vpct-hub-fgt-fortigate2-jkcw   cx3d-8x20   us-east-2   running   vpct-lab
$ ibmcloud is public-address-ranges
vpct-hub-fgt-par-jkcw   <par-address>/32   vpct-lab
$ ibmcloud is vpc-routing-tables vpct-hub   (the table the tile made, for the range)
vpct-hub-fgt-par-rtb-jkcw   internet ingress true, one route: <par-address>/32 to 10.10.0.10 in us-east-1
```
<!-- ev: s2 -->

The apply took about four minutes and made 34 resources. This tile **honoured the resource group** for the servers, interfaces, security groups, range and route table, which chapter 85's tile did not. The two floating IPs on port1 and the two on port4 and the two log disks were still created in the `Default` group. Tag all of it. Names are `vpct-hub-fgt-...-<suffix>`; none is made up by IBM. The tile's private security group has a rule that lets its own members in, which the single tile lacked.

## Step 3: Check the cluster

On the FortiGate, over SSH on port4's floating IP:

```fortios
get system ha status
```

```text
$ ssh admin@<fgt1-port4-floating-ip> "get system ha status"
HA Health Status: OK
Mode: HA A-P
Group Name: IBM-HA
Primary selected using:
    <2026/10/31 13:32:28> vcluster-1: <serial-1> is selected as the primary because its override priority is larger than peer member <serial-2>.
    <2026/10/31 13:32:18> vcluster-1: <serial-1> is selected as the primary because it's the only member in the cluster.
ses_pickup: enable, ses_pickup_delay=disable
unicast_hb: peerip=10.10.66.10, myip=10.10.2.10, hasync_port='port3'
Configuration Status:
    <serial-1>(updated 5 seconds ago): in-sync
    <serial-2>(updated 0 seconds ago): out-of-sync
number of member: 2
IBM-HA-Active   , <serial-1>, HA cluster index = 1
IBM-HA-Passive  , <serial-2>, HA cluster index = 0
Primary: <serial-1>, HA operating index = 0
Secondary: <serial-2>, HA operating index = 1
```
<!-- ev: s3 -->

Two members, one active and one passive, health OK, unicast heartbeat on port3, session pickup on. The secondary reported `out-of-sync` from the first minutes and kept doing so while a change made on the primary reached it within five seconds. It reported `in-sync` after a configuration change was made on the secondary itself, and after the first failover. Management access: the lab could reach the nodes' port4 floating IPs over SSH once its own address was allowed on the tile's public security group (TCP 22 and 443), a minute or two after the apply. The passive node's port1 address did not answer. SSH to the tile works with the RSA key you gave it, as `admin`, with no password. An ED25519 key given to the same tile was refused with `Permission denied (publickey,password)`.

Do not run the tile's Schematics workspace again after the first apply. A second apply planned to replace both firewall servers, because the plan removed the `version_crn` of the catalogue offering from each, and to set IP spoofing on both port2 interfaces back to `false`. The apply failed with `Field validation for 'CatalogOffering' failed on the 'required' tag` and the two firewall servers were gone afterwards.

## Step 4: Switch on IP spoofing

```sh
ibmcloud is virtual-network-interface-update <node1-port2-vni> --allow-ip-spoofing true
ibmcloud is virtual-network-interface-update <node2-port2-vni> --allow-ip-spoofing true
```

```text
$ ibmcloud is virtual-network-interface-update <node1-port2-vni> --allow-ip-spoofing true
Name                            vpct-hub-fgt-fgt1-interface2-jkcw
Allow source IP spoofing        true
$ ibmcloud is virtual-network-interface-update <node2-port2-vni> --allow-ip-spoofing true
Name                            vpct-hub-fgt-fgt2-interface2-jkcw
Allow source IP spoofing        true
```
<!-- ev: s4 -->

Both interfaces are virtual network interfaces; the updates were accepted for an administrator. A later apply of the workspace can reset them.

## Step 5: Point the hub's routes at the active firewall

Chapter 85's undo deleted the hub ingress table, so make it again. The routes name node 1's port2 address:

```sh
ibmcloud is vpc-routing-table-create vpct-hub --name vpct-hub-tgw-ingress-rt --transit-gateway-ingress true
ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-hub-tgw-prod-to-fgt-rt
ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-hub-tgw-dev-to-fgt-rt
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-prod-to-dev-via-fgt-rt
ibmcloud is vpc-routing-table-route-create vpct-dev vpct-dev-default-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-dev-to-prod-via-fgt-rt
```

```text
$ ibmcloud is vpc-routing-table-create vpct-hub --name vpct-hub-tgw-ingress-rt --transit-gateway-ingress true
Name                                       vpct-hub-tgw-ingress-rt
Route Transit Gateway Ingress              true
$ ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-hub-tgw-prod-to-fgt-rt
Name          vpct-hub-tgw-prod-to-fgt-rt
Status        stable
Destination   10.20.0.0/16
Next hop      10.10.1.10
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-hub-tgw-dev-to-fgt-rt
Name          vpct-hub-tgw-dev-to-fgt-rt
Status        stable
Destination   10.30.0.0/16
Next hop      10.10.1.10
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-prod-to-dev-via-fgt-rt
Name          vpct-prod-to-dev-via-fgt-rt
Status        stable
Destination   10.30.0.0/16
Next hop      10.10.1.10
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-dev vpct-dev-default-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop 10.10.1.10 --name vpct-dev-to-prod-via-fgt-rt
Name          vpct-dev-to-prod-via-fgt-rt
Status        stable
Destination   10.20.0.0/16
Next hop      10.10.1.10
Zone          us-east-1
```
<!-- ev: s5 -->

All four routes were `stable`. The firewall also needs the routes and the policy of chapter 86, and **its routes must work on both nodes**. Chapter 86's static routes name the gateway `10.10.1.1`, which is in node 1's subnet. The configuration is the same on both nodes, so on node 2 those routes are inactive. Add a second pair that names node 2's gateway `10.10.65.1`: on each node, the route whose gateway is in a connected subnet is the one that works (chapter 89 shows what happens without it).

```fortios
config router static
    edit 12
        set dst 10.20.0.0 255.255.0.0
        set gateway 10.10.65.1
        set device port2
    next
    edit 13
        set dst 10.30.0.0 255.255.0.0
        set gateway 10.10.65.1
        set device port2
    next
end
```

The lab added these only after the first failover broke the path (chapter 89). Add them now.

## Step 6: Add the rules and security group rules

Chapter 86's policies live on the primary and replicate to the secondary. Repeat them if the tile's cluster did not sync them, and add the security group rules of chapter 85 to the tile's private group, for both zones:

```sh
ibmcloud is security-group-rule-add <private-sg> inbound tcp --remote 10.20.0.0/16 --name hub-fgt-tcp-from-prod --vpc vpct-hub
ibmcloud is security-group-rule-add <private-sg> inbound tcp --remote 10.30.0.0/16 --name hub-fgt-tcp-from-dev --vpc vpct-hub
ibmcloud is security-group-rule-add <private-sg> inbound icmp --remote 10.0.0.0/8 --name hub-fgt-icmp-from-estate --vpc vpct-hub
ibmcloud is security-group-rule-add <private-sg> outbound all --remote 10.0.0.0/8 --name hub-fgt-out-estate --vpc vpct-hub
```

```text
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-private-jkcw inbound tcp --remote 10.20.0.0/16 --name hub-fgt-tcp-from-prod --vpc vpct-hub
Direction              inbound
Protocol               tcp
Name                   hub-fgt-tcp-from-prod
Remote                 10.20.0.0/16
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-private-jkcw inbound tcp --remote 10.30.0.0/16 --name hub-fgt-tcp-from-dev --vpc vpct-hub
Direction              inbound
Protocol               tcp
Name                   hub-fgt-tcp-from-dev
Remote                 10.30.0.0/16
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-private-jkcw inbound icmp --remote 10.0.0.0/8 --name hub-fgt-icmp-from-estate --vpc vpct-hub
Direction    inbound
Protocol     icmp
Name         hub-fgt-icmp-from-estate
Remote       10.0.0.0/8
$ ibmcloud is security-group-rule-add vpct-hub-fgt-sg-private-jkcw outbound all --remote 10.0.0.0/8 --name hub-fgt-out-estate --vpc vpct-hub
Direction    outbound
Protocol     icmp_tcp_udp
Name         hub-fgt-out-estate
Remote       10.0.0.0/8
```
<!-- ev: s6 -->

The outbound rule is needed as in chapter 86: the tile's private group lets the firewall send only to its own members. The policy of chapter 86 (`prod-to-dev`) was visible on the secondary after it was made on the primary. Test the path from prod to dev as in chapter 86:

```sh
ssh -J ubuntu@<bastion-floating-ip> ubuntu@<app-server> 'nc -zv -w 8 <dev-server> 22'
```

The connection succeeded through the pair.

## What can go wrong

- The cluster shows one member. The heartbeat is blocked: the docs and the tile disagree on the rules. Check port3's group.
- The routes do not move on failover. Chapter 89 tests this.
- Spoofing resets after a workspace apply.
- The connector key is rotated and the FortiGate is not updated. Failover stops.

## Next steps

Chapter 89 tests the failover. To remove the pair, destroy the deployment, then the routes you made:

```sh
ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-prod-to-fgt-rt -f
ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-dev-to-fgt-rt -f
```

The pair costs about $0.68 an hour for the licences on the 2 vCPU plan. Prices are FortiGate list prices at the time of writing; check the current price in the IBM Cloud catalog. The lab ran the 8 vCPU default, which at the same $0.17 per vCPU comes to about $2.72 an hour for the two nodes. The catalogue lists each floating IP and a public address range at $0.006 an hour in us-east, so four floating IPs and a range of one address add $0.03 an hour. The catalogue lists the server profile `cx3d-8x20` at $0.406 an hour in us-east, so two servers come to $0.812 an hour. IBM's plans page does not say whether that is billed on top of the licence. IBM gives no price for a virtual network interface, and none of IBM's pages that were read gives the size of a log disk, so this chapter states no price for either.

```text
$ ibmcloud schematics destroy --id <workspace-id> --force
Initiating destroy... OK
$ ibmcloud schematics logs --id <workspace-id> | grep -E "Destroy complete|Error"
Destroy complete! Resources: 33 destroyed.
$ ibmcloud schematics workspace get --id <workspace-id>   (status after the destroy)
Status: INACTIVE
$ ibmcloud schematics workspace delete --id <workspace-id> --force
Successfully deleted the workspace.
$ ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-prod-to-fgt-rt -f
Route vpct-hub-tgw-prod-to-fgt-rt is deleted.
$ ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-dev-to-fgt-rt -f
Route vpct-hub-tgw-dev-to-fgt-rt is deleted.
$ ibmcloud is vpc-routing-table-delete vpct-hub vpct-hub-tgw-ingress-rt -f
Routing table vpct-hub-tgw-ingress-rt is deleted.
```
<!-- ev: s7 -->

## Where these come from

- [Deploying a cross-zone HA pair](https://cloud.ibm.com/docs/licensed-firewall?topic=licensed-firewall-deploy-ha-cross-zone): the inputs and ports.
- [VPC firewall options](https://cloud.ibm.com/docs/classic-to-vpc?topic=classic-to-vpc-vpc-firewall-options): the cross-zone failover details.
- `research/2026-10-28-fortigate-research.md`, sections 3 and 5.
