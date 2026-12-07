# Connecting two regions with a global Transit Gateway
<!-- evidence: executed -->
<!-- style: v1 -->

Create the recovery hub VPC in us-south, join it and the us-east hub to a global Transit Gateway, and read the route report that shows each side's prefixes.

This is chapter 77 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It starts after chapter 74. `vpct-tgw-local` joins four VPCs in us-east. This chapter adds a second gateway that reaches us-south. Chapter 91 builds the rest of the recovery region on it.

By the end you can do five things:

- Create the VPC `vpct-dr-hub` in us-south.
- Create a global Transit Gateway.
- Connect the two hub VPCs to it.
- Read a route report with a prefix from each region.
- Say what the one-global-gateway rule means for the design.

![Two regions side by side. In us-east the existing hub VPC vpct-hub. In us-south a new VPC vpct-dr-hub with address prefixes in zones 1 and 2. The new global Transit Gateway vpct-tgw-global, with the location us-east, has one connection to each hub.](images/77/global-transit-gateway.drawio.svg)

[Download the diagram](images/77/global-transit-gateway.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The VPC `vpct-dr-hub` (10.110.0.0/16) is created in us-south, with the prefix `vpct-dr-hub-z1` (10.110.0.0/18) in zone 1 and `vpct-dr-hub-z2` (10.110.64.0/18) in zone 2.
2. The global Transit Gateway `vpct-tgw-global` has the location us-east.
3. The connections `vpct-tgw-global-hub` and `vpct-tgw-global-dr-hub` join the two hub VPCs to the gateway.

## Terms used in this tutorial

- **Global routing**: a gateway that connects VPCs in any IBM Cloud multi-zone region.
- **Redundancy group**: a named set of global gateways, one per region at most, that give redundancy.
- **Recovery region**: here, us-south, the place the estate is rebuilt after a loss of us-east.

## Before you begin

- Chapter 73 done: `vpct-hub` and `vpct-tgw-local`. The hub is `10.10.0.0/16`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-south -g vpct-lab
```

## What this chapter builds

| What | Name | Region |
|---|---|---|
| VPC | `vpct-dr-hub`, `10.110.0.0/16`, prefixes in zones 1 and 2 | us-south |
| Global Transit Gateway | `vpct-tgw-global` | location us-east |
| Connections | `vpct-tgw-global-hub`, `vpct-tgw-global-dr-hub` | |

## What IBM says about global gateways

- A global gateway connects VPC resources in all multi-zone regions.
- With global routing, the location of the gateway affects latency. IBM says to choose the region closest to the resources that you need connected.
- You can upgrade a gateway's routing option later, and pricing changes accordingly.
- Redundancy groups are supported only for global gateways, and only one gateway per region is allowed in a group.
- A VPC joins many local gateways and one global gateway. The lab tried a second global attach and it was rejected (step 5). The hub is on this one. The prod, dev and shared VPCs stay on the local gateway.
- A gateway is a regional resource: its configuration is not copied to other regions.

## Other options

How to join regions:

| Option | When to pick it | Notes |
|---|---|---|
| Global Transit Gateway (this chapter) | Many VPCs, several regions | One global attach per VPC |
| Local gateway in each region, joined by a VPN | Few prefixes | You run the tunnels |
| Redundancy group | Two global gateways for failure of one region | IBM's pages; not built here |

## Step 1: Create the recovery hub VPC

```sh
ibmcloud is vpc-create vpct-dr-hub --address-prefix-management manual --resource-group-name vpct-lab
ibmcloud is vpc-address-prefix-create vpct-dr-hub-z1 vpct-dr-hub us-south-1 10.110.0.0/18
ibmcloud is vpc-address-prefix-create vpct-dr-hub-z2 vpct-dr-hub us-south-2 10.110.64.0/18
```

```text
$ ibmcloud is vpc-create vpct-dr-hub --address-prefix-management manual --resource-group-name vpct-lab
Name                                           vpct-dr-hub
Status                                         available
$ ibmcloud is vpc-address-prefix-create vpct-dr-hub-z1 vpct-dr-hub us-south-1 10.110.0.0/18
Name          vpct-dr-hub-z1
CIDR block    10.110.0.0/18
Zone          us-south-1
$ ibmcloud is vpc-address-prefix-create vpct-dr-hub-z2 vpct-dr-hub us-south-2 10.110.64.0/18
Name          vpct-dr-hub-z2
CIDR block    10.110.64.0/18
Zone          us-south-2
```
<!-- ev: s1 -->

Rename the default security group, network ACL and routing table to `vpct-dr-hub-default-sg`, `vpct-dr-hub-default-acl` and `vpct-dr-hub-default-rt`, and tag the VPC and the group, as chapter 20 does, with `series:7` and `chapter:77`.

The lab plan names the recovery region's resources with the prefix `vpct-dr-`.

## Step 2: Create the gateway

```sh
ibmcloud tg gateway-create --name vpct-tgw-global --location us-east --routing global --resource-group-id <vpct-lab-group-id>
ibmcloud tg gateways
```

```text
$ ibmcloud tg gateway-create --name vpct-tgw-global --location us-east --routing global --resource-group-id <vpct-lab-group-id>
Creating gateway under account <redacted> as user <redacted>...
OK

GatewayID                        00000182-0000-4000-8000-000000000182
CRN                              crn:v1:bluemix:public:transit:us-east:a/<redacted>::gateway:00000182-0000-4000-8000-000000000182
Name                             vpct-tgw-global
Routing                          global
Location                         us-east
Created                          2026-10-31T17:56:47.411+00:00
Resource group ID                0123456789abcdef0123456789abcdef
Status                           pending
GRE Enhanced Route Propagation   false
Connection count                 0
Connection needs attention       false
```
<!-- ev: s2 -->

Get the group ID with `ibmcloud resource group vpct-lab --output json | jq -r '.[0].id'`. Tag the gateway with its CRN. It was `available` within about a minute.

## Step 3: Connect the two hubs

```sh
for V in hub dr-hub; do
  CRN=$(ibmcloud is vpc vpct-$V --output json | jq -r '.crn')
  ibmcloud tg connection-create <gateway-id> --name vpct-tgw-global-$V --network-type vpc --network-id "$CRN"
done
ibmcloud tg connections <gateway-id>
```

`ibmcloud is vpc` reads one region at a time. Read the CRN of `vpct-dr-hub` with the CLI targeted at us-south, then create both connections from any region: the gateway took the us-south VPC by its CRN. Both connections were `attached` in about a minute.

```text
$ ibmcloud tg connection-create <gateway-id> --name vpct-tgw-global-hub --network-type vpc --network-id <crn of vpct-hub>
Creating connection for gateway 00000182-0000-4000-8000-000000000182 under account <redacted> as user <redacted>...
OK
Name                    vpct-tgw-global-hub
Connection ID           00000183-0000-4000-8000-000000000183
Status                  pending
Network ID              crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000184-0000-4000-8000-000000000184
Network Type            vpc
Default Prefix Filter   permit
$ ibmcloud tg connection-create <gateway-id> --name vpct-tgw-global-dr-hub --network-type vpc --network-id <crn of vpct-dr-hub>
Creating connection for gateway 00000182-0000-4000-8000-000000000182 under account <redacted> as user <redacted>...
OK
Name                    vpct-tgw-global-dr-hub
Connection ID           00000185-0000-4000-8000-000000000185
Status                  pending
Network ID              crn:v1:bluemix:public:is:us-south:a/<redacted>::vpc:r006-00000186-0000-4000-8000-000000000186
Network Type            vpc
Default Prefix Filter   permit
$ ibmcloud tg connections <gateway-id>
Name                     Network Type   Connection ID                          Status     Default Prefix Filter   Network ID
vpct-tgw-global-hub      vpc            00000183-0000-4000-8000-000000000183   attached   permit                  crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000184-0000-4000-8000-000000000184
vpct-tgw-global-dr-hub   vpc            00000185-0000-4000-8000-000000000185   attached   permit                  crn:v1:bluemix:public:is:us-south:a/<redacted>::vpc:r006-00000186-0000-4000-8000-000000000186
```
<!-- ev: s3 -->

## Step 4: Read the route report

```sh
ibmcloud tg route-report-create <gateway-id>
ibmcloud tg route-reports <gateway-id>
```

IBM says to wait 5 minutes after a connection reaches the Active state, or the report is partial.

```text
$ ibmcloud tg route-report-create <gateway-id>
Creating route report for gateway 00000182-0000-4000-8000-000000000182 under account <redacted> as user <redacted>...
OK
ReportID      00000187-0000-4000-8000-000000000187
Status        pending
Created       2026-10-31T18:00:59.841Z
Updated       2026-10-31T18:00:59.841Z
Connections
     None
Overlapping Routes
     None
Listing route reports for gateway 00000182-0000-4000-8000-000000000182 under account <redacted> as user <redacted>...
OK
ReportID      00000187-0000-4000-8000-000000000187
Status        complete
Created       2026-10-31T18:00:59.841Z
Updated       2026-10-31T18:01:13.970Z
Connections
     Connection ID   00000183-0000-4000-8000-000000000183
     Name            vpct-tgw-global-hub
     Type            vpc
     Bgps
          Route              10.10.0.0/18
          Local Preference   190
          ASPath             (65201 4201065535) 4203065535
          Used               yes
          Route              10.10.64.0/18
          Local Preference   190
          ASPath             (65201 4201065546) 4203065546
          Used               yes
     Routes
          Route   10.10.0.0/18
          Route   10.10.64.0/18
     Connection ID   00000185-0000-4000-8000-000000000185
     Name            vpct-tgw-global-dr-hub
     Type            vpc
     Bgps
          Route              10.110.0.0/18
          Local Preference   190
          ASPath             (65201 4201065540) 4203065540
          Used               yes
          Route              10.110.64.0/18
          Local Preference   190
          ASPath             (65201 4201065544) 4203065544
          Used               yes
     Routes
          Route   10.110.0.0/18
          Route   10.110.64.0/18
Overlapping Routes
     None
```
<!-- ev: s4 -->

Each connection shows the two address prefixes of its own VPC: the `/18` prefixes `10.10.0.0/18` and `10.10.64.0/18` for the hub, and `10.110.0.0/18` and `10.110.64.0/18` for the recovery hub. The report lists prefixes, not the `/16` block that each VPC's plan uses. It shows no overlapping routes. No server exists in the recovery hub yet, so the chapter checks the routes and not a connection. Chapter 91 tests the path.

## Step 5: Try a second global gateway

Create `vpct-tgw-global2` (global, location us-south) and try to connect the hub to it.

```text
$ ibmcloud tg connection-create <second-global-gateway-id> --name vpct-tgw-global2-hub --network-type vpc --network-id <crn of vpct-hub>
Creating connection for gateway 00000188-0000-4000-8000-000000000188 under account <redacted> as user <redacted>...
FAILED
Error code: invalid_state
Error message: The requested network is already connected to an existing transit gateway.
Trace ID: 00000189-0000-4000-8000-000000000189
```
<!-- ev: s5 -->

The attach fails with `invalid_state` while the hub is on `vpct-tgw-global`. Delete the second gateway when you have seen it.

## What can go wrong

- The second attach fails with "The requested network is already connected to an existing transit gateway." The VPC is on another gateway already.
- The prefix does not appear. A VPC with no address prefix has nothing to advertise. The prefixes of both hubs exist.
- The gateway is created in the wrong region by the targeted region. The location option sets it.

## Next steps

Chapter 78 shares DNS across VPCs. To remove the gateway and the recovery hub VPC while the series is paused:

```sh
ibmcloud tg connection-delete <gateway-id> <connection-id> -f
ibmcloud tg gateway-delete <gateway-id> -f
ibmcloud is vpc-delete vpct-dr-hub -f
```

IBM's catalogue prices global data transfer at twice the local rate per gigabyte, and bills each connection. Delete the gateway between sessions.

```text
$ ibmcloud tg gateway-delete <second-gateway-id> -f
Deleting gateway 00000188-0000-4000-8000-000000000188 under account <redacted> as user <redacted>...
OK
Gateway 00000188-0000-4000-8000-000000000188 is deleted.
$ ibmcloud tg connection-delete <gateway-id> <connection-id> -f
Deleting connection 00000183-0000-4000-8000-000000000183 on gateway 00000182-0000-4000-8000-000000000182 under account <redacted> as user <redacted>...
OK
Connection 00000183-0000-4000-8000-000000000183 is deleted.
$ ibmcloud tg connection-delete <gateway-id> <connection-id> -f
Deleting connection 00000185-0000-4000-8000-000000000185 on gateway 00000182-0000-4000-8000-000000000182 under account <redacted> as user <redacted>...
OK
Connection 00000185-0000-4000-8000-000000000185 is deleted.
$ ibmcloud tg gateway-delete <gateway-id> -f
Deleting gateway 00000182-0000-4000-8000-000000000182 under account <redacted> as user <redacted>...
OK
Gateway 00000182-0000-4000-8000-000000000182 is deleted.
$ ibmcloud is vpc-delete vpct-dr-hub -f
Deleting vpc vpct-dr-hub under account <redacted> as user <redacted>...
OK
vpc vpct-dr-hub is deleted.
```
<!-- ev: s6 -->

Delete the connections first, then the gateway, then the VPC. The gateway stays in the list as `deleting` for a few minutes after the delete returns. Delete the VPC from its own region: `ibmcloud target -r us-south` first.

## Where these come from

- [Generating a route report](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-route-reports): what the report shows and how long to wait.
- [Creating a transit gateway](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-ordering-transit-gateway): global routing, redundancy groups, the command.
- Skill `ibm-cloud-vpc`, connectivity reference, X1 and X2: that a gateway is regional.
