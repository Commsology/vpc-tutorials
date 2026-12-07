# Filtering routes on a Transit Gateway and proving it
<!-- evidence: executed -->
<!-- style: v1 -->

Add a prefix filter to the dev connection of a Transit Gateway, read route reports before and after, and show that no other VPC can reach vpct-dev.

This is chapter 74 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It starts where chapter 73 ends: `vpct-tgw-local` joins four VPCs and prod reaches dev. The spec asks for a filter that keeps dev out of prod. IBM's pages say a filter on a connection decides which of its prefixes every other connection can reach, so this filter keeps dev out of all of them.

By the end you can do five things:

- Read a route report and find the dev prefix in it.
- Create a prefix filter on the dev connection that denies the dev range.
- Read a second report and confirm the prefix is gone.
- Show that prod and shared services cannot reach dev.
- Say how filter order and the two-connection limit work.

![Region us-east with the VPCs vpct-dev, vpct-prod and a shared VPC joined by the Transit Gateway vpct-tgw-local. A new prefix filter on the connection vpct-tgw-dev denies 10.30.0.0/16. The prod server cannot reach the dev server vpct-dev-app-z1-01 and still reaches the shared server.](images/74/prefix-filter.drawio.svg)

[Download the diagram](images/74/prefix-filter.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. A prefix filter on the connection `vpct-tgw-dev` denies 10.30.0.0/16 with `--le 32`. The prefix that the connection learned, 10.30.0.0/18, then leaves the route report.
2. The dashed arrow shows that the prod server cannot reach `vpct-dev-app-z1-01`. The solid arrow shows that it still reaches the server in the shared VPC.

## Terms used in this tutorial

- **Prefix filter**: a rule on a connection that permits or denies a prefix. Filters are ordered. The first match wins.
- **Default filter**: the choice for prefixes no filter matches. Permit by default.
- **`ge` and `le`**: the shortest and longest prefix length a filter applies to.
- **Route report**: a list of the routes a gateway knows, by connection.

## Before you begin

- Chapter 73 done: `vpct-tgw-local`, its four connections, and the paths from prod to shared and dev, with the network ACL rules from Step 5 of that chapter. The run rebuilt the gateway first, because chapter 73's clean-up had removed it.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Prefix filter | on `vpct-tgw-dev`: deny `10.30.0.0/16` |

## What IBM says about prefix filters

- Filters are an ordered list. Connections are permitted or denied according to the order, and the default filter applies to every prefix that no filter matches.
- IBM says the default **Permit prefixes** means all prefixes in a connection are accessible to all other connections on the gateway. **Deny prefixes** means no prefix of this connection is accessible to any other connection.
- A filter takes `--prefix`, `--action permit|deny`, and optional `--le`, `--ge` and `--before`. A filter matches the prefixes the connection **learned** (the `/18` blocks in the route report), not host addresses.
- A gateway allows prefix filters on 2 connections, and 10 filters per connection, per the research note.
- Filters apply to the routes of the connection they belong to. They do not work as "prod may not see dev". One filter hides the prefix from every other connection.
- The skill `ibm-cloud-vpc` reports that a route a filter drops does not show in the route report. This chapter checks it.

## Other options

How to keep one VPC from another:

| Option | When to pick it | Notes |
|---|---|---|
| Prefix filter on the connection (this chapter) | Hide one VPC from all | Applies to every other connection |
| Network ACL or security group | One pair of VPCs | Chapter 22 and 23 |
| Firewall in the hub | Inspect and decide | Series 8 |

## Step 1: Read the route report before

```sh
ibmcloud tg route-report-create <gateway-id>
ibmcloud tg route-reports <gateway-id>
```

```text
$ ibmcloud tg route-report-create $GW; ibmcloud tg route-report $GW $REPORT_ID --output json | jq ...   (before the filter)
vpct-tgw-dev	10.30.0.0/18
vpct-tgw-hub	10.10.0.0/18
vpct-tgw-hub	10.10.64.0/18
vpct-tgw-prod	10.20.0.0/18
vpct-tgw-prod	10.20.128.0/18
vpct-tgw-prod	10.20.64.0/18
vpct-tgw-shared	10.40.0.0/18
vpct-tgw-shared	10.40.64.0/18
```
<!-- ev: out1 -->

The prefix learned from `vpct-tgw-dev` is `10.30.0.0/18`, the address prefix of the dev VPC, not the `/16` of the address plan. `route-report <gateway-id> <report-id>` prints one report.

## Step 2: Create the filter

Find the connection ID, then add the filter. The CLI takes the gateway and the connection IDs:

```sh
DEV_CONN=$(ibmcloud tg connections <gateway-id> --output json | jq -r '.[] | select(.name=="vpct-tgw-dev") | .id')
ibmcloud tg prefix-filter-create <gateway-id> $DEV_CONN --prefix 10.30.0.0/16 --action deny --le 32
ibmcloud tg prefix-filters <gateway-id> $DEV_CONN
```

```text
$ DEV_CONN=$(ibmcloud tg connections $GW --output json | jq -r ".[] | select(.name==\"vpct-tgw-dev\") | .id")
$ ibmcloud tg prefix-filter-create $GW $DEV_CONN --prefix 10.30.0.0/16 --action deny --le 32
Creating prefix filter on gateway 0000017d-0000-4000-8000-00000000017d connection 0000017e-0000-4000-8000-00000000017e
OK

FilterID   0000017f-0000-4000-8000-00000000017f
Prefix     10.30.0.0/16
Action     deny
Le         32
Before
Created    2026-10-31T13:21:41.34+00:00
Updated    2026-10-31T13:21:41.34+00:00
$ ibmcloud tg prefix-filters $GW $DEV_CONN
Listing prefix filters for gateway 0000017d-0000-4000-8000-00000000017d connection 0000017e-0000-4000-8000-00000000017e
OK

FilterID   0000017f-0000-4000-8000-00000000017f
Prefix     10.30.0.0/16
Action     deny
Le         32
Before
Created    2026-10-31T13:21:41.34+00:00
Updated    2026-10-31T13:21:41.34+00:00
```
<!-- ev: out2 -->

The first command's options are the ones IBM's page lists. `--le 32` makes the filter cover every prefix inside `10.30.0.0/16`.

## Step 3: Read the report after

```sh
ibmcloud tg route-report-create <gateway-id>
ibmcloud tg route-reports <gateway-id>
```

```text
$ (new route report after the filter)
vpct-tgw-hub	10.10.0.0/18
vpct-tgw-hub	10.10.64.0/18
vpct-tgw-prod	10.20.0.0/18
vpct-tgw-prod	10.20.128.0/18
vpct-tgw-prod	10.20.64.0/18
vpct-tgw-shared	10.40.0.0/18
vpct-tgw-shared	10.40.64.0/18
```
<!-- ev: out3 -->

The dev prefix is gone from the report. A route the filter drops is not shown with a status; it is missing. The report was taken 30 seconds after the filter was created.

## Step 4: Show that dev is out of reach

```sh
DEV=$(ibmcloud is instance vpct-dev-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
ssh ubuntu@<prod-server-address> "nc -zv -w 3 $DEV 22; nc -zv -w 3 <shared-server-address> 22"
```

```text
$ nc -zv -w 3 $DEV 22   (on a vpct-prod server)
nc: connect to 10.30.0.4 port 22 (tcp) timed out: Operation now in progress
Connection to 10.40.0.12 22 port [tcp/ssh] succeeded!
```
<!-- ev: out4 -->

The connection from prod to dev fails, and the one to shared still works. A filter on the dev connection hides the dev range from every other connection.

## Step 5: Order and limits

A permit for one host address does nothing, because a filter matches learned prefixes. Create one anyway, then a permit for the learned prefix, both placed before the deny:

```sh
ibmcloud tg prefix-filter-create <gateway-id> $DEV_CONN --prefix 10.30.0.4/32 --action permit --before <deny-filter-id>
ibmcloud tg prefix-filter-create <gateway-id> $DEV_CONN --prefix 10.30.0.0/18 --action permit --before <deny-filter-id>
```

```text
$ ibmcloud tg prefix-filter-create $GW $DEV_CONN --prefix 10.30.0.4/32 --action permit --before $DENY_FILTER_ID
Creating prefix filter on gateway 0000017d-0000-4000-8000-00000000017d connection 0000017e-0000-4000-8000-00000000017e
OK

FilterID   00000180-0000-4000-8000-000000000180
Prefix     10.30.0.4/32
Action     permit
Before     0000017f-0000-4000-8000-00000000017f
Created    2026-10-31T13:23:01.77+00:00
Updated    2026-10-31T13:23:01.77+00:00
$ ibmcloud tg prefix-filters $GW $DEV_CONN
{"prefix":"10.30.0.4/32","action":"permit","le":null,"before":"0000017f-0000-4000-8000-00000000017f"}
{"prefix":"10.30.0.0/16","action":"deny","le":32,"before":null}
$ (route report after the permit; dev connection only)
$ nc -zv -w 3 10.30.0.4 22   (on a vpct-prod server)
nc: connect to 10.30.0.4 port 22 (tcp) timed out: Operation now in progress
$ ibmcloud tg prefix-filter-create $GW $DEV_CONN --prefix 10.30.0.0/18 --action permit --before $DENY_FILTER_ID
Creating prefix filter on gateway 0000017d-0000-4000-8000-00000000017d connection 0000017e-0000-4000-8000-00000000017e
OK

FilterID   00000181-0000-4000-8000-000000000181
Prefix     10.30.0.0/18
Action     permit
Before     0000017f-0000-4000-8000-00000000017f
Created    2026-10-31T13:24:24.076+00:00
Updated    2026-10-31T13:24:24.076+00:00
$ ibmcloud tg prefix-filters $GW $DEV_CONN
{"prefix":"10.30.0.4/32","action":"permit","le":null,"before":"00000181-0000-4000-8000-000000000181"}
{"prefix":"10.30.0.0/18","action":"permit","le":null,"before":"0000017f-0000-4000-8000-00000000017f"}
{"prefix":"10.30.0.0/16","action":"deny","le":32,"before":null}
$ (route report after the second permit; dev connection only)
vpct-tgw-dev	10.30.0.0/18
$ nc -zv -w 3 10.30.0.4 22   (on a vpct-prod server)
Connection to 10.30.0.4 22 port [tcp/ssh] succeeded!
```
<!-- ev: out5 -->

With the host permit the report still lacked the dev prefix and the connection still timed out. With the permit for `10.30.0.0/18` before the deny, the prefix came back and the connection worked.

## What can go wrong

- The route report still lists the prefix. The report may need a new run, or it may list prefixes the filter dropped.
- A permit for a host address. It matches nothing, because the filter works on the learned prefix.
- A third connection with filters is refused. The limit is two connections with filters.

## Next steps

Chapter 75 compares GRE tunnels. To remove the filter:

```sh
echo y | ibmcloud tg prefix-filter-delete <gateway-id> $DEV_CONN <filter-id> -f
```

```text
$ ibmcloud tg prefix-filter-delete $GW $DEV_CONN <filter-id> -f
Filter 00000180-0000-4000-8000-000000000180 is deleted.
$ ibmcloud tg prefix-filter-delete $GW $DEV_CONN <filter-id> -f
Filter 00000181-0000-4000-8000-000000000181 is deleted.
$ ibmcloud tg prefix-filter-delete $GW $DEV_CONN <filter-id> -f
Filter 0000017f-0000-4000-8000-00000000017f is deleted.
$ (route report after the deletes; dev connection only)
after a further minute or two the prefix is back:
vpct-tgw-dev	10.30.0.0/18
```
<!-- ev: out6 -->

The prefix was back in the report about 20 seconds after the last delete, and the connection worked. Delete all three filters. The `prefix-filter-delete` command asks for confirmation unless it gets `y` on standard input.

## Where these come from

- [Creating and deleting prefix filters](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-adding-prefix-filters): the options, the default filter, the order.
- Research note `research/2026-10-28-misleading-docs-networking.md`, section 6: the limits and route reports.
