# Spreading VPC servers across hosts with a placement group
<!-- evidence: executed -->
<!-- style: v1 -->

Create a host spread placement group, put two app servers in it, check where each server sits, and see which changes IBM does not allow afterwards.

This is chapter 33 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It starts where chapter 32 ends. It creates two app servers in `vpct-prod-app-z1`, which the later chapters on block storage and the load balancer reuse.

By the end you can do four things:

- Create a placement group with the host spread strategy.
- Create servers that belong to it.
- Check where each server sits.
- Say what a placement group cannot do.

![The VPC vpct-prod in region us-east. A new placement group, vpct-prod-app-pg, holds two new app servers in the app subnet of zone us-east-1 and keeps them on separate hosts.](images/33/placement-group-app-servers.drawio.svg)

[Download the diagram](images/33/placement-group-app-servers.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. The placement group `vpct-prod-app-pg` is created with the host spread strategy, so each server in it is on a separate host.
2. The server `vpct-prod-app-z1-01` is created in the subnet `vpct-prod-app-z1` and joins the group.
3. The server `vpct-prod-app-z1-02` is created in the same subnet and joins the group. Neither server has a floating IP.

## Terms used in this tutorial

- **Placement group**: a policy that controls which physical host a new server goes on, relative to the other servers in the group.
- **Host spread**: a strategy that puts each server of the group on a separate compute host. A group holds at most 12 servers.
- **Power spread**: a strategy that puts each server on hosts with separate power and network supplies. A group holds at most four servers.
- **Anti-affinity**: placing servers apart from each other, so one failure takes out only one of them.

## Before you begin

- Chapters 23 and 25 done: `vpct-prod-app-sg`, `vpct-lab-key` and the image name you used in chapter 25.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Placement group | `vpct-prod-app-pg` |
| First server | `vpct-prod-app-z1-01` |
| Second server | `vpct-prod-app-z1-02` |

Both servers go in the subnet `vpct-prod-app-z1`, use the security group `vpct-prod-app-sg` and have no floating IP. The app subnet has the public gateway from chapter 24.

## Other options

How to place servers:

| Option | When to pick it | Notes |
|---|---|---|
| Host spread (this chapter) | Servers must not share a host | Up to 12 servers. Provisioning fails if a free host cannot be found |
| Power spread | Servers must not share a power supply | Up to four servers |
| No placement group | Placement does not matter | IBM spreads servers across as many hosts as possible on a best-effort basis, with no guarantee |
| Dedicated host | You need the whole host (chapter 34) | A server in a placement group does not work with a dedicated host |

## Step 1: Create the placement group

```sh
ibmcloud is placement-group-create --strategy host_spread --name vpct-prod-app-pg --resource-group-name vpct-lab
```

```text
Creating placement group vpct-prod-app-pg in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-0000007e-0000-4000-8000-00000000007e
Name             vpct-prod-app-pg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::placement-group:r014-0000007e-0000-4000-8000-00000000007e
State            pending
Strategy         host_spread
Resource Group   vpct-lab
Created          2026-10-29T22:14:07+00:00
```
<!-- ev: pg-create -->

IBM says the strategy cannot be changed after creation. To change it, delete the group and create a new one.

## Step 2: Create the two servers

```sh
for n in 01 02; do
  ibmcloud is instance-create vpct-prod-app-z1-$n vpct-prod us-east-1 bx2-2x8 vpct-prod-app-z1 \
    --image <image-name> \
    --keys vpct-lab-key \
    --placement-group vpct-prod-app-pg \
    --boot-volume '{"name": "vpct-prod-app-z1-'$n'-boot", "volume": {"name": "vpct-prod-app-z1-'$n'-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:3", "chapter:33"]}}' \
    --pnac-name vpct-prod-app-z1-$n-nic0 \
    --pnac-vni-name vpct-prod-app-z1-$n-vni0 \
    --pnac-vni-ais false \
    --pnac-vni-ein true \
    --pnac-vni-auto-delete true \
    --pnac-vni-rip-name vpct-prod-app-z1-$n-ip0 \
    --pnac-vni-rip-auto-delete true \
    --pnac-vni-sgs vpct-prod-app-sg \
    --resource-group-name vpct-lab
done
```

```text
Creating instance vpct-prod-app-z1-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_0000007f-0000-4000-8000-00000000007f
Name                                  vpct-prod-app-z1-01
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_0000007f-0000-4000-8000-00000000007f
Status                                pending
Availability Class                    standard
Availability policy on host failure   restart
Availability policy on preemption     stop
Confidential Compute Mode             disabled
Enable Secure Boot                    false
Startable                             true
Profile                               bx2-2x8
Architecture                          amd64
vCPU Manufacturer                     intel
vCPUs                                 2
vCPU Burst Limit                      -
vCPU Percentage                       100
Memory(GiB)                           8
Bandwidth(Mbps)                       4000
Volume bandwidth(Mbps)                1000
Network bandwidth(Mbps)               3000
Lifecycle Reasons                     Code                   Message
                                      pending_registration   The registration for the instance is in progress.

Lifecycle State                       pending
Metadata service                      Enabled   Protocol   Response hop limit
                                      false     http       1

Image                                 ID                                          Name
                                      r014-00000047-0000-4000-8000-000000000047   ibm-ubuntu-26-04-1-minimal-amd64-2

Numa Count                            -
VPC                                   ID                                          Name
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-29T22:14:15+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-app-z1-01-nic0   0757-00000080-0000-4000-8000-000000000080   vpct-prod-app-z1   0757-00000081-0000-4000-8000-000000000081   -             0757-00000082-0000-4000-8000-000000000082   10.20.1.7

Boot volume                           ID   Name   Attachment ID                               Attachment name
                                      -    -      0757-00000083-0000-4000-8000-000000000083   vpct-prod-app-z1-01-boot

Placement                             ID                                          Name               Resource type
                                      r014-0000007e-0000-4000-8000-00000000007e   vpct-prod-app-pg   placement_group

Reservation Affinity Policy           disabled
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
...
Creating instance vpct-prod-app-z1-02 in resource group vpct-lab under account <redacted> as user <redacted>...

Placement                             ID                                          Name               Resource type
                                      r014-0000007e-0000-4000-8000-00000000007e   vpct-prod-app-pg   placement_group
```
<!-- ev: servers -->

If a server fails to provision because no separate host is free, IBM says the placement is not retried. Stop and start the server to try again.

## Step 3: Tag the servers

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:33"
tag() { ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$(ibmcloud is "$1" "$2" --output json | jq -r .crn)"; }
tag instance vpct-prod-app-z1-01
tag instance vpct-prod-app-z1-02
tag placement-group vpct-prod-app-pg
tag virtual-network-interface vpct-prod-app-z1-01-vni0
tag virtual-network-interface vpct-prod-app-z1-02-vni0
```

```text
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
```
<!-- ev: tags -->

## Step 4: Check where the servers sit

```sh
ibmcloud is placement-group vpct-prod-app-pg
ibmcloud is instance vpct-prod-app-z1-01 --output json | jq '{name, placement_target}'
ibmcloud is instance vpct-prod-app-z1-02 --output json | jq '{name, placement_target}'
```

```text
Getting placement group vpct-prod-app-pg under account <redacted> as user <redacted>...

ID               r014-0000007e-0000-4000-8000-00000000007e
Name             vpct-prod-app-pg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::placement-group:r014-0000007e-0000-4000-8000-00000000007e
State            stable
Strategy         host_spread
Resource Group   vpct-lab
Created          2026-10-29T22:14:07+00:00
{
  "name": "vpct-prod-app-z1-01",
  "placement_target": {
    "crn": "crn:v1:bluemix:public:is:us-east:a/<redacted>::placement-group:r014-0000007e-0000-4000-8000-00000000007e",
    "href": "https://us-east.iaas.cloud.ibm.com/v1/placement_groups/r014-0000007e-0000-4000-8000-00000000007e",
    "id": "r014-0000007e-0000-4000-8000-00000000007e",
    "name": "vpct-prod-app-pg",
    "resource_type": "placement_group"
  }
}
{
  "name": "vpct-prod-app-z1-02",
  "placement_target": {
    "crn": "crn:v1:bluemix:public:is:us-east:a/<redacted>::placement-group:r014-0000007e-0000-4000-8000-00000000007e",
    "href": "https://us-east.iaas.cloud.ibm.com/v1/placement_groups/r014-0000007e-0000-4000-8000-00000000007e",
    "id": "r014-0000007e-0000-4000-8000-00000000007e",
    "name": "vpct-prod-app-pg",
    "resource_type": "placement_group"
  }
}
```
<!-- ev: where -->

The placement group shows its strategy. Each server shows the placement group it belongs to.

IBM does not show the host a server is on. The guarantee is the strategy: the servers are on different hosts.

## Step 5: Try to change the group

```sh
ibmcloud is placement-group-delete vpct-prod-app-pg -f
```

```text
Deleting placement group vpct-prod-app-pg under account <redacted> as user <redacted>...
FAILED
Failed to delete placement group vpct-prod-app-pg.

FAILED
Error code: placement_group_in_use
Error message: placement group is referenced by one or more instances
Trace ID: 00000084-0000-4000-8000-000000000084
```
<!-- ev: delete-try -->

IBM says a group with servers cannot be deleted, and that a server cannot be moved out of a group. To remove a server from a group, delete the server.

## Next steps

To remove what this chapter built, delete both servers, then the placement group. Later chapters use the two servers; keep them until chapter 41 unless you want to rebuild them.

```sh
ibmcloud is instance-delete vpct-prod-app-z1-01 -f
ibmcloud is instance-delete vpct-prod-app-z1-02 -f
until [ -z "$(ibmcloud is instances --output json | jq -r '.[] | select(.name | startswith("vpct-prod-app-z1-0")) | .name')" ]; do sleep 10; done
ibmcloud is placement-group-delete vpct-prod-app-pg -f
```

The placement group cannot be deleted while a deleted server is still going: the delete fails with `placement_group_in_use`, so the loop waits until the servers are gone.

```text
Deleting instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-app-z1-01 has been accepted.
Deleting instance vpct-prod-app-z1-02 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-app-z1-02 has been accepted.
Deleting placement group vpct-prod-app-pg under account <redacted> as user <redacted>...
FAILED
Failed to delete placement group vpct-prod-app-pg.

FAILED
Error code: placement_group_in_use
Error message: placement group is referenced by one or more instances
Trace ID: 00000085-0000-4000-8000-000000000085

(after the servers were gone)
Deleting placement group vpct-prod-app-pg under account <redacted> as user <redacted>...
OK
Placement group vpct-prod-app-pg is deleted.
--- leftover volumes and interfaces naming vpct-prod-app-z1
(none)
```
<!-- ev: teardown -->

Next is chapter 34, dedicated hosts.

## Where these come from

- [About placement groups](https://cloud.ibm.com/docs/vpc?topic=vpc-about-placement-groups-for-vpc): strategies, limits, restrictions, behaviour on resize.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `placement-group-create` and the `--placement-group` option of `instance-create`.
