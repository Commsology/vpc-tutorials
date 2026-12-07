# Moving users to the recovery region with DNS and a balancer
<!-- evidence: executed -->
<!-- style: v1 -->

Put a network load balancer in front of the recovery app server, point the private DNS name at it, and check that a client in each region reaches it.

This is chapter 93 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 9, End to end. It starts after chapter 92. The recovery servers run. Users and other servers still reach `app.vpct.internal`, which points at the us-east load balancer. This chapter moves that name.

By the end you can do six things:

- Create a network load balancer in `vpct-dr-prod`.
- Permit the recovery VPCs on the private zone.
- Change the record `app.vpct.internal` to the recovery balancer.
- Read the change from a client in each region.
- Say how long a client keeps the old answer.
- Say why public names are not changed in this lab.

![Two regions with a network load balancer each. The private DNS record app.vpct.internal pointed at the us-east balancer and now points at the new balancer in us-south. A client in each region resolves the name.](images/93/moving-the-dns-name.drawio.svg)

[Download the diagram](images/93/moving-the-dns-name.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate at the end of this chapter. The VPCs and the recovery server were built in earlier chapters; bold labels are created or changed here.

1. The recovery balancer `vpct-dr-prod-app-nlb`, with the pool `vpct-dr-prod-app-pool` on TCP 8080 and the recovery server as its member.
2. The east balancer `vpct-prod-app-nlb`, built the same way, is where the record pointed first (dashed arrow).
3. The record `app.vpct.internal` in the private zone `vpct.internal`, with a TTL of 60, is changed to the recovery balancer (solid arrow). The zone permits `vpct-prod`, `vpct-dr-prod` and `vpct-dr-hub`.

## Terms used in this tutorial

- **Cutover**: the change that sends users to the recovery region.
- **Time to live (TTL)**: how long a client may keep a DNS answer. A record's TTL decides how long clients keep going to the old place.
- **Private zone**: a DNS zone that only permitted VPCs can resolve (chapter 54).
- **Recovery balancer**: the load balancer in front of the recovered servers.

## Before you begin

- Chapters 54 and 92 done: the zone `vpct.internal` and the recovery app server. The east balancer and the `app` record are made in this chapter's steps, because the estate module does not build them.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-south -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Load balancer | `vpct-dr-prod-app-nlb`, private network |
| Pool and listener | `vpct-dr-prod-app-pool`, TCP 8080 |
| Record | `app.vpct.internal` changed to the recovery balancer's address |

## What the lab can and cannot move

- The lab has a private DNS zone and no public domain. IBM's Cloud Internet Services and its global load balancer handle public names. Chapter 57 compares them; the lab does not build them.
- A private zone resolves only from permitted networks. The recovery VPCs must be added.
- An address of the recovery balancer is in the recovery VPC. A client in us-east reaches it only through the Transit Gateways and firewalls (chapter 91).
- The load balancer for a public service in the recovery region would give users a different address; with a domain, the record would point to it.

## Other options

How to move users:

| Option | When to pick it | Notes |
|---|---|---|
| Change a DNS record (this chapter) | Names under your control | Clients keep the old answer for the TTL |
| Global load balancer in front of both regions | Automatic failover | Cloud Internet Services or DNS Services; chapter 57 |
| Anycast or provider routing | Very short cutover | Not available in the lab |

## Step 1: Create the load balancer

```sh
ibmcloud is load-balancer-create vpct-dr-prod-app-nlb private --subnet vpct-dr-prod-app-z1 --vpc vpct-dr-prod --family network --sg <dr-nlb-sg-id> --resource-group-name vpct-lab
ibmcloud is load-balancer-pool-create vpct-dr-prod-app-pool vpct-dr-prod-app-nlb round_robin tcp 5 2 2 tcp --health-monitor-port 8080
ibmcloud is load-balancer-pool-member-create vpct-dr-prod-app-nlb vpct-dr-prod-app-pool 8080 vpct-dr-prod-app-z1-01 --target-type instance
ibmcloud is load-balancer-listener-create vpct-dr-prod-app-nlb --protocol tcp --port 8080 --default-pool <pool-id>
```

A network balancer takes an instance as a pool member, not an address. Each change needs the balancer to be `active` first, so wait between the pool, the member and the listener. The listener takes the pool's ID, not its name. The balancer's security group allows TCP 8080 in from `10.0.0.0/8`, and so does the app server's. A network balancer keeps the client's address, so the app server sees the client, not the balancer.

Build the east balancer `vpct-prod-app-nlb` the same way in `vpct-prod`, with the east app server as its member, and create the record that points at it:

```sh
ibmcloud dns resource-record-create $ZONE --type A --name app --ipv4 <east-balancer-address> --ttl 60
```

```text
$ ibmcloud is load-balancer-create vpct-dr-prod-app-nlb private --subnet vpct-dr-prod-app-z1 --vpc vpct-dr-prod --family network --sg <dr-nlb-sg-id> --resource-group-name vpct-lab
(10:37:50)  provisioning_status create_pending
(10:45:16)  provisioning_status active     private address 10.120.1.7
$ ibmcloud is load-balancer-pool-create vpct-dr-prod-app-pool vpct-dr-prod-app-nlb round_robin tcp 5 2 2 tcp --health-monitor-port 8080
Name  vpct-dr-prod-app-pool
$ ibmcloud is load-balancer-pool-member-create vpct-dr-prod-app-nlb vpct-dr-prod-app-pool 8080 vpct-dr-prod-app-z1-01 --target-type instance
Port 8080   Target 10.120.1.5
$ ibmcloud is load-balancer-listener-create vpct-dr-prod-app-nlb --protocol tcp --port 8080 --default-pool <pool-id>
Ports 8080   Default pool <pool-id>
$ ibmcloud is load-balancer-pool-members vpct-dr-prod-app-nlb <pool-id>
10.120.1.5 ok
(the east balancer vpct-prod-app-nlb, built the same way: 10.20.1.8, member 10.20.1.5 ok, active 10:44:26)
```
<!-- ev: s1 -->

## Step 2: Permit the recovery VPCs

```sh
ibmcloud dns instance-target vpct-dns
ZONE=$(ibmcloud dns zones --output json | jq -r '.[0].id')
for V in vpct-prod vpct-dr-prod vpct-dr-hub; do
  ibmcloud dns permitted-network-add $ZONE --vpc-crn $(ibmcloud is vpc $V --output json | jq -r .crn)
done
```

```text
$ ibmcloud dns permitted-network-add <zone-id> --vpc-crn <vpct-prod-crn>       State ACTIVE
$ ibmcloud dns permitted-network-add <zone-id> --vpc-crn <vpct-dr-prod-crn>    State ACTIVE
$ ibmcloud dns permitted-network-add <zone-id> --vpc-crn <vpct-dr-hub-crn>     State ACTIVE
(the commands ran with the DNS Services instance targeted: ibmcloud dns instance-target vpct-dns)
```
<!-- ev: s2 -->

The DNS Services instance is global, so the same commands work with either region targeted.

## Step 3: Read the TTL and change the record

```sh
ibmcloud dns resource-records $ZONE --output json | jq '.[] | select(.name=="app.vpct.internal") | {id, rdata, ttl}'
VIP=$(ibmcloud is load-balancer vpct-dr-prod-app-nlb --vpc vpct-dr-prod --output json | jq -r '.private_ips[0].address')
ibmcloud dns resource-record-update $ZONE <record-id> --name app --ipv4 $VIP --ttl 60
```

```text
$ ibmcloud dns resource-record-create <zone-id> --type A --name app --ipv4 10.20.1.8 --ttl 60
ID    A:<record-id>
Name  app.vpct.internal
TTL   60
$ ibmcloud dns resource-record-update <zone-id> A:<record-id> --name app --ipv4 10.120.1.7 --ttl 60     (10:54:44)
Name  app.vpct.internal
TTL   60
(the update needs --name and --ipv4; with --ipv4 alone it fails: "Resource record name can not be empty.")
```
<!-- ev: s3 -->

The update needs `--name` as well as `--ipv4`. With `--ipv4` alone it fails.

## Step 4: Read the answer from each region

```sh
ssh -J <bastion> ubuntu@<primary-client> 'getent hosts app.vpct.internal; curl -s http://app.vpct.internal:8080'
ssh -J <bastion>,<prod-app-server> ubuntu@<dr-client> 'getent hosts app.vpct.internal; curl -s http://app.vpct.internal:8080'
```

```text
Before the change, from the prod web server (us-east) and the recovery test server (us-south):
  east client   10.20.1.8   curl: app served from us-east   (10:54:08)
  dr client     10.20.1.8   curl: app served from us-east   (10:54:13)
Change at 10:54:44. Polled every 5 seconds from 10:55:02:
  east client   10:55:02 10.20.1.8   10:55:07 10.20.1.8   10:55:12 10.120.1.7
  dr client     10:55:21 10.120.1.7  curl: app served from us-south
From the prod app server (us-east): curl http://app.vpct.internal:8080 -> app served from us-south
From the prod web server (us-east): curl http://10.120.1.7:8080 -> timed out (8 s)
```
<!-- ev: s4 -->

Both clients use the DNS Services resolvers. The change was made at 10:54:44 with a TTL of 60. Both clients still had the old address 18 seconds later, and both had the new one within 37 seconds. A client keeps the old answer for part of the TTL, at most 60 seconds here.

The prod app server reached the recovery balancer. The prod web server did not: its request to `10.120.1.7:8080` timed out, although it resolved the name. The web subnet's ACL allows outbound traffic only to `10.20.0.0/16`, and the app subnet's ACL got the rule for the other range in chapter 91. A client in the web tier needs the same rule before the cutover helps it.

## What can go wrong

- A client keeps the old address for the TTL.
- A client in us-east cannot reach the recovery balancer. The routes of chapter 91 are missing, a firewall policy blocks, or the client subnet's ACL allows only the local VPC. The web tier's ACL did.
- The recovery VPCs are not permitted on the zone and resolve nothing.

## Next steps

Chapter 94 returns prod to us-east.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the load balancer commands.
- Chapter 54 of this series: the private zone.
