# Controlling traffic with custom VPC route tables
<!-- evidence: executed -->
<!-- style: v1 -->

Create a custom route table in vpct-prod, attach it to one subnet, add a route that drops traffic to the shared VPC, and see how priority and action decide.

This is chapter 80 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the first chapter of series 8, Routing and firewalls. It starts after chapter 79. The default route table of `vpct-prod` serves every subnet. This chapter makes a second table, attaches it to one subnet, and shows what a subnet gives up by leaving the default.

By the end you can do six things:

- Create a custom route table.
- Attach it to the subnet `vpct-prod-app-z1`.
- Add a route with the action `drop` and see traffic to the shared VPC stop.
- Change the action to `delegate` and see traffic return.
- Say how priority, destination and action decide which route a packet takes.
- Say what happens to the routes of the default table when a subnet uses another.
- Say which of two routes to the same destination wins.

![The VPC vpct-prod in region us-east, zone us-east-1. The app subnet vpct-prod-app-z1 now uses the new route table vpct-prod-egress-rt instead of the default table. A drop route in that table stops traffic to the shared VPC, which is reached through the Transit Gateway.](images/80/route-tables.drawio.svg)

[Download the diagram](images/80/route-tables.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` while the drop route is in place. Grey labels were built in earlier chapters; bold labels are created here.

1. The route table `vpct-prod-egress-rt` is created and attached to the subnet `vpct-prod-app-z1`. The subnet uses this table alone, so the routes in the default table `vpct-prod-default-rt` no longer apply to it.
2. The route `vpct-prod-drop-shared-rt` in that table has the destination 10.40.0.0/16 and the action drop. Traffic from the app subnet to the shared VPC, which would go through the Transit Gateway, is discarded.

## Terms used in this tutorial

- **Route table**: a set of routes. Every VPC has a default one. A subnet uses one table.
- **Egress route**: a route that decides where traffic leaving a subnet goes. Egress is the default use of a table.
- **Action**: what a matching route does: `deliver` to a next hop, `delegate` to the system routes, `delegate_vpc` to the VPC's system routes only, or `drop`.
- **Priority**: a value from 0 to 4. A smaller value wins.
- **Next hop**: the address, or VPN connection, a `deliver` route sends packets to.

## Before you begin

- Chapter 73 done: `vpct-prod` and `vpct-shared` are on a Transit Gateway.
- A server `vpct-prod-app-z1-01` in `vpct-prod-app-z1`, with the security groups `vpct-prod-app-sg` and `vpct-prod-maint-sg`; the bastion of chapter 27; and `vpct-shared-svc-z1-01` in `vpct-shared`, which allows SSH from `10.20.0.0/16`.
- Two rules on the network ACL `vpct-prod-app-acl`: SSH out to `10.40.0.0/16` and the replies back in from it. Name them `allow-shared-ssh-out` and `allow-shared-ssh-replies-in`, and place them before the deny rules. Without them the app subnet cannot reach the shared VPC at all.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Route table | `vpct-prod-egress-rt` |
| Route | `vpct-prod-drop-shared-rt`, to `10.40.0.0/16`, action drop |

## What IBM says about routes

- A route has a destination, an action and a priority. A smaller priority value wins.
- At most two routes per zone in a table can share a destination, and only if both are `deliver`. Equal priority gives equal-cost multipath.
- The next hop of a `deliver` route is an IP address, or a VPN connection ID.
- Each subnet uses one routing table. The VPC's system routes apply when no route in that table matches. If the system routes have no match either, the packet is dropped. A `drop` route to `0.0.0.0/0` in the custom table avoids the fall-through to the system routes.
- Among routes with the same destination prefix, priority decides. A longer prefix wins over a shorter one whatever the priority.
- VPC does not check that a next hop exists or is alive. The skill `ibm-cloud-vpc` reports that a route to an address with no server behind it was accepted as `stable` and dropped packets.
- IBM's custom routes page, per the research note, contains out-of-date statements: public ingress as "console only", and the direction of priority.

## Other options

How to stop traffic between two VPCs:

| Option | When to pick it | Notes |
|---|---|---|
| A `drop` route (this chapter) | The whole subnet, one destination | Silent |
| A network ACL rule | A subnet, with logging of rules | Chapter 22 |
| A security group rule | One server | Chapter 23 |
| A firewall in the hub | Decide and log | Chapter 86 |

## Step 1: Block the shared range in the default table

Add a drop route for the shared VPC to the default table, and try the connection from the app server. Reach the app server through the bastion:

```sh
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 10.40.0.0/16 --action drop --name vpct-prod-default-drop-shared-rt
ssh -J ubuntu@<bastion-floating-ip> ubuntu@<app-server> 'nc -zv -w 4 <shared-server> 22'
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 10.40.0.0/16 --action drop --name vpct-prod-default-drop-shared-rt
Name          vpct-prod-default-drop-shared-rt
Action        drop
Destination   10.40.0.0/16
Priority      2
Zone          us-east-1
$ ssh ubuntu@<app-server> 'nc -zv -w 4 <shared-server> 22'
nc: connect to 10.40.0.14 port 22 (tcp) timed out: Operation now in progress
```
<!-- ev: s0 -->

The connection times out. The subnet uses the default table, so the drop applies.

## Step 2: Create the table and attach it

```sh
ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-egress-rt
ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-egress-rt
ibmcloud is vpc-routing-tables vpct-prod
```

```text
$ ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-egress-rt
Creating routing table vpct-prod-egress-rt of vpc vpct-prod under account <redacted> as user <redacted>...
ID                                         r014-00000190-0000-4000-8000-000000000190
Name                                       vpct-prod-egress-rt
CRN                                        crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc-routing-table:r014-0000006d-0000-4000-8000-00000000006d/r014-00000190-0000-4000-8000-000000000190
Status                                     pending
Accept routes from resource type filters   -
Route Direct Link Ingress                  false
Route Internet Ingress                     false
Route Transit Gateway Ingress              false
Route VPC Zones Ingress                    false
Routes                                     ID                                             Name
                                           No routes were created in the routing table.
Advertise routes to                        -
Subnets                                    ID                          Name
                                           No subnets were attached.
Created                                    2026-10-31T18:48:18+00:00
Resource group                             ID                                 Name
                                           0123456789abcdef0123456789abcdef   vpct-lab
$ ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-egress-rt
Name                vpct-prod-app-z1
Routing table       ID                                          Name
$ ibmcloud is vpc-routing-tables vpct-prod
ID                                          Name                   Status   Is default   Created
r014-00000190-0000-4000-8000-000000000190   vpct-prod-egress-rt    stable   false        2026-10-31T18:48:18+00:00
r014-00000191-0000-4000-8000-000000000191   vpct-prod-default-rt   stable   true         2026-10-29T17:54:44+00:00
```
<!-- ev: s1 -->

The new table has no routes. Its ingress flags are all false.

## Step 3: See that the default table no longer applies

Run the same test:

```sh
ssh -J ubuntu@<bastion-floating-ip> ubuntu@<app-server> 'nc -zv -w 4 <shared-server> 22'
```

```text
$ ssh ubuntu@<app-server> 'nc -zv -w 4 <shared-server> 22'   (subnet now on vpct-prod-egress-rt, which has no routes)
Connection to 10.40.0.14 22 port [tcp/ssh] succeeded!
```
<!-- ev: s2 -->

The connection succeeds. A subnet uses the one table you attach, so the drop route in the default table no longer applies to it. The empty custom table leaves the system routes, which carry the traffic to the Transit Gateway. This is why a subnet that moves to a custom table loses the default table's routes, such as a VPN route.

## Step 4: Add a drop route

```sh
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-egress-rt --zone us-east-1 --destination 10.40.0.0/16 --action drop --name vpct-prod-drop-shared-rt
ssh -J ubuntu@<bastion-floating-ip> ubuntu@<app-server> 'nc -zv -w 4 <shared-server> 22'
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-egress-rt --zone us-east-1 --destination 10.40.0.0/16 --action drop --name vpct-prod-drop-shared-rt
Name          vpct-prod-drop-shared-rt
Action        drop
Destination   10.40.0.0/16
Priority      2
Zone          us-east-1
$ nc -zv -w 4 <shared-server> 22
nc: connect to 10.40.0.14 port 22 (tcp) timed out: Operation now in progress
```
<!-- ev: s3 -->

The connection fails and no message says why. The packets are dropped. The route gets priority 2 unless you set one.

## Step 5: Let priority decide

Move the drop route to priority 1, add a `delegate` route to the same destination at priority 0, then swap their order:

```sh
ibmcloud is vpc-routing-table-route-update vpct-prod vpct-prod-egress-rt vpct-prod-drop-shared-rt --priority 1
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-egress-rt --zone us-east-1 --destination 10.40.0.0/16 --action delegate --priority 0 --name vpct-prod-delegate-shared-rt
ibmcloud is vpc-routing-table-route-update vpct-prod vpct-prod-egress-rt vpct-prod-delegate-shared-rt --priority 3
```

```text
$ ibmcloud is vpc-routing-table-route-update vpct-prod vpct-prod-egress-rt vpct-prod-drop-shared-rt --priority 1
Name          vpct-prod-drop-shared-rt
Action        drop
Priority      1
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-egress-rt --zone us-east-1 --destination 10.40.0.0/16 --action delegate --priority 0 --name vpct-prod-delegate-shared-rt
ID            r014-00000192-0000-4000-8000-000000000192
Name          vpct-prod-delegate-shared-rt
Action        delegate
Status        stable
Destination   10.40.0.0/16
Priority      0
Origin        user
Next hop      0.0.0.0
Advertise     false
Zone          us-east-1
Created       2026-10-31T18:49:03+00:00
$ nc -zv -w 4 <shared-server> 22   (delegate priority 0, drop priority 1)
Connection to 10.40.0.14 22 port [tcp/ssh] succeeded!
$ ibmcloud is vpc-routing-table-route-update vpct-prod vpct-prod-egress-rt vpct-prod-delegate-shared-rt --priority 3
Name          vpct-prod-delegate-shared-rt
Action        delegate
Priority      3
$ nc -zv -w 4 <shared-server> 22   (drop priority 1, delegate priority 3)
nc: connect to 10.40.0.14 port 22 (tcp) timed out: Operation now in progress
$ ibmcloud is vpc-routing-table-route-create ... --destination 10.40.0.0/16 --action drop --priority 4 --name vpct-prod-third-rt   (a third route to the same destination)
Name          vpct-prod-third-rt
Priority      4
```
<!-- ev: s4 -->

With the delegate route at priority 0 the connection succeeds, and with it at priority 3 the drop route wins and the connection fails. The lower number wins. The CLI accepted a drop route and a delegate route to one destination, and a third route to the same destination. IBM's rule that only two `deliver` routes may share a destination did not stop them.

## What can go wrong

- A route to an address that is nobody's. The API accepts it, and packets vanish.
- The default table's routes stop applying to a subnet that uses another table. A VPN route there no longer serves the subnet.
- Routes are per zone. A route in us-east-1 does not apply to subnets in other zones.

## Next steps

Chapter 81 takes traffic that arrives from the Transit Gateway. To remove what this chapter made:

```sh
ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-default-rt
ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-egress-rt -f
ibmcloud is vpc-routing-table-route-delete vpct-prod vpct-prod-default-rt vpct-prod-default-drop-shared-rt -f
```

```text
$ ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-default-rt
Name                vpct-prod-app-z1
$ ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-egress-rt -f   (the table still holds three routes)
Deleting routing table vpct-prod-egress-rt from vpc vpct-prod under account <redacted> as user <redacted>...
OK
Routing table vpct-prod-egress-rt is deleted.
$ ibmcloud is vpc-routing-tables vpct-prod
ID                                          Name                   Status   Is default   Created
r014-00000191-0000-4000-8000-000000000191   vpct-prod-default-rt   stable   true         2026-10-29T17:54:44+00:00
$ ibmcloud is vpc-routing-table-route-delete vpct-prod vpct-prod-default-rt vpct-prod-default-drop-shared-rt -f
Deleting route vpct-prod-default-drop-shared-rt for routing table vpct-prod-default-rt from vpc vpct-prod under account <redacted> as user <redacted>...
OK
Route vpct-prod-default-drop-shared-rt is deleted.
```
<!-- ev: s5 -->

The table was deleted with its three routes still in it. Delete the drop route you added to the default table too.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `vpc-routing-table-create`, `vpc-routing-table-route-create` and its options, `subnet-update --rt`.
- [About custom routes](https://cloud.ibm.com/docs/vpc?topic=vpc-about-custom-routes): the concepts. The page has statements the CLI contradicts (research note, section on routing tables).
