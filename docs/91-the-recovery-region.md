# Building the recovery hub and spoke in us-south
<!-- evidence: executed -->
<!-- style: v1 -->

Create the recovery spoke vpct-dr-prod in us-south, check the recovery hub subnets and firewall pair, and join both VPCs to a local Transit Gateway.

This is chapter 91 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 9, End to end. It starts after chapter 90. Chapter 77 created `vpct-dr-hub` and joined it to the us-east hub through a global Transit Gateway. This chapter completes the recovery region as a copy of the primary: it adds the spoke and the local gateway to the hub, which chapters 84 and 88 built with its subnets and firewall pair.

By the end you can do six things:

- Create the VPC `vpct-dr-prod` with the address plan's range.
- Check the recovery hub's subnets and firewall pair, and switch on IP spoofing on the pair.
- Create a local Transit Gateway in us-south and join the recovery hub and the recovery spoke.
- Read the route reports of both gateways.
- Reach a recovery spoke server from a primary spoke server.
- Say what the recovery region needs that a copy does not give.

![Two regions, us-east above and us-south below. In us-south, a new recovery spoke and a local Transit Gateway join the recovery hub. A request from the us-east prod app server goes through the primary firewall, the global gateway and the recovery firewall to the test server.](images/91/recovery-hub-and-spoke.drawio.svg)

