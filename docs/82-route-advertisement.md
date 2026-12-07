# Advertising VPC routes to an IBM Cloud Transit Gateway
<!-- evidence: executed -->
<!-- style: v1 -->

Advertise the VPN route of vpct-prod to the Transit Gateway so vpct-shared can reach the on-premises DNS server, and read the route report that shows it.

This is chapter 82 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It starts after chapter 81. Chapter 78 left one lookup unproven: the hub's resolver forwards `onprem.vpct.internal` to `192.168.0.10`, and `vpct-shared` has no route there. The route that reaches the site is in the default route table of `vpct-prod`. This chapter advertises it, and finds that the default table is the wrong place to do that.

By the end you can do six things:

- Read the `advertise_routes_to` property of a route table.
- Turn on advertisement with a table and a route of the right kind.
- Read the route report for the on-premises prefix.
- Add the return route in the on-premises VPC.
- Resolve an on-premises name through the hub resolver.
- Say why a route can show `advertise: true` and go nowhere.

![Three VPCs and a Transit Gateway in us-east. A new ingress route table in vpct-prod advertises the route to the on-premises range over the VPN, and a new return route sits in the on-premises VPC.](images/82/route-advertisement.drawio.svg)

[Download the diagram](images/82/route-advertisement.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate at the end of this chapter. The VPCs, the VPN and the Transit Gateway were built in earlier chapters; bold labels are created here.

1. The ingress route table `vpct-prod-tgw-ingress-rt` is the Transit Gateway ingress table and advertises to `transit_gateway`.
2. The route `vpct-prod-to-onprem-ingress-rt` sends `192.168.0.0/24` to the VPN connection and has advertise set to true.
3. The return route `vpct-onprem-to-shared-rt` in `vpct-onprem-default-rt` sends `10.40.0.0/16` into the VPN tunnel.

## Terms used in this tutorial

- **Route advertisement**: a VPC sends a route to a Transit Gateway or a Direct Link, which passes it to the other connections.
- **`advertise_routes_to`**: a table property. It lists where the table's advertised routes go: `transit_gateway`, `direct_link` or both. It is empty by default.
- **Advertise flag**: a per-route setting. A route goes out only if its flag is true and its table advertises to somewhere.

## Before you begin

- Chapters 70, 71, 73 and 78 done and still up: the site `vpct-onprem` with its DNS server at `192.168.0.10`, the VPN between it and `vpct-prod` with the route `vpct-prod-to-onprem-rt`, the Transit Gateway `vpct-tgw-local` with prod, dev and shared attached, and the hub resolver with `vpct-prod` delegated to it. Chapter 81's table is removed.
- A prod server `vpct-prod-app-z1-01` in `vpct-prod-app-z1` and a shared server, with the SSH and DNS rules the earlier chapters added. The network ACL `vpct-prod-app-acl` also needs UDP 53 to and from `10.40.0.0/16` and to and from `192.168.0.0/24`, so the prod server can ask the hub resolver and the site.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Setting |
|---|---|
| `vpct-prod-tgw-ingress-rt` | a new table, ingress source Transit Gateway, advertise to `transit_gateway` |
| Route `vpct-prod-to-onprem-ingress-rt` | to `192.168.0.0/24`, next hop the VPN connection, advertise true |
| Route `vpct-onprem-to-shared-rt` | in `vpct-onprem-default-rt`, to `10.40.0.0/16`, next hop the VPN connection |

## What IBM says, and what the lab found

- A table's `--advertise-routes-to` option takes `direct_link`, `transit_gateway` or both. IBM's CLI reference says "Routes in the table with advertise enabled are advertised to these sources."
- A route's `--advertise` option: "Indicates whether this route advertises to the ingress sources that are specified by the advertise_routes_to routing table property."
- A route with `advertise: true` in a table whose `advertise_routes_to` is empty goes nowhere and gives no error. The lab saw this (step 2).
- The CLI refuses `transit_gateway` as an advertise target unless the table is itself the Transit Gateway ingress table. The default table cannot be one while any subnet uses it. So the route to advertise goes in a separate ingress table (steps 2 and 3).

## Other options

How the Transit Gateway learns the on-premises range:

| Option | When to pick it | Notes |
|---|---|---|
| Advertise a VPC route (this chapter) | A static route in a VPC | A separate ingress table, with advertisement on |
| Dynamic VPN with BGP | Many prefixes | Needs a dynamic VPN gateway joined to the Transit Gateway |
| A prefix filter permitting it | A route the gateway already learned | Chapter 74 |

## Step 1: Read the table

```sh
ibmcloud is vpc-routing-tables vpct-prod --output json | jq '.[] | {name, advertise_routes_to, route_transit_gateway_ingress}'
```

```text
$ ibmcloud is vpc-routing-tables vpct-prod --output json | jq '.[] | {name, advertise_routes_to, route_transit_gateway_ingress}'
{"name":"vpct-prod-default-rt","advertise_routes_to":[],"route_transit_gateway_ingress":false}
```
<!-- ev: s1 -->

`advertise_routes_to` is empty and the table is not a Transit Gateway ingress table.

## Step 2: Try the default table

Turn the route's flag on and read the route report:

```sh
ibmcloud is vpc-routing-table-route-update vpct-prod vpct-prod-default-rt vpct-prod-to-onprem-rt --advertise true
ibmcloud tg route-report-create <gateway-id>
ibmcloud tg route-reports <gateway-id>
```

```text
$ ibmcloud is vpc-routing-table-route-update vpct-prod vpct-prod-default-rt vpct-prod-to-onprem-rt --advertise true   (the table still has no advertise_routes_to)
Name          vpct-prod-to-onprem-rt
Action        deliver
Destination   192.168.0.0/24
Advertise     true
$ route report
 Name vpct-tgw-prod; Route 10.20.0.0/18; Route 10.20.64.0/18; Route 10.20.128.0/18; Route 10.20.0.0/18; Route 10.20.64.0/18; Route 10.20.128.0/18; Name vpct-tgw-shared; Route 10.40.0.0/18; Route 10.40.64.0/18; Route 10.40.0.0/18; Route 10.40.64.0/18; Name vpct-tgw-dev; Route 10.30.0.0/18; Route 10.30.0.0/18;
```
<!-- ev: s2a -->

The route says `Advertise true` and `192.168.0.0/24` is not in the report. Now set the table's target, and try to make the default table an ingress table:

```sh
ibmcloud is vpc-routing-table-update vpct-prod vpct-prod-default-rt --advertise-routes-to transit_gateway
ibmcloud is vpc-routing-table-update vpct-prod vpct-prod-default-rt --transit-gateway-ingress true
```

```text
$ ibmcloud is vpc-routing-table-update vpct-prod vpct-prod-default-rt --advertise-routes-to transit_gateway
FAILED
Error code: bad_field
Error message: The route_transit_gateway_ingress property must be set to true when transit_gateway is specified as an advertisement target
Error target name: advertise_routes_to, type: field
Error target value: transit_gateway
$ ibmcloud is vpc-routing-table-update vpct-prod vpct-prod-default-rt --transit-gateway-ingress true
FAILED
Error message: Routing table validation failed - ingress flags can not be enabled on routing table attached to a subnet
```
<!-- ev: e1 -->

Neither works. Turn the route's flag off again (`--advertise false`) and use a separate table.

## Step 3: Advertise from an ingress table

Create a table that is the Transit Gateway ingress table and advertises to it. Put the route in it, with the VPN connection as the next hop:

```sh
ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-tgw-ingress-rt --transit-gateway-ingress true --advertise-routes-to transit_gateway
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 192.168.0.0/24 --action deliver --next-hop vpct-prod-to-onprem --vpngw vpct-prod-vpngw-z1 --advertise true --name vpct-prod-to-onprem-ingress-rt
```

```text
$ ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-tgw-ingress-rt --transit-gateway-ingress true --advertise-routes-to transit_gateway
Name                                       vpct-prod-tgw-ingress-rt
Route Transit Gateway Ingress              true
Advertise routes to                        transit_gateway
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-tgw-ingress-rt --zone us-east-1 --destination 192.168.0.0/24 --action deliver --next-hop vpct-prod-to-onprem --vpngw vpct-prod-vpngw-z1 --advertise true --name vpct-prod-to-onprem-ingress-rt
Name          vpct-prod-to-onprem-ingress-rt
Action        deliver
Destination   192.168.0.0/24
Next hop      0757-00000195-0000-4000-8000-000000000195
Advertise     true
```
<!-- ev: s2 -->

This one route tells the Transit Gateway that prod can reach `192.168.0.0/24`. It is also an ingress route with the VPN connection as its next hop, which covers the traffic that arrives from the gateway. IBM's custom routes page says a routing table with a VPN next hop cannot be an ingress table. The CLI accepted the route, and the lookup in step 5 passed with it in place. The route sits in zone 1, where the VPN gateway is.

## Step 4: Read the route report

```sh
ibmcloud tg route-report-create <gateway-id>
ibmcloud tg route-reports <gateway-id>
```

```text
$ ibmcloud tg route-report-create <gateway-id>; ibmcloud tg route-reports <gateway-id>
     Name            vpct-tgw-prod
     Type            vpc
     Bgps
          Route              10.20.0.0/18
          Local Preference   195
          ASPath             4203065535
          Used               yes
          Route              10.20.64.0/18
          Local Preference   195
          ASPath             (65201 4201065546) 4203065546
          Used               yes
          Route              10.20.128.0/18
          Local Preference   195
          ASPath             (65201 4201065547) 4203065547
          Used               yes
          Route              192.168.0.0/24
          Local Preference   195
          ASPath             4203065535 4203065535 4203065535 4203065535 4203065535 4203065535 4203065535
          Used               yes
     Routes
          Route   10.20.0.0/18
          Route   10.20.64.0/18
          Route   10.20.128.0/18
          Route   192.168.0.0/24
     Connection ID   00000196-0000-4000-8000-000000000196
```
<!-- ev: s3 -->

The report lists `192.168.0.0/24` under the prod connection, with a long AS path (the same number repeated). The prefix reached the report about 40 seconds after the route was created.

## Step 5: Add the return route and resolve a name

Before the return route, ask for the on-premises name from the shared server and from the prod server. The queries reach the site, and the answers have no way back:

```sh
ssh -J ubuntu@<bastion-floating-ip>,ubuntu@<app-server> ubuntu@<shared-server> 'dig +time=5 +tries=1 files.onprem.vpct.internal'
ssh -J ubuntu@<bastion-floating-ip> ubuntu@<app-server> 'dig +time=5 +tries=1 files.onprem.vpct.internal'
```

```text
$ dig +short +time=5 +tries=1 files.onprem.vpct.internal   (from the shared server)
;; communications error to 127.0.0.53#53: timed out
;; no servers could be reached
$ dig +short +time=5 +tries=1 files.onprem.vpct.internal   (from the prod app server)
;; communications error to 127.0.0.53#53: timed out
;; no servers could be reached
```
<!-- ev: s4pre -->

The on-premises VPC must send the estate's addresses into the tunnel. Chapter 71 added a route for `10.20.0.0/16` only:

```sh
ibmcloud is vpc-routing-table-route-create vpct-onprem vpct-onprem-default-rt --zone us-east-1 --destination 10.40.0.0/16 --action deliver --next-hop vpct-onprem-to-prod --vpngw vpct-onprem-vpngw-z1 --name vpct-onprem-to-shared-rt
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-onprem vpct-onprem-default-rt --zone us-east-1 --destination 10.40.0.0/16 --action deliver --next-hop vpct-onprem-to-prod --vpngw vpct-onprem-vpngw-z1 --name vpct-onprem-to-shared-rt
Name          vpct-onprem-to-shared-rt
Action        deliver
Destination   10.40.0.0/16
```
<!-- ev: s4 -->

Ask again:

```text
$ dig +short files.onprem.vpct.internal   (from the shared server)
192.168.0.10
$ dig +short files.onprem.vpct.internal   (from the prod app server)
192.168.0.10
```
<!-- ev: s5 -->

Both servers get `192.168.0.10`. The hub resolver forwarded the query to the site, over the Transit Gateway and the VPN, and the answer came back over the return route. This closes the lookup that chapter 78 left unproven. The prod server uses the hub resolver by delegation.

## What can go wrong

- `advertise: true` and nothing in the report. The table's `advertise_routes_to` is empty, or the table is not the Transit Gateway ingress table. The CLI refuses the second case when you set the target.
- The route is advertised and the lookup still times out. The on-premises VPC has no route back to the source of the query (step 5).
- The prod server cannot ask the hub resolver or the site. The network ACL of its subnet allows DNS only to the platform resolvers until you add the rules.

## Next steps

Chapter 83 compares firewalls. To undo this chapter, delete the ingress table and the return route. Delete the table, and the routes in it go too:

```sh
ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-tgw-ingress-rt -f
ibmcloud is vpc-routing-table-route-delete vpct-onprem vpct-onprem-default-rt vpct-onprem-to-shared-rt -f
```

```text
$ ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-tgw-ingress-rt -f
Deleting routing table vpct-prod-tgw-ingress-rt from vpc vpct-prod under account <redacted> as user <redacted>...
OK
Routing table vpct-prod-tgw-ingress-rt is deleted.
$ ibmcloud is vpc-routing-table-route-delete vpct-onprem vpct-onprem-default-rt vpct-onprem-to-shared-rt -f
Deleting route vpct-onprem-to-shared-rt for routing table vpct-onprem-default-rt from vpc vpct-onprem under account <redacted> as user <redacted>...
OK
Route vpct-onprem-to-shared-rt is deleted.
$ ibmcloud tg route-reports <gateway-id> | grep 192.168.0.0/24
matches: 0
```
<!-- ev: s6 -->

The report no longer lists the prefix about 40 seconds after the table is deleted.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `--advertise-routes-to` and `--advertise`.
- Skill `ibm-cloud-vpc`, networking reference, N2: a route can advertise to nothing.
- [About custom routes](https://cloud.ibm.com/docs/vpc?topic=vpc-about-custom-routes): ingress tables.
