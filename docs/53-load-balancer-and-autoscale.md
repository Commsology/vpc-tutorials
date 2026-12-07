# Attaching an instance group to a load balancer pool
<!-- evidence: executed -->
<!-- style: v1 -->

Empty the web pool of chapter 50, create an instance group that fills it, and watch the group replace a deleted server and add the replacement to the pool.

This is chapter 53 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 5, Load balancing and DNS. It starts where chapter 52 ends. It joins chapter 37's instance group and chapter 50's load balancer: the group manages the pool, so no one adds or removes pool members by hand.

By the end you can do five things:

- Make a template and a group whose servers answer on the pool's port.
- Attach the group to an empty load balancer pool, which makes the pool managed.
- Read the pool as the group adds members.
- Delete a member and watch the group replace it.
- Say what changes about a pool that a group manages.

![The VPC vpct-prod in us-east. The instance group vpct-prod-web-ig, built from the template vpct-prod-web-tpl-v2, fills the pool of the load balancer vpct-prod-web-alb with two members in the web subnets vpct-prod-web-z1 and vpct-prod-web-z2. The load balancer sends requests to both members, and the group creates them. Numbered 1 and 2: the instance group, then its two members.](images/53/instance-group-and-pool.drawio.svg)

[Download the diagram](images/53/instance-group-and-pool.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of Step 5, before the group replaces a member. Grey labels were built in earlier chapters; bold labels are created here.

1. The template `vpct-prod-web-tpl-v2`, the instance group `vpct-prod-web-ig` and its manager `vpct-prod-web-ig-mgr` are created. The group is attached to the pool `vpct-prod-web-pool`, which becomes a managed pool.
2. The group creates two members, here `vpct-prod-web-ig-z1-01` and `vpct-prod-web-ig-z2-01`, the names they get in Step 4, in the web subnets `vpct-prod-web-z1` and `vpct-prod-web-z2`. They are the only members of the pool.

## Terms used in this tutorial

- **Managed pool**: a load balancer pool that an instance group is attached to. You can no longer add, delete or update its members. You can still update the pool.
- **Application port**: the port on each group member to which the pool sends traffic.

## Before you begin

- Chapters 37 and 50 done, or at least the files and objects they need: the load balancer `vpct-prod-web-alb` with its pool `vpct-prod-web-pool` and listener on port 80, the image name, `vpct-prod-web-sg` and `vpct-lab-key`.
- The file `web-host-userdata.yaml` from chapter 50.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Template | `vpct-prod-web-tpl-v2` |
| Instance group | `vpct-prod-web-ig` |
| Manager | `vpct-prod-web-ig-mgr` |

## How IBM describes the pairing

IBM says that with a group attached, members are added to and removed from the pool based on the health checks and the group's policies. When the health check fails, the group adds a member to replace the bad one. A utilization policy adds or removes members as load changes. A pool holds at most 50 members, and a group cannot be set larger.

## Other options

How the pool gets its members:

| Option | When to pick it | Notes |
|---|---|---|
| An instance group (this chapter) | Members come and go with load or failure | The pool becomes managed |
| Members added by hand (chapter 50) | A fixed set of servers | You add and remove them yourself |

## Step 1: Empty the pool

IBM says to attach a group to a regular pool with no members. Remove the two members from chapter 50:

```sh
for m in $(ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod --output json | jq -r '.[].id'); do
  ibmcloud is load-balancer-pool-member-delete vpct-prod-web-alb vpct-prod-web-pool $m --vpc vpct-prod -f
  until [ "$(ibmcloud is load-balancer vpct-prod-web-alb --vpc vpct-prod --output json | jq -r .provisioning_status)" = active ]; do sleep 5; done
done
ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod
```

```text
Deleting member r014-000000ef-0000-4000-8000-0000000000ef from pool vpct-prod-web-pool under account <redacted> as user <redacted>...
OK
Deletion request for member r014-000000ef-0000-4000-8000-0000000000ef has been accepted.
Deleting member r014-000000f0-0000-4000-8000-0000000000f0 from pool vpct-prod-web-pool under account <redacted> as user <redacted>...
OK
Deletion request for member r014-000000f0-0000-4000-8000-0000000000f0 has been accepted.
Listing members of load balancer pool vpct-prod-web-pool under account <redacted> as user <redacted>...
No members were found.
```
<!-- ev: empty -->

A load balancer takes one change at a time. While one delete is going, the next fails with `load_balancer_update_conflict`, so the loop waits for `active` after each. The two web servers from chapter 50 can stay running or be deleted. They are no longer in the pool.

## Step 2: Create the template

```sh
ibmcloud is instance-template-create vpct-prod-web-tpl-v2 vpct-prod us-east-1 bx2-2x8 vpct-prod-web-z1 \
  --image <image-name> --keys vpct-lab-key --user-data @web-host-userdata.yaml \
  --boot-volume '{"name": "vpct-prod-web-tpl2-boot", "volume": {"name": "vpct-prod-web-tpl2-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:5", "chapter:53"]}}' \
  --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true --pnac-vni-sgs vpct-prod-web-sg \
  --resource-group-name vpct-lab
```

```text
Creating instance template vpct-prod-web-tpl-v2 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                            0757-00000100-0000-4000-8000-000000000100
Name                          vpct-prod-web-tpl-v2
CRN                           crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance-template:0757-00000100-0000-4000-8000-000000000100
Resource group                vpct-lab
Image                         r014-00000047-0000-4000-8000-000000000047
Confidential Compute Mode     -
Enable Secure Boot            -
VPC                           r014-0000006d-0000-4000-8000-00000000006d
Zone                          us-east-1
Profile                       bx2-2x8
Volume bandwidth(Mbps)        -
Keys                          Key IDs
                              r014-00000101-0000-4000-8000-000000000101

Boot volume                   Name                          Capacity   Profile           IOPS   Attachment name           Auto delete   Tags                                                  Allowed Use API Version   Allowed Use Bare Metal Server   Allowed Use Instance
                              vpct-prod-web-tpl2-boot-vol   100        general-purpose   -      vpct-prod-web-tpl2-boot   true          chapter:53,owner:<your-user-name>,project:vpc-tutorials,series:5   -                         -                               -

Primary Network Attachment    Name                                 Subnet ID                                   VNI   Reserved IP Address   Reserved IP ID   Reserved IP Name   Reserved IP Auto Delete
                              powdering-rectified-deep-patronage   0757-0000006f-0000-4000-8000-00000000006f   -     -                     -                -                  -

Placement                     -
Reservation Affinity Policy   -
Reservation Affinity Pool     -
Created                       2026-10-30T14:19:26+00:00
Volume bandwidth qos mode     -
```
<!-- ev: template -->

## Step 3: Create the group attached to the pool

```sh
SUBNETS=$(for z in 1 2 3; do ibmcloud is subnet vpct-prod-web-z$z --vpc vpct-prod --output json | jq -r .id; done | paste -sd, -)
ibmcloud is instance-group-create vpct-prod-web-ig --instance-template vpct-prod-web-tpl-v2 --subnets $SUBNETS --membership-count 2 \
  --lb vpct-prod-web-alb --lb-pool vpct-prod-web-pool --application-port 80 --vpc vpct-prod --resource-group-name vpct-lab
ibmcloud is instance-group vpct-prod-web-ig
```

```text
Creating instance group vpct-prod-web-ig in resource group vpct-lab under account <redacted> as user <redacted>...

ID                            r014-00000102-0000-4000-8000-000000000102
Name                          vpct-prod-web-ig
Status                        scaling
Instances(Membership count)   2
Instance template             0757-00000100-0000-4000-8000-000000000100
Load balancer pool            ID                                          Name                 Load balancer ID                            Members application port
                              r014-000000ee-0000-4000-8000-0000000000ee   vpct-prod-web-pool   r014-000000ed-0000-4000-8000-0000000000ed   80

VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Subnets                       ID                                          Name
                              0757-0000006f-0000-4000-8000-00000000006f   vpct-prod-web-z1
                              0767-00000096-0000-4000-8000-000000000096   vpct-prod-web-z2
                              0777-00000097-0000-4000-8000-000000000097   vpct-prod-web-z3

Resource group                ID                                 Name
                              0123456789abcdef0123456789abcdef   vpct-lab

Created at                    2026-10-30T14:21:49+00:00
Updated at                    2026-10-30T14:21:43+00:00
Getting instance group vpct-prod-web-ig under account <redacted> as user <redacted>...

ID                            r014-00000102-0000-4000-8000-000000000102
Name                          vpct-prod-web-ig
Status                        scaling
Instances(Membership count)   2
Instance template             0757-00000100-0000-4000-8000-000000000100
Load balancer pool            ID                                          Name                 Load balancer ID                            Members application port
                              r014-000000ee-0000-4000-8000-0000000000ee   vpct-prod-web-pool   r014-000000ed-0000-4000-8000-0000000000ed   80

VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Subnets                       ID                                          Name
                              0757-0000006f-0000-4000-8000-00000000006f   vpct-prod-web-z1
                              0767-00000096-0000-4000-8000-000000000096   vpct-prod-web-z2
                              0777-00000097-0000-4000-8000-000000000097   vpct-prod-web-z3

Resource group                ID                                 Name
                              0123456789abcdef0123456789abcdef   vpct-lab

Created at                    2026-10-30T14:21:49+00:00
Updated at                    2026-10-30T14:21:43+00:00
```
<!-- ev: group -->

Add a manager and a CPU policy as in chapter 37 if you want the group to scale:

```sh
ibmcloud is instance-group-manager-create vpct-prod-web-ig --manager-type autoscale --name vpct-prod-web-ig-mgr --min-members 2 --max-members 3
ibmcloud is instance-group-manager-policy-create vpct-prod-web-ig vpct-prod-web-ig-mgr --metric-type cpu --metric-value 50 --name vpct-prod-web-ig-cpu50
```

## Step 4: Give the members names of your own

The group names each member's server, boot volume, network attachment, virtual network interface and reserved IP itself, with words IBM makes up, and the membership too. The boot volume carries none of the tags that the template sets. A running member lets you rename every part and tag the server and the volume. This loop renames the parts of each member after its zone:

```sh
for MEM in $(ibmcloud is instance-group-memberships vpct-prod-web-ig --output json | jq -r '.[].id'); do
  INST=$(ibmcloud is instance-group-membership vpct-prod-web-ig $MEM --output json | jq -r .instance.name)
  J=$(ibmcloud is instance $INST --output json)
  P=vpct-prod-web-ig-$(echo "$J" | jq -r '.zone.name | sub("us-east-"; "z")')
  ibmcloud is instance-update $INST --name $P-01
  ibmcloud is volume-update $(echo "$J" | jq -r .boot_volume_attachment.volume.id) --name $P-01-boot-vol
  ibmcloud is instance-volume-attachment-update $P-01 $(echo "$J" | jq -r .boot_volume_attachment.id) --name $P-01-boot
  ibmcloud is instance-network-attachment-update $P-01 $(echo "$J" | jq -r .primary_network_attachment.id) --name $P-01-nic0
  ibmcloud is virtual-network-interface-update $(echo "$J" | jq -r .primary_network_attachment.virtual_network_interface.id) --name $P-01-vni0
  ibmcloud is subnet-reserved-ip-update $(echo "$J" | jq -r .primary_network_attachment.subnet.name) $(echo "$J" | jq -r .primary_network_attachment.primary_ip.id) --name $P-01-ip0
  ibmcloud is instance-group-membership-update vpct-prod-web-ig $MEM --name $P-01-member
  for CRN in $(ibmcloud is instance $P-01 --output json | jq -r .crn) $(ibmcloud is volume $P-01-boot-vol --output json | jq -r .crn); do
    ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:53" --resource-id "$CRN"
  done
done
```

```text
# member 00000103-0000-4000-8000-000000000103 instance vpct-prod-web-ig-f4rz46ix1b-tdvrf -> vpct-prod-web-ig-z2-01
$ ibmcloud is instance-update vpct-prod-web-ig-f4rz46ix1b-tdvrf --name vpct-prod-web-ig-z2-01
Name                                  vpct-prod-web-ig-z2-01
Lifecycle Reasons                     Code   Message
$ ibmcloud is volume-update <boot volume> --name vpct-prod-web-ig-z2-01-boot-vol
Name                                   vpct-prod-web-ig-z2-01-boot-vol
$ ibmcloud is instance-volume-attachment-update vpct-prod-web-ig-z2-01 <boot attachment> --name vpct-prod-web-ig-z2-01-boot
Name              vpct-prod-web-ig-z2-01-boot
$ ibmcloud is instance-network-attachment-update vpct-prod-web-ig-z2-01 <attachment> --name vpct-prod-web-ig-z2-01-nic0
Name                        vpct-prod-web-ig-z2-01-nic0
$ ibmcloud is virtual-network-interface-update <vni> --name vpct-prod-web-ig-z2-01-vni0
Name                            vpct-prod-web-ig-z2-01-vni0
$ ibmcloud is subnet-reserved-ip-update vpct-prod-web-z2 <reserved ip> --name vpct-prod-web-ig-z2-01-ip0
Name              vpct-prod-web-ig-z2-01-ip0
$ ibmcloud is instance-group-membership-update vpct-prod-web-ig 00000103-0000-4000-8000-000000000103 --name vpct-prod-web-ig-z2-01-member
Name                                   vpct-prod-web-ig-z2-01-member
$ ibmcloud resource tag-attach ... (server and boot volume)
The tags were attached
The tags were attached
```
<!-- ev: rename1 -->

The pages the servers serve show the host name the server had at its first boot, which is the generated name. A rename does not change it.

## Step 5: Read the pool

```sh
ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod
LB=$(ibmcloud is load-balancer vpct-prod-web-alb --vpc vpct-prod --output json | jq -r .hostname)
for i in $(seq 1 6); do curl -s -m 5 http://$LB/; done
```

```text
$ ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod
Listing members of load balancer pool vpct-prod-web-pool under account <redacted> as user <redacted>...
ID                                          Port   Target       Weight   Health   Created                     Provision status
r014-00000104-0000-4000-8000-000000000104   80     10.20.0.19   50       ok       2026-10-30T14:23:38+00:00   create_pending
r014-00000105-0000-4000-8000-000000000105   80     10.20.64.8   50       ok       2026-10-30T14:23:38+00:00   create_pending
$ for i in $(seq 1 6); do curl -s -m 5 http://$LB/; done
vpct-prod-web-ig-642ntvz7g0-alq1r
vpct-prod-web-ig-642ntvz7g0-alq1r
vpct-prod-web-ig-f4rz46ix1b-tdvrf
vpct-prod-web-ig-642ntvz7g0-alq1r
vpct-prod-web-ig-f4rz46ix1b-tdvrf
vpct-prod-web-ig-642ntvz7g0-alq1r
```
<!-- ev: pool -->

The members are the group's two servers. Try to remove one by hand:

```sh
ibmcloud is load-balancer-pool-member-delete vpct-prod-web-alb vpct-prod-web-pool <member-id> --vpc vpct-prod -f
```

```text
$ ibmcloud is load-balancer-pool-member-delete vpct-prod-web-alb vpct-prod-web-pool <member-id> --vpc vpct-prod -f
Deleting member r014-00000105-0000-4000-8000-000000000105 from pool vpct-prod-web-pool
FAILED
Failed to delete member r014-00000105-0000-4000-8000-000000000105.

FAILED
Error code: member_managed_pool_create_conflict
Error message: Member can not be created. Pool is managed by instance group 'r014-00000102-0000-4000-8000-000000000102'.
Trace ID: 00000106-0000-4000-8000-000000000106

ID                                          Port   Target       Weight   Health   Created                     Provision status
r014-00000105-0000-4000-8000-000000000105   80     10.20.64.8   50       ok       2026-10-30T14:23:38+00:00   active
r014-00000104-0000-4000-8000-000000000104   80     10.20.0.19   50       ok       2026-10-30T14:23:38+00:00   active
```
<!-- ev: managed -->

The error is `member_managed_pool_create_conflict`. While the load balancer is still changing, the same command fails with `load_balancer_update_conflict` instead; wait for `Provisioning status` `active` and run it again.

## Step 6: Replace a member

A server that belongs to a group cannot be deleted by itself: `instance-delete` fails with `instance_in_use` ("instance attached to instance group"). Delete the member's membership instead. The membership deletes its server, and the group builds a replacement:

```sh
ibmcloud is instance-group-memberships vpct-prod-web-ig
ibmcloud is instance-group-membership-delete vpct-prod-web-ig <membership-id> -f
ibmcloud is instance-group-memberships vpct-prod-web-ig
ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod
```

```text
$ ibmcloud is instance-group-membership-delete vpct-prod-web-ig <membership-id> -f
Deleting instance group membership 00000107-0000-4000-8000-000000000107
OK
Instance group membership 00000107-0000-4000-8000-000000000107 is deleted.
$ ibmcloud is instance-group-memberships vpct-prod-web-ig   (right after)
Listing memberships of instance group vpct-prod-web-ig under account <redacted> as user <redacted>...
ID                                     Name                            Status    Instance name            Delete instance on membership delete   Pool member
00000103-0000-4000-8000-000000000103   vpct-prod-web-ig-z2-01-member   healthy   vpct-prod-web-ig-z2-01   true                                   r014-00000105-0000-4000-8000-000000000105
00000107-0000-4000-8000-000000000107   vpct-prod-web-ig-z1-01-member   healthy   vpct-prod-web-ig-z1-01   true                                   r014-00000104-0000-4000-8000-000000000104
$ ibmcloud is instance-group-memberships vpct-prod-web-ig   (replacement healthy)
Listing memberships of instance group vpct-prod-web-ig under account <redacted> as user <redacted>...
ID                                     Name                               Status    Instance name                       Delete instance on membership delete   Pool member
00000108-0000-4000-8000-000000000108   preview-unmade-fanciness-overall   healthy   vpct-prod-web-ig-aatdv5cyng-3jz3k   true                                   -
00000103-0000-4000-8000-000000000103   vpct-prod-web-ig-z2-01-member      healthy   vpct-prod-web-ig-z2-01              true                                   r014-00000105-0000-4000-8000-000000000105
$ ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod
Listing members of load balancer pool vpct-prod-web-pool under account <redacted> as user <redacted>...
ID                                          Port   Target       Weight   Health    Created                     Provision status
r014-00000105-0000-4000-8000-000000000105   80     10.20.64.8   50       ok        2026-10-30T14:23:38+00:00   active
r014-00000104-0000-4000-8000-000000000104   80     10.20.0.19   50       faulted   2026-10-30T14:23:38+00:00   active
```
<!-- ev: replace -->

The group creates a new server from the template and adds it to the pool. The replacement comes back with generated names for the server, boot volume, network attachment, virtual network interface, reserved IP and membership, and its boot volume has no tags. Run the loop of Step 4 again after a replacement. For a short time the pool lists the replaced server's address as `faulted`.

## Next steps

To remove what this chapter built, delete the group, which deletes its servers and their pool members, then the template. The group delete needs the load balancer to be `active`: while the load balancer is changing it fails with `conflict_field`. The template delete fails with `conflict_field` until the group is gone.

```sh
ibmcloud is instance-group-delete vpct-prod-web-ig -f
ibmcloud is instance-template-delete vpct-prod-web-tpl-v2 -f
```

```text
$ ibmcloud is instance-group-delete vpct-prod-web-ig -f
Deleting instance group vpct-prod-web-ig
OK
Instance group vpct-prod-web-ig is deleted.
$ ibmcloud is instance-template-delete vpct-prod-web-tpl-v2 -f
Deleting instance template vpct-prod-web-tpl-v2
OK
Instance template vpct-prod-web-tpl-v2 is deleted.
$ ibmcloud is instance-groups
No instance group is found
```
<!-- ev: teardown -->

Keep the load balancer for chapter 54 if it uses it. Next is chapter 54, DNS Services.

## Where these come from

- [Integrating an application load balancer with instance groups](https://cloud.ibm.com/docs/vpc?topic=vpc-lbaas-integration-with-instance-groups): managed pools, the empty-pool rule, replacement, the 50-member limit.
- [Creating an instance group for auto scaling](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-auto-scale-instance-group): templates, groups, scaling policies.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `instance-group-create --lb --lb-pool --application-port`.