[Download the diagram](images/91/recovery-hub-and-spoke.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate at the end of this chapter. The us-east hub and spoke, the global gateway and the recovery hub were built in earlier chapters; bold labels are created here.

1. The VPC `vpct-dr-prod`, range `10.120.0.0/16`, with the subnets `vpct-dr-prod-app-z1` and `vpct-dr-prod-web-z1`.
2. The recovery firewall pair in `vpct-dr-hub`, with IP spoofing switched on for port 2 of both nodes.
3. The local gateway `vpct-dr-tgw-local` joins `vpct-dr-hub` and `vpct-dr-prod`.
4. The hub ingress table `vpct-dr-hub-tgw-ingress-rt` advertises the spoke range to the global gateway `vpct-tgw-global`.

## Terms used in this tutorial

- **Recovery region**: us-south, where the estate is rebuilt after a loss of us-east.
- **Recovery hub and spoke**: `vpct-dr-hub` and `vpct-dr-prod`.
- **Local gateway in us-south**: `vpct-dr-tgw-local`, joining the two VPCs of that region.
- **Global gateway**: `vpct-tgw-global` (chapter 77), joining the two hubs.

## Before you begin

- Chapters 77 and 88 done: the global gateway with both hubs, and the pair in us-east.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-south -g vpct-lab
```

## What this chapter builds

| What | Name | Range |
|---|---|---|
| VPC | `vpct-dr-prod` | `10.120.0.0/16` |
| Hub subnets, checked here | `vpct-dr-hub-public-z1`, `-private-z1`, `-hb-z1`, `-mgmt-z1` and the `-z2` set, built in chapter 84 | as chapter 84 with `10.110` |
| Firewall pair, checked here | the cross-zone tile in `vpct-dr-hub`, installed in chapter 88 | |
| Local gateway | `vpct-dr-tgw-local`, us-south | |

## What IBM says, and what carries over

- A VPC joins one global gateway and many local ones. `vpct-dr-hub` is on the global one (chapter 77). The recovery spoke joins a local gateway.
- A gateway is a regional resource and its configuration is not copied to other regions (the skill's note).
- The firewall tile creates the pair, one route table for the range, and no hub ingress table or spoke routes. The chapters of series 8 add those.
- The us-south hub follows the same address pattern as the primary, in the `10.110.0.0/16` range.

## Other options

How to build the recovery region:

| Option | When to pick it | Notes |
|---|---|---|
| A copy of the primary, built from code | Recovery that matches production | This chapter; costs the firewalls |
| A reduced copy, no firewall pair | Cheaper recovery | Recovery traffic is not inspected |
| Nothing until a disaster | Lowest cost | Slowest recovery |

## Step 1: Create the recovery spoke

```sh
ibmcloud is vpc-create vpct-dr-prod --address-prefix-management manual --resource-group-name vpct-lab
for Z in 1 2 3; do
  ibmcloud is vpc-address-prefix-create vpct-dr-prod-z$Z vpct-dr-prod us-south-$Z 10.120.$(( (Z-1)*64 )).0/18
done
ibmcloud is subnet-create vpct-dr-prod-app-z1 vpct-dr-prod --ipv4-cidr-block 10.120.1.0/24 --resource-group-name vpct-lab
ibmcloud is subnet-create vpct-dr-prod-web-z1 vpct-dr-prod --ipv4-cidr-block 10.120.0.0/24 --resource-group-name vpct-lab
```

```text
$ ibmcloud is vpc-address-prefixes vpct-dr-prod
vpct-dr-prod-prefix-z1  10.120.0.0/18    us-south-1
vpct-dr-prod-prefix-z2  10.120.64.0/18   us-south-2
vpct-dr-prod-prefix-z3  10.120.128.0/18  us-south-3
$ ibmcloud is subnets   (the vpct-dr-prod subnets)
vpct-dr-prod-app-z1  10.120.1.0/24  vpct-dr-prod-default-acl  -
vpct-dr-prod-web-z1  10.120.0.0/24  vpct-dr-prod-default-acl  -
```
<!-- ev: s1 -->

## Step 2: Check the recovery hub's subnets and firewall pair

Chapter 84 built the ten subnets of the recovery hub (`10.110.0.0/24` to `10.110.4.0/24` and `10.110.64.0/24` to `10.110.68.0/24`) and chapter 88 installed the pair, with static addresses ending in `.10`. Check that they are there. Then switch on IP spoofing on port 2 of both nodes. The tile builds every interface with it off, and a firewall cannot forward traffic for other addresses without it:

```sh
ibmcloud is virtual-network-interface-update <node-1-port2-interface> --allow-ip-spoofing true
ibmcloud is virtual-network-interface-update <node-2-port2-interface> --allow-ip-spoofing true
```

```text
$ ibmcloud is subnets   (the vpct-dr-hub subnets)
vpct-dr-hub-hb-z1       10.110.2.0/24
vpct-dr-hub-hb-z2       10.110.66.0/24
vpct-dr-hub-mgmt-z1     10.110.3.0/24
vpct-dr-hub-mgmt-z2     10.110.67.0/24
vpct-dr-hub-private-z1  10.110.1.0/24
vpct-dr-hub-private-z2  10.110.65.0/24
vpct-dr-hub-public-z1   10.110.0.0/24
vpct-dr-hub-public-z2   10.110.64.0/24
vpct-dr-hub-vpn-z1      10.110.4.0/24
vpct-dr-hub-vpn-z2      10.110.68.0/24
$ ibmcloud is instances   (the firewall nodes; floating IPs left out)
vpct-dr-hub-fgt-fortigate1-eppk  running  10.110.0.10  cx3d-8x20  us-south-1
vpct-dr-hub-fgt-fortigate2-eppk  running  10.110.64.10 cx3d-8x20  us-south-2
$ ibmcloud is virtual-network-interface-update <port2-interface> --allow-ip-spoofing true   (both nodes)
Name                            vpct-dr-hub-fgt-fgt1-interface2-eppk
Allow source IP spoofing        true
Reserved IP                     ID                                          Name                                Address
Security Groups                 ID                                          Name
```
<!-- ev: s2 -->

## Step 3: Create the local gateway in us-south

```sh
ibmcloud tg gateway-create --name vpct-dr-tgw-local --location us-south --routing local --resource-group-id <vpct-lab-group-id>
for V in dr-hub dr-prod; do
  CRN=$(ibmcloud is vpc vpct-$V --output json | jq -r '.crn')
  ibmcloud tg connection-create <gateway-id> --name vpct-dr-tgw-$V --network-type vpc --network-id "$CRN"
done
```

```text
$ ibmcloud tg gateways   (the two gateways of this chapter)
vpct-tgw-global      us-east   global
vpct-dr-tgw-local    us-south  local
$ ibmcloud tg connections vpct-dr-tgw-local
vpct-dr-tgw-dr-hub
vpct-dr-tgw-dr-prod
```
<!-- ev: s3 -->

## Step 4: Read the route reports

```sh
ibmcloud tg route-report-create <global-gateway-id>
ibmcloud tg route-reports <global-gateway-id>
ibmcloud tg route-report-create <dr-local-gateway-id>
ibmcloud tg route-reports <dr-local-gateway-id>
```

The global gateway carries only the two hubs' own ranges, `10.10.0.0/16` and `10.110.0.0/16`, as `/18` prefixes. The spokes are not on it, so neither hub can send traffic to the other hub's spoke. Each hub has to advertise its spoke's range. The advertisement comes from the hub's Transit Gateway ingress table, not from the default table:

```sh
ibmcloud is vpc-routing-table-update vpct-dr-hub vpct-dr-hub-tgw-ingress-rt --advertise-routes-to transit_gateway
ibmcloud is vpc-routing-table-route-update vpct-dr-hub vpct-dr-hub-tgw-ingress-rt vpct-dr-hub-tgw-prod-to-fgt-rt --advertise true
```

Do the same in us-east for `vpct-hub-tgw-ingress-rt` and its route to `10.20.0.0/16`. A route in the default table with `--advertise true` is accepted and advertised to nothing. Setting `--advertise-routes-to transit_gateway` on the default table is refused.

```text
$ ibmcloud tg route-reports <global-gateway-id>   (before the hubs advertise the spoke ranges)
vpct-tgw-global-hub (403c)
   10.10.0.0/18 
   10.10.64.0/18 
vpct-tgw-global-dr-hub (8df9)
   10.110.0.0/18 
   10.110.64.0/18 
$ ibmcloud tg route-reports <dr-local-gateway-id>
vpct-dr-tgw-dr-prod (74e1)
   10.120.0.0/18 
   10.120.64.0/18 
   10.120.128.0/18 
vpct-dr-tgw-dr-hub (702b)
   10.110.0.0/18 
   10.110.64.0/18 
$ ibmcloud tg route-reports <global-gateway-id>   (after: each hub advertises its spoke range)
vpct-tgw-global-hub
   10.10.0.0/18
   10.10.64.0/18
   10.20.0.0/16
vpct-tgw-global-dr-hub
   10.110.0.0/18
   10.110.64.0/18
   10.120.0.0/16
```
<!-- ev: s4 -->

## Step 5: Reach the recovery spoke

The recovery spoke has a test server, `vpct-dr-prod-test-z1-01`, in `vpct-dr-prod-app-z1`. Its security group lets in ping and SSH from `10.20.0.0/16`. Four things send the traffic through the two firewalls:

1. A route in the hub's ingress table of each region sends the spoke's range to node 1's port 2: `10.120.0.0/16` in us-south.
2. A route in each spoke's default table sends the other region's spoke range to the local hub's node 1 port 2: `10.20.0.0/16` in `vpct-dr-prod` and `10.120.0.0/16` in `vpct-prod`.
3. Each firewall has static routes for the spoke ranges out of port 2 and one policy that accepts traffic from port 2 to port 2 and logs it.
4. The firewall's private security group lets in the spoke ranges, and the prod app ACL lets in and out the estate's `10.0.0.0/8`. Without the ACL rule the traffic never reaches the firewall.

Then connect from the prod app server:

```text
$ ibmcloud is vpc-routing-table-route-create vpct-dr-hub vpct-dr-hub-tgw-ingress-rt ... --destination 10.120.0.0/16 --next-hop 10.110.1.10 --advertise true
vpct-dr-hub-tgw-prod-to-fgt-rt  stable  10.120.0.0/16 -> 10.110.1.10  advertise true
$ ibmcloud is vpc-routing-table-route-create vpct-dr-prod vpct-dr-prod-default-rt ... --destination 10.20.0.0/16 --next-hop 10.110.1.10
vpct-dr-prod-to-primary-via-fgt-rt  stable  10.20.0.0/16 -> 10.110.1.10
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt ... --destination 10.120.0.0/16 --next-hop 10.10.1.10
vpct-prod-to-dr-prod-via-fgt-rt  stable  10.120.0.0/16 -> 10.10.1.10
$ ssh -J <bastion> ubuntu@vpct-prod-app-z1-01 "ping -c4 10.120.1.4; nc -vz -w3 10.120.1.4 22"
4 packets transmitted, 4 received, 0% packet loss, time 3005ms
rtt min/avg/max/mdev = 30.294/30.630/31.393/0.442 ms
Connection to 10.120.1.4 22 port [tcp/ssh] succeeded!
$ execute log display   (primary firewall, then recovery firewall)
-- primary firewall (us-east)
1: date=2026-11-01 time=23:30:58 type="traffic" subtype="forward" level="notice" srcip=10.20.1.5 srcport=34924 srcintf="port2" srcintfrole="undefined" dstip=10.120.1.4 ds
-- recovery firewall (us-south)
1: date=2026-11-01 time=23:31:01 type="traffic" subtype="forward" level="notice" srcip=10.20.1.5 srcport=34924 srcintf="port2" srcintfrole="undefined" dstip=10.120.1.4 ds
```
<!-- ev: s5 -->

The log of each firewall shows the connection, once in us-east and once in us-south. The path is the primary firewall, the global gateway and the recovery firewall.

## What can go wrong

- The recovery spoke is not reachable from the primary and the firewall sees no packets. Check, in order: the route in the prod default table, the app ACL, the global gateway's route report (it must list `10.120.0.0/16`), the firewall's private security group, the static routes and the policy.
- Quota: the account's VPC limit.
- Two firewall pairs cost about $1.36 an hour for the licences. Prices are FortiGate list prices at the time of writing; check the current price in the IBM Cloud catalog. Delete the recovery pair when you pause.

## Next steps

Chapter 92 recovers prod in this region. To stop the cost, delete the recovery pair by the destroy path in chapter 96.

## Where these come from

- [Creating a transit gateway](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-ordering-transit-gateway): local and global routing.
- `research/2026-10-28-lab-and-address-plan.md`: the recovery region's ranges and names.
- Chapters 77, 84, 86 and 88 of this series.
