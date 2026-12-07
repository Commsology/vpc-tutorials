# Routing traffic that arrives from a Transit Gateway
<!-- evidence: executed -->
<!-- style: v1 -->

Create an ingress route table in vpct-prod for traffic from the Transit Gateway, add a drop route for the dev range, and test which direction it stops.

This is chapter 81 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It starts after chapter 80. Chapter 80 controlled where traffic leaves a subnet. This chapter controls traffic that arrives in the VPC. The hub's ingress table, built in the firewall chapters, works the same way. This chapter uses `vpct-prod` because the hub has no server to test with.

By the end you can do five things:

- Create a route table that takes traffic from the Transit Gateway.
- Add a `drop` route for the dev range.
- Test which direction a drop route stops, and that shared services still reach prod.
- Say what ingress sources a table can take and which can have only one table.
- Say what IBM's out-of-date routing page gets wrong.

![The VPC vpct-prod in region us-east, zone us-east-1. Traffic from the dev and shared VPCs reaches prod through the Transit Gateway. A new ingress route table, vpct-prod-tgw-ingress-rt, routes that traffic before it reaches the app subnet vpct-prod-app-z1.](images/81/ingress-route-table.drawio.svg)

[Download the diagram](images/81/ingress-route-table.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` while the table is in use. Grey labels were built in earlier chapters; bold labels are created here.

1. The route table `vpct-prod-tgw-ingress-rt` is created with Transit Gateway as its ingress source. It handles traffic that arrives in `vpct-prod` from the Transit Gateway.
2. Routes in that table decide what happens to the arriving traffic. They are `vpct-prod-tgw-drop-dev-rt` (10.30.0.0/16, drop), `vpct-prod-tgw-delegate-rt` (10.0.0.0/8, delegate), `vpct-prod-tgw-drop-app-rt` (10.20.1.0/24, drop) and `vpct-prod-tgw-delegate-app-rt` (10.20.1.31/32, delegate). A route matches the destination of a packet, which is why the drop route for the dev range stops nothing until a drop route for the prod range is added.

## Terms used in this tutorial

- **Ingress route table**: a table that routes traffic as it enters the VPC from a source: the internet, a Transit Gateway, Direct Link, or another zone of the VPC.
- **Ingress source**: where the traffic came from. A VPC can have only one table for each source.
- **Hub ingress table**: the table in the hub that sends spoke traffic to the firewall. Chapters 84 to 88 build it.

## Before you begin

- Chapter 73 done: the Transit Gateway with `vpct-prod`, `vpct-dev` and `vpct-shared` connected, `vpct-dev-app-z1-01` and `vpct-shared-svc-z1-01`. Chapter 80 done: the prod app server `vpct-prod-app-z1-01` and the bastion. Chapter 74 undone: no prefix filter is left on the dev connection.
- SSH rules for the tests: the groups of the prod app server, the dev server and the shared server allow SSH from the other two VPCs, and the network ACL `vpct-prod-app-acl` has named rules for SSH in and out, and the replies, to and from `10.30.0.0/16` and `10.40.0.0/16`. Without them nothing in this chapter can be told apart.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Route table | `vpct-prod-tgw-ingress-rt`, ingress source Transit Gateway |
| Route | `vpct-prod-tgw-drop-dev-rt`, to `10.30.0.0/16`, action drop |
| Route | `vpct-prod-tgw-delegate-rt`, to `10.0.0.0/8`, action delegate |

## What IBM says about ingress routing

- A table's ingress flags choose the sources it handles: `--transit-gateway-ingress`, `--direct-link-ingress`, `--internet-ingress` and `--vpc-zone-ingress`. Each is true for at most one table in a VPC. The CLI reference says "For the routing to succeed, the VPC must not already have a routing table with this property set to true."
- IBM's custom routes page says a routing table with a VPN connection as a next hop cannot be an ingress table. Chapter 82 creates an ingress route with a VPN connection as its next hop, and the CLI accepted it.
- For an ingress route, the next hop must be in the same zone as the route. If no route in the ingress table matches, routing continues with the VPC's system routes; a `drop` default route in the ingress table avoids that.
- IBM's custom routes page says "public ingress routing (`public internet` traffic choice) is available in the console only. CLI and API are forthcoming." The CLI has `--internet-ingress` and Terraform has `route_internet_ingress`. Chapter 87 uses the flag.

## Other options

How to control traffic from a Transit Gateway:

| Option | When to pick it | Notes |
|---|---|---|
| Ingress route table (this chapter) | Decide in the receiving VPC | Needs a next hop in the same zone for deliver routes |
| Prefix filter on the gateway | Decide in the gateway | Hides a prefix from every connection (chapter 74) |
| Security groups and ACLs | Allow or deny by port | Chapters 22 and 23 |

## Step 1: Create the ingress table

```sh
ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-tgw-ingress-rt --transit-gateway-ingress true
ibmcloud is vpc-routing-tables vpct-prod
```

```text
$ ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-tgw-ingress-rt --transit-gateway-ingress true
Name                                       vpct-prod-tgw-ingress-rt
Status                                     pending
Accept routes from resource type filters   -
Route Direct Link Ingress                  false
Route Internet Ingress                     false
Route Transit Gateway Ingress              true
Route VPC Zones Ingress                    false
Routes                                     ID                                             Name
$ ibmcloud is vpc-routing-tables vpct-prod
ID                                          Name                       Status   Is default   Created
r014-00000193-0000-4000-8000-000000000193   vpct-prod-tgw-ingress-rt   stable   false        2026-10-31T18:52:28+00:00
r014-00000191-0000-4000-8000-000000000191   vpct-prod-default-rt       stable   true         2026-10-29T17:54:44+00:00
$ a second table with the same flag
FAILED
Error code: bad_field
Error message: Routing table validation failed - routing table with RouteTransitGatewayIngress flag set to true already exists in the VPC
Error target name: route_transit_gateway_ingress, type: field
Error target value: true
Trace ID: 00000194-0000-4000-8000-000000000194
```
<!-- ev: s1 -->

The list does not show the ingress flags. The create output does. A second table with the same flag is refused.

## Step 2: Add the routes

Drop dev traffic, and delegate everything else on the private ranges, so that shared services still reach prod:

```sh
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.30.0.0/16 --action drop --name vpct-prod-tgw-drop-dev-rt
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.0.0.0/8 --action delegate --name vpct-prod-tgw-delegate-rt
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.30.0.0/16 --action drop --name vpct-prod-tgw-drop-dev-rt
Name          vpct-prod-tgw-drop-dev-rt
Action        drop
Destination   10.30.0.0/16
Priority      2
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.0.0.0/8 --action delegate --name vpct-prod-tgw-delegate-rt
Name          vpct-prod-tgw-delegate-rt
Action        delegate
Destination   10.0.0.0/8
Priority      2
Zone          us-east-1
```
<!-- ev: s2 -->

The prod app subnet is in zone 1, so these two routes are enough for the test. The routes of other zones were not made or tested.

The destination of an ingress route is where traffic is going in this VPC, so the match here is on the destination. A `drop` route on `10.30.0.0/16` drops packets whose destination is dev. Traffic whose source is dev needs the source side of the decision, which a route table does not express. The test shows what happens.

## Step 3: Test both directions

Before the table existed, every path worked. Test again with the two routes in place. Reach the dev and shared servers by a public address of their own so that your test does not pass through the prod app server (see "What can go wrong"):

```sh
ssh -J ubuntu@<bastion-floating-ip> ubuntu@<app-server> 'nc -zv -w 4 <dev-server> 22'
ssh ubuntu@<dev-floating-ip> 'nc -zv -w 4 <app-server> 22'
ssh ubuntu@<shared-floating-ip> 'nc -zv -w 4 <app-server> 22'
```

```text
$ nc -zv -w 4 10.30.0.5 22   (from prod)
Connection to 10.30.0.5 22 port [tcp/ssh] succeeded!
$ nc -zv -w 4 10.20.1.31 22   (from dev)
Connection to 10.20.1.31 22 port [tcp/ssh] succeeded!
$ nc -zv -w 4 10.20.1.31 22   (from shared)
Connection to 10.20.1.31 22 port [tcp/ssh] succeeded!
```
<!-- ev: s3 -->

Everything still works. The drop route on `10.30.0.0/16` stops nothing, because the destination of traffic that arrives in prod is a prod address. Packets from dev have the prod server as their destination, and the replies to a prod connection to dev also have a prod address. A route on the dev range matches only traffic going to dev.

## Step 4: Drop by the prod range

To stop traffic from dev, a route has to match the prod address:

```sh
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.20.1.0/24 --action drop --name vpct-prod-tgw-drop-app-rt
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.20.1.0/24 --action drop --name vpct-prod-tgw-drop-app-rt
Name          vpct-prod-tgw-drop-app-rt
Action        drop
Destination   10.20.1.0/24
Priority      2
Zone          us-east-1
$ nc -zv -w 4 10.20.1.31 22   (from dev)
nc: connect to 10.20.1.31 port 22 (tcp) timed out: Operation now in progress
$ nc -zv -w 4 10.20.1.31 22   (from shared)
nc: connect to 10.20.1.31 port 22 (tcp) timed out: Operation now in progress
$ nc -zv -w 4 10.30.0.5 22   (from prod)
nc: connect to 10.30.0.5 port 22 (tcp) timed out: Operation now in progress
```
<!-- ev: s3d -->

This stops dev, and also shared services, and also the replies to connections that prod starts. Prod can no longer reach dev, because the replies are dropped. An ingress route cannot tell one source from another. To stop dev alone, use a network ACL rule on the source range, or a security group rule.

## Step 5: Let a longer prefix win

Add a `delegate` route for the one server that dev and shared must reach. It has the same priority as the drop route, and a longer prefix:

```sh
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.20.1.31/32 --action delegate --name vpct-prod-tgw-delegate-app-rt
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 10.20.1.31/32 --action delegate --name vpct-prod-tgw-delegate-app-rt
Name          vpct-prod-tgw-delegate-app-rt
Action        delegate
Destination   10.20.1.31/32
Priority      2
$ nc -zv -w 4 10.20.1.31 22   (from dev)
Connection to 10.20.1.31 22 port [tcp/ssh] succeeded!
$ nc -zv -w 4 10.30.0.5 22   (from prod)
Connection to 10.30.0.5 22 port [tcp/ssh] succeeded!
```
<!-- ev: s3c -->

Both paths work again for that server. The longer prefix beats the drop route at equal priority.

## What can go wrong

- A second table with the same ingress flag is refused: "routing table with RouteTransitGatewayIngress flag set to true already exists in the VPC".
- A drop route for the range you want to stop does nothing, because the match is on where traffic is going.
- A drop route for your own range also drops the replies to your own connections.
- A test that goes through the server you are filtering fails with it. Test from a path that does not.
- The route is per zone, and the table here holds routes for zone 1 only.
- A `deliver` route needs a next hop in the same zone as the route.

## Next steps

Chapter 82 advertises routes. To remove what this chapter made:

```sh
ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-tgw-ingress-rt -f
```

```text
$ ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-tgw-ingress-rt -f   (the table still holds four routes)
Deleting routing table vpct-prod-tgw-ingress-rt from vpc vpct-prod under account <redacted> as user <redacted>...
OK
Routing table vpct-prod-tgw-ingress-rt is deleted.
```
<!-- ev: s4 -->

The table was deleted with its four routes in it, and prod could reach dev again.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the ingress flags of `vpc-routing-table-create`.
- [About custom routes](https://cloud.ibm.com/docs/vpc?topic=vpc-about-custom-routes): ingress routing, and the out-of-date statements (research note and skill).
