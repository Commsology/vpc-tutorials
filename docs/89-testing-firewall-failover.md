# Measuring a FortiGate failover and what moves
<!-- evidence: executed -->
<!-- style: v1 -->

Stop the active FortiGate, measure how long traffic stops, and read the hub routes and the public address range before and after to see what moved.

This is chapter 89 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter of series 8, Routing and firewalls. It starts after chapter 88. IBM's pages say the SDN connector moves the hub's ingress routes when the active firewall changes. Fortinet's guide for the bring-your-own-licence tiles says only the default table works. No source shows it for this tile with a custom table. This chapter finds out.

By the end you can do six things:

- Record the hub's route tables and the range's zone before a failover.
- Run a steady stream of requests through the firewall.
- Stop the active firewall.
- Measure the gap in the traffic.
- Read what changed in the route tables and the range.
- Say whether the connector updates a custom ingress table, from what you saw.

![The hub VPC vpct-hub with a firewall in each of two zones. Before the failover the hub ingress routes name node 1 port2; after it the connector moves them to node 2 port2, shown as a dashed arrow.](images/89/failover-test.drawio.svg)

[Download the diagram](images/89/failover-test.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate at the end of this chapter. The pair, the spokes and the routes were built in earlier chapters; bold labels are made or changed here.

1. A stream of requests runs from `vpct-prod-app-z1-01` to `vpct-dev-app-z1-01` through the firewall, one a second.
2. The failover makes node 2 active. The dashed arrow shows the path after it: port2 of node 2, `10.10.65.10`.
3. The connector moves the hub ingress routes in `vpct-hub-tgw-ingress-rt` from `10.10.1.10` to `10.10.65.10`.
4. The loop `spoke-follow.sh` moves the spoke routes, which the connector leaves alone.

## Terms used in this tutorial

- **Failover**: the passive firewall becomes active.
- **Next hop**: the address a route sends packets to. After a failover the hub routes name the new active firewall's port2.
- **Gap**: the time between the last reply before and the first reply after.
- **Failback**: returning the traffic to the first firewall.

## Before you begin

- Chapter 88 done: the pair up, the hub routes at `10.10.1.10`, and the spoke routes pointing at `10.10.1.10`.
- The stream in step 2 needs a way in to the prod server (the bastion) and a dev server to connect to.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter measures

| Question | How it is answered |
|---|---|
| How long does traffic stop? | A timestamped stream of requests from a prod server to a dev server |
| Do the hub's ingress routes move? | The route list before and after |
| Does the public address range move? | The range's zone binding before and after |
| Does it return? | The same, after failback |

## What IBM and Fortinet say

- IBM says that on failover the connector finds routes whose next hop is the old active node, deletes each and creates a new one with the same destination, the new node's port address and the new node's zone. A route's zone cannot be changed in place. It also updates the range's zone binding.
- IBM's pages and a 2 October 2026 blog say a custom hub ingress table works. The blog's downtime was 15 to 70 seconds, tested with `execute ha failover set 1`.
- Fortinet's 7.6.0 guide says "You cannot use non-default route tables for the internal subnet's route table failover in IBM VPC."
- Which tables the connector scans is not documented.

## Other options

How to cause the failover:

| Option | When to pick it | Notes |
|---|---|---|
| Fortinet's failover command | The blog's method | Clean, the node stays up |
| Stop the active server | A real failure | Takes the node away |

## Step 1: Record the starting point

```sh
ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-tgw-ingress-rt --output json | jq -r '.[] | [.name, .destination, .next_hop.address, .zone.name] | @tsv' | tee before-routes.txt
ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-fgt-par-rtb-<suffix> --output json | jq -r '.[] | [.name, .destination, .next_hop.address, .zone.name] | @tsv' | tee before-par-routes.txt
ibmcloud is public-address-range vpct-hub-fgt-par-<suffix> --output json | jq -c '{name, cidr, zone: .target.zone.name}'
```

On the FortiGate: `get system ha status`.

```text
$ ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-tgw-ingress-rt --output json | jq -r ".[] | [.name, .destination, .next_hop.address, .zone.name, .id] | @tsv"
vpct-hub-tgw-dev-to-fgt-rt	10.30.0.0/16	10.10.1.10	us-east-1	4482fa5e
vpct-hub-tgw-prod-to-fgt-rt	10.20.0.0/16	10.10.1.10	us-east-1	c9fe714a
$ ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-fgt-par-rtb-jkcw   (the range table made by the tile)
par-route-jkcw	<par-address>/32	10.10.0.10	us-east-1	20d19cc2
$ ibmcloud is public-address-range vpct-hub-fgt-par-jkcw --output json | jq -c '{name, cidr, zone: .target.zone.name, vpc: .target.vpc.name}'
{"name":"vpct-hub-fgt-par-jkcw","cidr":"<par-address>/32","zone":"us-east-1","vpc":"vpct-hub"}
```
<!-- ev: before -->

The range is the one the tile made, `vpct-hub-fgt-par-<suffix>`. The binding to the zone is in `target.zone`; the CLI shows no top-level `zone` for it.

## Step 2: Start a steady stream

From a prod server, connect to the dev server every second and log the time and the result:

```sh
APP1=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
DEV=$(ibmcloud is instance vpct-dev-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
ssh -J ubuntu@$BASTION ubuntu@$APP1 "while true; do if nc -z -w 1 $DEV 22; then r=ok; else r=fail; fi; echo \$(date -u +%T.%N) \$r; sleep 1; done" | tee stream.txt
```

Leave it running in a second terminal.

```text
$ head -3 stream.txt
20:35:37.829365846 ok
20:35:38.838893654 ok
20:35:39.848499032 ok
```
<!-- ev: s2 -->

## Step 3: Cause the failover

On the primary FortiGate:

```fortios
execute ha failover set 1
```

The command asks `Do you want to continue? (y/n)`. A command sent over SSH on standard input is cancelled unless you also send `y`: the lab's first try ended with "Command cancelled by user" and nothing happened. Note the time. Stop the stream after two minutes.

```text
$ execute ha failover set 1   (on the primary, then y)
failover command sent at 20:37:41.46 UTC
$ stream.txt, lines where the result changes (UTC):
20:37:30.895664285 ok
20:37:45.017424083 fail
20:40:32.826915150 ok
(The result went back to ok only after two fixes by hand, described in "What can go wrong".)
```
<!-- ev: s3 -->

The stream failed four seconds after the command. It did not come back by itself. Stopping the active server instead of using the command was not run in this step. It was run with the loop in step 7.

## Step 4: Measure the gap

```sh
awk '$2=="fail"{if(!s)s=$1; e=$1} $2=="ok"&&s&&!d{d=$1} END{print "first fail", s, "last fail", e, "first ok after", d}' stream.txt
```

```text
$ the firewall's own routes after the failover, on the new primary:  get router info routing-table all
S*      0.0.0.0/0 [10/0] via 10.10.64.1, port1, 00:02:31, [1/0]
C       10.10.64.0/24 is directly connected, port1, 00:08:07
C       10.10.65.0/24 is directly connected, port2, 00:08:07
        (no route for 10.20.0.0/16 or 10.30.0.0/16: the static routes name 10.10.1.1, a gateway in node 1's subnet)
```
<!-- ev: s4 -->

**The first failover did not recover on its own, and the gap is not a clean number.** Traffic stopped at 20:37:45 and returned at 20:40:32, after two fixes made by hand, so the gap of 2 minutes 47 seconds measures the lab's debugging, not the pair. The two fixes:

1. **The firewall's own routes.** The static routes of chapter 86 name the gateway `10.10.1.1`, in node 1's subnet. On node 2 they are not usable, so node 2 had no route to the spokes (the capture in Step 4). The config is the same on both nodes, so add a second pair of routes with node 2's gateway `10.10.65.1`, as chapter 88 now says. The lab added them at 20:40:27.
2. **The spoke routes.** They named node 1's port2. Once node 1 was passive, packets sent there were not forwarded. The lab moved the spoke routes to node 2 (`10.10.65.10`) at 20:39:37.

Because the lab made the two changes within a minute of each other, it did not separate their effects. The stream was `ok` again at 20:40:32, a few seconds after the routes.

## Step 5: Read what moved

```sh
ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-tgw-ingress-rt --output json | jq -r '.[] | [.name, .destination, .next_hop.address, .zone.name] | @tsv' | tee after-routes.txt
diff before-routes.txt after-routes.txt
ibmcloud is public-address-range vpct-hub-fgt-par-<suffix> --output json | jq -c '{name, cidr, zone: .target.zone.name}'
```

```text
$ ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-tgw-ingress-rt --output json | jq -r '.[] | [.name, .destination, .next_hop.address, .zone.name, (.id|.[-8:]), .created_at] | @tsv'
vpct-hub-tgw-dev-to-fgt-rt	10.30.0.0/16	10.10.65.10	us-east-2	c2f7053d	2026-10-31T20:37:53.000Z
vpct-hub-tgw-prod-to-fgt-rt	10.20.0.0/16	10.10.65.10	us-east-2	4b708a5c	2026-10-31T20:37:51.000Z
$ ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-fgt-par-rtb-jkcw   (same query)
par-route-jkcw	<par-address>/32	10.10.64.10	us-east-2	d83839a6	2026-10-31T20:37:54.000Z

Before (step 1):  c9fe714a  4482fa5e  20d19cc2   next hop 10.10.1.10 / 10.10.0.10, zone us-east-1
After:            4b708a5c  c2f7053d  d83839a6   next hop 10.10.65.10 / 10.10.64.10, zone us-east-2
Failover command: 20:37:41   New routes created: 20:37:51, 20:37:53, 20:37:54   (10, 12 and 13 seconds)
$ ibmcloud is public-address-range vpct-hub-fgt-par-jkcw --output json | jq -c '{name, cidr, zone: .target.zone.name}'
{"name":"vpct-hub-fgt-par-jkcw","cidr":"<par-address>/32","zone":"us-east-1"}
```
<!-- ev: s5 -->

**The connector does update a custom ingress table.** Ten, twelve and thirteen seconds after the command it created the two hub ingress routes and the range's route again, with the next hop `10.10.65.10` (and `10.10.64.10` for the range), in zone `us-east-2`, with new route IDs and the same names. So IBM's pages and the 2 October 2026 blog are right for this table, in this version of FortiOS (8.0.2). Fortinet's 7.6.0 sentence "You cannot use non-default route tables for the internal subnet's route table failover" did not hold. The range itself reads `us-east-1` in the capture because it was read before the failover; its zone binding was not read afterwards.

**The spoke routes do not move.** The connector left them alone. In the lab they had to name an address in the zone the traffic enters. The lab tried a hub ingress route in zone 1 with a zone 2 next hop. The API accepted it, and the stream stayed down, but the spoke routes still named the passive node then, so the test is not clean and says nothing sure about cross-zone next hops. Where IBM's pattern says that only the hub's routes change on a cross-zone failover, the lab saw traffic return only when the spoke routes named the node that had become active. A next hop that is a reserved address with no server behind it also carried no traffic.

## Step 6: Fail back

```fortios
execute ha failover set 0
```

```text
$ execute ha failover set 1   (on the new primary, then y; the spoke routes were already pointing at node 1)
failback command sent at 20:46:09.8 UTC
$ stream.txt, lines where the result changes (UTC):
20:46:05.76 fail
20:46:12.80 ok
$ ibmcloud is vpc-routing-table-routes vpct-hub vpct-hub-tgw-ingress-rt ...   (created_at of the routes the connector made)
vpct-hub-tgw-prod-to-fgt-rt	us-east-1	10.10.1.10	2026-10-31T20:46:19.000Z
vpct-hub-tgw-dev-to-fgt-rt	us-east-1	10.10.1.10	2026-10-31T20:46:21.000Z
par-route-jkcw	us-east-1	10.10.0.10	2026-10-31T20:46:22.000Z
```
<!-- ev: s6 -->

`execute ha failover set 1` on the current primary hands the role back; `set 0` only clears the flag and does nothing else. The lab's first failback command was `set 0` and changed nothing.

In this run the spoke routes already named node 1, and the firewall had routes on both nodes. The stream recovered **three seconds after the command**, before the connector had moved the hub routes (it moved them nine to twelve seconds after the command). Node 1 took the role and the spoke routes sent traffic straight to it. The connector left no route from node 2 behind: the hub table held the zone-1 routes only.

## Step 7: Make the spoke routes follow

The connector moves the hub routes and nothing else. A spoke route that names node 1 therefore keeps sending traffic to node 1 after node 2 takes over. Something outside the firewall has to move the spoke routes.

A short loop does it. It reads the next hop of one hub route, which the connector keeps pointing at the active node, and sets the spoke routes to the same address:

```text
want=$(ibmcloud is vpc-routing-table-route vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-prod-to-fgt-rt --output json | jq -r .next_hop.address)
ibmcloud is vpc-routing-table-route-update vpct-prod vpct-prod-default-rt vpct-prod-to-dev-via-fgt-rt --next-hop $want
ibmcloud is vpc-routing-table-route-update vpct-dev  vpct-dev-default-rt  vpct-dev-to-prod-via-fgt-rt  --next-hop $want
```

The estate module holds the loop as `terraform/estate/scripts/spoke-follow.sh`, which is in the estate download, [vpc-tutorials-estate.tar.gz](../vpc-tutorials-estate.tar.gz). It compares each spoke route with the hub route every five seconds and updates only the ones that differ. Start it from a machine that is logged in to the account, then repeat steps 3 and 4.

With the loop running, the stream came back about 20 seconds after the failover command and about 28 seconds after the active server was stopped. The hub routes had moved after about 10 seconds. The rest is the time the loop takes to read and update the routes. The same loop moved the spoke routes back when the original node returned.

The loop needs an API key or trusted profile that can update routes in both spoke VPCs and read the hub's. It is a part you run and look after. If it stops, the firewall pair still fails over and the spoke traffic does not follow.

## What can go wrong

- The stream shows no gap. The traffic did not go through the firewall (chapter 86's routes are missing).
- The traffic does not come back after the failover. Check, in order: the firewall's routes on the new primary, and the next hop of the spoke routes.
- The gap is longer than 70 seconds. Record it.
- A route points at the old node after the failover. The connector did not update that table. Move it by hand and tell the owner.
- The connector's key is wrong or rotated. Failover moves nothing.

## Next steps

This is the end of series 8. Series 9 builds the estate end to end. To clean up, destroy the pair's deployment, and delete the hub routes of chapter 88. The pair costs about $0.68 an hour for the licences plus the servers. Prices are FortiGate list prices at the time of writing; check the current price in the IBM Cloud catalog.

```text
$ tools/cost-guard.sh
cost-guard: nothing costing money is tagged project:vpc-tutorials
$ tools/hygiene-check.sh
hygiene-check: 55 resources checked, 0 violations
```
<!-- ev: s7 -->

## Where these come from

- [VPC firewall options](https://cloud.ibm.com/docs/classic-to-vpc?topic=classic-to-vpc-vpc-firewall-options): the failover details.
- [Transit VPC pattern](https://cloud.ibm.com/docs/pattern-transit-vpc?topic=pattern-transit-vpc-transit-vpc): which routes change.
- `research/2026-10-28-fortigate-research.md`, section 3: where the sources disagree.
