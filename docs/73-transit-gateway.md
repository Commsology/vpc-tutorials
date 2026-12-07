# Joining the VPCs with a local Transit Gateway
<!-- evidence: executed -->
<!-- style: v1 -->

Create the VPCs vpct-hub and vpct-dev, join them with vpct-prod and vpct-shared through a local Transit Gateway, and reach servers across it.

This is chapter 73 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It starts after chapter 72. Until now `vpct-prod` and `vpct-shared` have no path between them. This chapter creates the two missing VPCs and one Transit Gateway that joins all four.

By the end you can do six things:

- Create the VPCs `vpct-hub` and `vpct-dev` with their address prefixes.
- Create a server in `vpct-dev`.
- Create a local Transit Gateway in us-east.
- Connect four VPCs to it.
- Reach a server in `vpct-shared` from `vpct-prod`, and one in `vpct-dev`.
- Say which VPC the Transit Gateway cannot join in this series, and why.

![Region us-east with four VPCs. A new local Transit Gateway, vpct-tgw-local, has one connection to each of vpct-prod, vpct-hub, vpct-dev and vpct-shared. The hub and dev VPCs, with a server in dev, are new.](images/73/transit-gateway.drawio.svg)

[Download the diagram](images/73/transit-gateway.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The VPC `vpct-hub` is created with the range 10.10.0.0/16 and address prefixes in zones 1 and 2. It has no subnets yet.
2. The VPC `vpct-dev` is created with the range 10.30.0.0/16, the subnet `vpct-dev-app-z1` (10.30.0.0/24) and the server `vpct-dev-app-z1-01`.
3. The local Transit Gateway `vpct-tgw-local` is created in us-east.
4. The gateway has four connections, one to each VPC: `vpct-tgw-prod`, `vpct-tgw-dev`, `vpct-tgw-shared` and `vpct-tgw-hub`. The gateway learns each VPC's address prefixes. Traffic between them still has to pass the security groups and network ACLs.
5. Rules are added so that a server in `vpct-prod` can open SSH to the dev and shared VPCs: a rule in the shared server's security group, and rules in the prod network ACL.

## Terms used in this tutorial

- **Transit Gateway**: an IBM Cloud service that joins VPCs and other networks, so that they can reach each other.
- **Local routing**: a gateway that connects networks in its own region only.
- **Connection**: the link between a gateway and one network, such as a VPC.
- **Route report**: a list of the routes a gateway has learned from each connection.
- **Hub and spoke**: a layout where spokes (prod, dev, shared services) reach each other through a hub.

## Before you begin

- Chapter 54 done: `vpct-shared`, its subnet and its server `vpct-shared-svc-z1-01` with the group `vpct-shared-svc-sg`. A server in `vpct-prod` that you can log in to, to test from.
- The plug-in: `ibmcloud plugin install tg`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | Address |
|---|---|---|
| VPC | `vpct-hub` | `10.10.0.0/16`, zones 1 and 2 |
| VPC | `vpct-dev` | `10.30.0.0/16` |
| Subnet | `vpct-dev-app-z1` | `10.30.0.0/24` |
| Server | `vpct-dev-app-z1-01` | |
| Transit Gateway | `vpct-tgw-local` | local, us-east |
| Connections | `vpct-tgw-prod`, `vpct-tgw-dev`, `vpct-tgw-shared`, `vpct-tgw-hub` | |

The lab plan says `vpct-dev` is created in chapter 30. Chapter 30 does not create it, so this chapter does.

## What IBM says about Transit Gateway

- A gateway has local or global routing. Local connects VPCs in the gateway's own region.
- An account has 10 gateways at most, 5 per region. A gateway takes 10 VPC connections.
- A VPC can join many local gateways and one global gateway.
- A VPC connection can be to a VPC in this account or, with approval, another account.
- A VPN gateway can join a gateway as a connection for dynamic routing. Chapter 71's VPN is static, so it does not join.
- Prefix filters decide which prefixes of a connection other connections can reach. Chapter 74 uses them.

## Other options

How to join VPCs:

| Option | When to pick it | Notes |
|---|---|---|
| Local Transit Gateway (this chapter) | VPCs in one region | Chapter 77 adds global |
| Global Transit Gateway | VPCs in several regions | Chapter 77 |
| VPN | A site, or a VPC without a gateway | Chapter 71 |
| Private Path | One service, not a network | Chapter 56 |

## Step 1: Create the VPCs

```sh
ibmcloud is vpc-create vpct-hub --address-prefix-management manual --resource-group-name vpct-lab
ibmcloud is vpc-address-prefix-create vpct-hub-z1 vpct-hub us-east-1 10.10.0.0/18
ibmcloud is vpc-address-prefix-create vpct-hub-z2 vpct-hub us-east-2 10.10.64.0/18
ibmcloud is vpc-create vpct-dev --address-prefix-management manual --resource-group-name vpct-lab
ibmcloud is vpc-address-prefix-create vpct-dev-z1 vpct-dev us-east-1 10.30.0.0/18
ibmcloud is subnet-create vpct-dev-app-z1 vpct-dev --ipv4-cidr-block 10.30.0.0/24 --resource-group-name vpct-lab
```

```text
$ ibmcloud is vpc-create vpct-hub --address-prefix-management manual --resource-group-name vpct-lab
Name                                           vpct-hub
Status                                         available
$ ibmcloud is vpc-address-prefix-create vpct-hub-z1 vpct-hub us-east-1 10.10.0.0/18
Name          vpct-hub-z1
CIDR block    10.10.0.0/18
Zone          us-east-1
$ ibmcloud is vpc-address-prefix-create vpct-hub-z2 vpct-hub us-east-2 10.10.64.0/18
Name          vpct-hub-z2
CIDR block    10.10.64.0/18
Zone          us-east-2
$ ibmcloud is vpc-create vpct-dev --address-prefix-management manual --resource-group-name vpct-lab
Name                                           vpct-dev
Status                                         available
$ ibmcloud is vpc-address-prefix-create vpct-dev-z1 vpct-dev us-east-1 10.30.0.0/18
Name          vpct-dev-z1
CIDR block    10.30.0.0/18
Zone          us-east-1
$ ibmcloud is subnet-create vpct-dev-app-z1 vpct-dev --ipv4-cidr-block 10.30.0.0/24 --resource-group-name vpct-lab
Name                vpct-dev-app-z1
Status              pending
IPv4 CIDR           10.30.0.0/24
Zone                us-east-1
```
<!-- ev: out1 -->

Rename the default security group, network ACL and routing table of both VPCs and tag everything, as chapter 20 does, with `series:7` and `chapter:73`. The hub gets its subnets in series 8.

## Step 2: Create a server in the dev VPC

```sh
ibmcloud is security-group-create vpct-dev-app-sg vpct-dev --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-dev-app-sg inbound tcp --port-min 22 --port-max 22 --remote 10.0.0.0/8 --name dev-ssh-in --vpc vpct-dev
ibmcloud is instance-create vpct-dev-app-z1-01 vpct-dev us-east-1 bx2-2x8 vpct-dev-app-z1 \
  --image <image-name> --keys vpct-lab-key \
  --boot-volume '{"name": "vpct-dev-app-z1-01-boot", "volume": {"name": "vpct-dev-app-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:7", "chapter:73"]}}' \
  --pnac-name vpct-dev-app-z1-01-nic0 --pnac-vni-name vpct-dev-app-z1-01-vni0 \
  --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-dev-app-z1-01-ip0 --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-dev-app-sg --resource-group-name vpct-lab
```

```text
$ ibmcloud is security-group-create vpct-dev-app-sg vpct-dev --resource-group-name vpct-lab
Name             vpct-dev-app-sg
$ ibmcloud is security-group-rule-add vpct-dev-app-sg inbound tcp --port-min 22 --port-max 22 --remote 10.0.0.0/8 --name dev-ssh-in --vpc vpct-dev
Name                   dev-ssh-in
Remote                 10.0.0.0/8
$ ibmcloud is instance-create vpct-dev-app-z1-01 vpct-dev us-east-1 bx2-2x8 vpct-dev-app-z1 --image <image-name> --keys vpct-lab-key ... --pnac-vni-sgs vpct-dev-app-sg
Name                                  vpct-dev-app-z1-01
Status                                pending
```
<!-- ev: out2 -->

Tag the group as chapter 25 does. The server has no public address: the test comes from another VPC.

## Step 3: Create the gateway

```sh
ibmcloud tg gateway-create --name vpct-tgw-local --location us-east --routing local --resource-group-id <vpct-lab-group-id>
ibmcloud tg gateways
```

```text
$ ibmcloud tg gateway-create --name vpct-tgw-local --location us-east --routing local --resource-group-id <vpct-lab-group-id>
Creating gateway
OK

GatewayID                        00000177-0000-4000-8000-000000000177
CRN                              crn:v1:bluemix:public:transit:us-east:a/<redacted>::gateway:00000177-0000-4000-8000-000000000177
Name                             vpct-tgw-local
Routing                          local
Location                         us-east
Created                          2026-10-31T13:03:33.363+00:00
Resource group ID                0123456789abcdef0123456789abcdef
Status                           pending
GRE Enhanced Route Propagation   false
Connection count                 0
Connection needs attention       false
$ ibmcloud tg gateways
GRE Enhanced Route Propagation   false
Connection count                 0
Connection needs attention       false
```
<!-- ev: out3 -->

The command takes `--resource-group-id` (the ID, not the name). Get it with `ibmcloud resource group vpct-lab --output json | jq -r '.[0].id'`. Tag the gateway with its CRN, as chapter 11 does for the resource group.

## Step 4: Connect the VPCs

```sh
for V in prod dev shared hub; do
  CRN=$(ibmcloud is vpc vpct-$V --output json | jq -r '.crn')
  ibmcloud tg connection-create <gateway-id> --name vpct-tgw-$V --network-type vpc --network-id "$CRN"
done
ibmcloud tg connections <gateway-id>
```

```text
$ ibmcloud tg connection-create $GW --name vpct-tgw-prod --network-type vpc --network-id "$CRN"   (vpct-prod)
Name                    vpct-tgw-prod
Status                  pending
Network ID              <vpc-crn>
Network Type            vpc
$ ibmcloud tg connection-create $GW --name vpct-tgw-dev --network-type vpc --network-id "$CRN"   (vpct-dev)
Name                    vpct-tgw-dev
Status                  pending
Network ID              <vpc-crn>
Network Type            vpc
$ ibmcloud tg connection-create $GW --name vpct-tgw-shared --network-type vpc --network-id "$CRN"   (vpct-shared)
Name                    vpct-tgw-shared
Status                  pending
Network ID              <vpc-crn>
Network Type            vpc
$ ibmcloud tg connection-create $GW --name vpct-tgw-hub --network-type vpc --network-id "$CRN"   (vpct-hub)
Name                    vpct-tgw-hub
Status                  pending
Network ID              <vpc-crn>
Network Type            vpc
$ ibmcloud tg connections $GW
Listing connections for gateway
Name Network Type Connection
vpct-tgw-prod vpc 00000178-0000-4000-8000-000000000178 attached
vpct-tgw-dev vpc 00000179-0000-4000-8000-000000000179 attached
vpct-tgw-shared vpc 0000017a-0000-4000-8000-00000000017a attached
vpct-tgw-hub vpc 0000017b-0000-4000-8000-00000000017b attached
```
<!-- ev: out4 -->

The usage line lists `--network-account-id` as required, but the command worked without it for VPCs in the same account. All four connections were `attached` within two minutes.

## Step 5: Reach a server across the gateway

The Transit Gateway learns the address prefixes of each VPC. The servers' security groups and the network ACLs still apply. Allow SSH to the shared server from prod, then try each path from a server in `vpct-prod`. The gateway is attached, and the first try still fails, because the prod subnet's network ACL (chapter 22) allows traffic only inside `10.20.0.0/16`. Each direction needs a rule:

```sh
ibmcloud is security-group-rule-add vpct-shared-svc-sg inbound tcp --port-min 22 --port-max 22 --remote 10.20.0.0/16 --name svc-ssh-from-prod --vpc vpct-shared
SHARED=$(ibmcloud is instance vpct-shared-svc-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
DEV=$(ibmcloud is instance vpct-dev-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
ssh ubuntu@<prod-server-address> "nc -zv -w 3 $SHARED 22; nc -zv -w 3 $DEV 22"
for D in 10.30.0.0/16 10.40.0.0/16; do
  ibmcloud is network-acl-rule-add <prod-subnet-acl> allow outbound tcp 10.20.0.0/16 $D --destination-port-min 22 --destination-port-max 22 --name allow-tgw-ssh-out-$D --before-rule-id <deny-all-out-id> --vpc vpct-prod
  ibmcloud is network-acl-rule-add <prod-subnet-acl> allow inbound tcp $D 10.20.0.0/16 --source-port-min 22 --source-port-max 22 --name allow-tgw-ssh-replies-in-$D --before-rule-id <deny-all-in-id> --vpc vpct-prod
done
```

```text
$ ibmcloud is security-group-rule-add vpct-shared-svc-sg inbound tcp --port-min 22 --port-max 22 --remote 10.20.0.0/16 --name svc-ssh-from-prod --vpc vpct-shared
Name                   svc-ssh-from-prod
Remote                 10.20.0.0/16
$ nc -zv -w 3 $SHARED 22; nc -zv -w 3 $DEV 22   (on a vpct-prod server, before any network ACL change)
nc: connect to 10.40.0.12 port 22 (tcp) timed out: Operation now in progress
nc: connect to 10.30.0.4 port 22 (tcp) timed out: Operation now in progress
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow outbound tcp 10.20.0.0/16 10.30.0.0/16 --destination-port-min 22 --destination-port-max 22 --name allow-tgw-10-30-ssh-out --before-rule-id <deny-all-out-id> --vpc vpct-prod
Name                   allow-tgw-10-30-ssh-out
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow inbound tcp 10.30.0.0/16 10.20.0.0/16 --source-port-min 22 --source-port-max 22 --name allow-tgw-10-30-ssh-replies-in --before-rule-id <deny-all-in-id> --vpc vpct-prod
Name                   allow-tgw-10-30-ssh-replies-in
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow outbound tcp 10.20.0.0/16 10.40.0.0/16 --destination-port-min 22 --destination-port-max 22 --name allow-tgw-10-40-ssh-out --before-rule-id <deny-all-out-id> --vpc vpct-prod
Name                   allow-tgw-10-40-ssh-out
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow inbound tcp 10.40.0.0/16 10.20.0.0/16 --source-port-min 22 --source-port-max 22 --name allow-tgw-10-40-ssh-replies-in --before-rule-id <deny-all-in-id> --vpc vpct-prod
Name                   allow-tgw-10-40-ssh-replies-in
$ nc -zv -w 3 $SHARED 22; nc -zv -w 3 $DEV 22   (on a vpct-prod server, after the rules)
Connection to 10.40.0.12 22 port [tcp/ssh] succeeded!
Connection to 10.30.0.4 22 port [tcp/ssh] succeeded!
```
<!-- ev: out5 -->

Before the rules both connections time out. After them both succeed. (The rule names in the capture use a dash form of the prefix, because a name cannot hold a `/`.)

## Step 6: Read the route report

```sh
ibmcloud tg route-report-create <gateway-id>
ibmcloud tg route-reports <gateway-id>
```

```text
$ ibmcloud tg route-report-create $GW
Creating route report for gateway 00000177-0000-4000-8000-000000000177
OK

ReportID      0000017c-0000-4000-8000-00000000017c
Status        pending
Created       2026-10-31T13:07:22.613Z
Updated       2026-10-31T13:07:22.613Z
Connections
$ ibmcloud tg route-reports $GW
Listing route reports for gateway 00000177-0000-4000-8000-000000000177
OK

ReportID      0000017c-0000-4000-8000-00000000017c
Status        complete
Created       2026-10-31T13:07:22.613Z
Updated       2026-10-31T13:07:37.072Z
Connections
$ ibmcloud tg route-report $GW $REPORT_ID --output json | jq -r ".connections[] | .name as $n | .routes[] | [$n, .prefix, .status] | @tsv"
vpct-tgw-dev	10.30.0.0/18	
vpct-tgw-hub	10.10.0.0/18	
vpct-tgw-hub	10.10.64.0/18	
vpct-tgw-prod	10.20.0.0/18	
vpct-tgw-prod	10.20.128.0/18	
vpct-tgw-prod	10.20.64.0/18	
vpct-tgw-shared	10.40.0.0/18	
vpct-tgw-shared	10.40.64.0/18	
```
<!-- ev: out6 -->

`route-reports` lists the reports; `route-report <gateway-id> <report-id>` prints one. A report is `pending` for a few seconds, then `complete`. It lists the address prefixes of each VPC, not the whole `/16` of the address plan: `10.30.0.0/18` for dev, `10.10.0.0/18` and `10.10.64.0/18` for the hub, three for prod and two for shared. The `status` field of each route was empty.

## What this chapter does not join

`vpct-onprem` stays on the VPN only. IBM says a dynamic route-mode VPN gateway can join a gateway as a connection. Chapter 71's VPN is static. Series 8 puts the VPN with the hub.

## What can go wrong

- A connection stays pending. The VPC's resource group or the account differs, or the connection command prompted and was not answered.
- A path fails with the gateway attached. A security group, a network ACL, or a VPC route table takes priority. Check the ACL first.
- Two VPCs have overlapping prefixes. They are all separate in the address plan.

## Next steps

Chapter 74 adds a prefix filter. To remove the gateway and the dev VPC:

```sh
ibmcloud tg connection-delete <gateway-id> <connection-id> -f
ibmcloud tg gateway-delete <gateway-id> -f
```

Keep the hub and dev VPCs if you go on to chapter 74.

```text
$ ibmcloud tg connection-delete $GW <vpct-tgw-prod> -f
Connection 00000178-0000-4000-8000-000000000178 is deleted.
$ ibmcloud tg connection-delete $GW <vpct-tgw-dev> -f
Connection 00000179-0000-4000-8000-000000000179 is deleted.
$ ibmcloud tg connection-delete $GW <vpct-tgw-shared> -f
Connection 0000017a-0000-4000-8000-00000000017a is deleted.
$ ibmcloud tg connection-delete $GW <vpct-tgw-hub> -f
Connection 0000017b-0000-4000-8000-00000000017b is deleted.
(connections gone after 152s)
$ ibmcloud tg gateway-delete $GW -f
Gateway 00000177-0000-4000-8000-000000000177 is deleted.
```

Delete the connections first, then the gateway. The connections were gone about 150 seconds after the requests. Also delete the four network ACL rules from Step 5.

## Where these come from

- [Creating a transit gateway](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-ordering-transit-gateway): routing, locations, the plug-in and the command.
- [Quotas and service limits](https://cloud.ibm.com/docs/transit-gateway?topic=transit-gateway-service-limits): the limits (search result description only).
- Research note `research/2026-10-28-misleading-docs-networking.md`, section 6: the network types and the limits.
