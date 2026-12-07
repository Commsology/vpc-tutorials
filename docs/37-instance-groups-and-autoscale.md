# Scaling the web tier with an IBM VPC instance group
<!-- evidence: executed -->
<!-- style: v1 -->

Create an instance group from a template, add a CPU scaling policy, and watch the group add servers when the load is high.

This is chapter 37 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It starts where chapter 36 ends. The group uses a second template whose user data keeps the CPU busy, so the group scales out without a load generator on your side.

By the end you can do five things:

- Create an instance group across the three web subnets.
- Add an autoscale manager and a CPU policy.
- Read the group's members and the manager's decisions.
- Say how the group decides how many servers to run.
- Delete a group and its servers.

![The VPC vpct-prod in region us-east with a web subnet in each of three zones. A new instance group, vpct-prod-web-ig, builds servers in those subnets from a template. A new autoscale manager adds and removes servers by CPU load.](images/37/instance-group-autoscale.drawio.svg)

[Download the diagram](images/37/instance-group-autoscale.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. The template `vpct-prod-web-tpl-load` is created. Its user data keeps the CPU busy.
2. The instance group `vpct-prod-web-ig` is created from the template `vpct-prod-web-tpl-v1` over the subnets `vpct-prod-web-z1`, `vpct-prod-web-z2` and `vpct-prod-web-z3`. Step 4 switches it to the template `vpct-prod-web-tpl-load`.
3. The manager `vpct-prod-web-ig-mgr` keeps between 1 and 3 servers, with the policy `vpct-prod-web-ig-cpu50`, which targets an average CPU of 50%.
4. The group adds and removes servers. It picks the subnet for each new one at random, and the picture shows the case of three servers, one in each zone.

## Terms used in this tutorial

- **Instance group**: a set of servers made from one template, kept at a size you set or that scales with load.
- **Instance group manager**: the part of a group that applies scaling policies. A group managed by `autoscale` changes its own size.
- **Scaling policy**: a target for one metric, such as average CPU of 50%.
- **Aggregation window**: the time in seconds over which the manager averages each server's metric.
- **Cooldown**: the time in seconds the manager waits after scaling before it scales again.

## Before you begin

- Chapter 36 done: `vpct-prod-web-tpl-v1` exists.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Template with a load generator | `vpct-prod-web-tpl-load` |
| Instance group | `vpct-prod-web-ig` |
| Manager | `vpct-prod-web-ig-mgr` |

The group has a minimum of one server and a maximum of three, spread over `vpct-prod-web-z1`, `vpct-prod-web-z2` and `vpct-prod-web-z3`.

## How the group decides its size

Each aggregation window, the manager adds up the average CPU of every server and divides the sum by the target. IBM's example: four servers at 80%, 70%, 65% and 85% make 300%. With a target of 70% the result is 4.29, rounded up to 5, so the group adds one server. When it scales up, the group picks a subnet at random from its list. When it scales down, it removes the oldest server first. A server that fails is replaced.

## Other options

How to run a tier of web servers:

| Option | When to pick it | Notes |
|---|---|---|
| Autoscale group with a CPU policy (this chapter) | Load changes | The group changes its size between a minimum and a maximum |
| Static group | A fixed number of servers | Set `--membership-count`, no manager |
| Scheduled scaling | Load follows the clock | IBM supports scheduled actions that add or remove capacity |
| Servers made by hand (chapters 25 to 36) | One or two servers | No automatic repair |

## Step 1: Create the load template

The load template is the web template with user data that burns CPU. Save this as `load-userdata.yaml`:

```yaml
#cloud-config
runcmd:
  - [ sh, -c, "nohup sh -c 'yes > /dev/null' >/dev/null 2>&1 &" ]
```

Create the template:

```sh
ibmcloud is instance-template-create vpct-prod-web-tpl-load vpct-prod us-east-1 bx2-2x8 vpct-prod-web-z1 \
  --image vpct-prod-web-image-v2 \
  --keys vpct-lab-key \
  --user-data @load-userdata.yaml \
  --boot-volume '{"name": "vpct-prod-web-load-boot", "volume": {"name": "vpct-prod-web-load-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:3", "chapter:37"]}}' \
  --pnac-name vpct-prod-web-load-nic0 \
  --pnac-vni-name vpct-prod-web-load-vni0 \
  --pnac-vni-rip-name vpct-prod-web-load-ip0 \
  --pnac-vni-ais false \
  --pnac-vni-ein true \
  --pnac-vni-auto-delete true \
  --pnac-vni-sgs vpct-prod-web-sg \
  --resource-group-name vpct-lab
```

```text
Creating instance template vpct-prod-web-tpl-load in resource group vpct-lab under account <redacted> as user <redacted>...

ID                            0757-00000094-0000-4000-8000-000000000094
Name                          vpct-prod-web-tpl-load
CRN                           crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance-template:0757-00000094-0000-4000-8000-000000000094
Resource group                vpct-lab
Image                         r014-0000007d-0000-4000-8000-00000000007d
Confidential Compute Mode     -
Enable Secure Boot            -
VPC                           r014-0000006d-0000-4000-8000-00000000006d
Zone                          us-east-1
Profile                       bx2-2x8
Volume bandwidth(Mbps)        -
Keys                          Key IDs
                              r014-0000008e-0000-4000-8000-00000000008e

Boot volume                   Name                          Capacity   Profile           IOPS   Attachment name           Auto delete   Tags                                                  Allowed Use API Version   Allowed Use Bare Metal Server   Allowed Use Instance
                              vpct-prod-web-load-boot-vol   100        general-purpose   -      vpct-prod-web-load-boot   true          chapter:37,owner:<your-user-name>,project:vpc-tutorials,series:3   -                         -                               -

Primary Network Attachment    Name                      Subnet ID                                   VNI   Reserved IP Address   Reserved IP ID   Reserved IP Name         Reserved IP Auto Delete
                              vpct-prod-web-load-nic0   0757-0000006f-0000-4000-8000-00000000006f   -     -                     -                vpct-prod-web-load-ip0   -

Placement                     -
Reservation Affinity Policy   -
Reservation Affinity Pool     -
Created                       2026-10-29T22:17:11+00:00
Volume bandwidth qos mode     -
```
<!-- ev: tpl -->

This template names the boot volume, the network attachment, the virtual network interface and its reserved IP. A group builds each server from the template, so it cannot use these names as they are: they must be unique. The group adds two random strings to each (`vpct-prod-web-load-vni0-4js2kpcywe-0dub0`), so every member's parts start with `vpct-` and none gets four random words. A template with no names gives them four random words. The server itself is named after the group: `vpct-prod-web-ig-<random>-<random>`.

## Step 2: Create the group with the web template

```sh
SUBNETS=$(for z in 1 2 3; do ibmcloud is subnet vpct-prod-web-z$z --vpc vpct-prod --output json | jq -r .id; done | paste -sd, -)
ibmcloud is instance-group-create vpct-prod-web-ig --instance-template vpct-prod-web-tpl-v1 --subnets $SUBNETS --membership-count 1 --resource-group-name vpct-lab
```

```text
Creating instance group vpct-prod-web-ig in resource group vpct-lab under account <redacted> as user <redacted>...

ID                            r014-00000095-0000-4000-8000-000000000095
Name                          vpct-prod-web-ig
Status                        scaling
Instances(Membership count)   1
Instance template             0757-0000008d-0000-4000-8000-00000000008d
Load balancer pool            -
VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Subnets                       ID                                          Name
                              0757-0000006f-0000-4000-8000-00000000006f   vpct-prod-web-z1
                              0767-00000096-0000-4000-8000-000000000096   vpct-prod-web-z2
                              0777-00000097-0000-4000-8000-000000000097   vpct-prod-web-z3

Resource group                ID                                 Name
                              0123456789abcdef0123456789abcdef   vpct-lab

Created at                    2026-10-29T22:17:23+00:00
Updated at                    2026-10-29T22:17:19+00:00
```
<!-- ev: group -->

The first template does not burn CPU, so the group stays at one server. Check it:

```sh
ibmcloud is instance-group-memberships vpct-prod-web-ig
ibmcloud is instance-group vpct-prod-web-ig
```

```text
Listing memberships of instance group vpct-prod-web-ig under account <redacted> as user <redacted>...
ID                                     Name                                Status    Instance name                       Delete instance on membership delete   Pool member
00000098-0000-4000-8000-000000000098   gravity-thievish-triumph-scouting   healthy   vpct-prod-web-ig-y15ltvjqcl-77xyh   true                                   -
Getting instance group vpct-prod-web-ig under account <redacted> as user <redacted>...

ID                            r014-00000095-0000-4000-8000-000000000095
Name                          vpct-prod-web-ig
Status                        healthy
Instances(Membership count)   1
Instance template             0757-0000008d-0000-4000-8000-00000000008d
Load balancer pool            -
VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Subnets                       ID                                          Name
                              0757-0000006f-0000-4000-8000-00000000006f   vpct-prod-web-z1
                              0767-00000096-0000-4000-8000-000000000096   vpct-prod-web-z2
                              0777-00000097-0000-4000-8000-000000000097   vpct-prod-web-z3

Resource group                ID                                 Name
                              0123456789abcdef0123456789abcdef   vpct-lab

Created at           
```
<!-- ev: members-c -->

## Step 3: Add the manager and the CPU policy

```sh
ibmcloud is instance-group-manager-create vpct-prod-web-ig --manager-type autoscale --name vpct-prod-web-ig-mgr --min-members 1 --max-members 3 --aggregation-window 90 --cooldown 300
ibmcloud is instance-group-manager-policy-create vpct-prod-web-ig vpct-prod-web-ig-mgr --metric-type cpu --metric-value 50 --name vpct-prod-web-ig-cpu50
```

```text
Creating manager for instance group vpct-prod-web-ig under account <redacted> as user <redacted>...

ID                     r014-00000099-0000-4000-8000-000000000099
Name                   vpct-prod-web-ig-mgr
Management enabled     true
Manager type           autoscale
Min membership count   1
Max membership count   3
Aggregation window     90
Cooldown               300
Policies               ID   Name

Created at             2026-10-29T22:17:48+00:00
Updated at             2026-10-29T22:17:48+00:00
Creating policy for manager vpct-prod-web-ig-mgr under account <redacted> as user <redacted>...

ID             r014-0000009a-0000-4000-8000-00000000009a
Name           vpct-prod-web-ig-cpu50
Metric type    cpu
Metric value   50
Policy type    target
Created at     2026-10-29T22:17:49+00:00
Updated at     2026-10-29T22:17:49+00:00
```
<!-- ev: mgr -->

IBM's limits: the aggregation window is 90 to 600 seconds in steps of 30, and the cooldown is 120 to 3600 seconds. The group can have one policy for each metric type.

## Step 4: Switch the group to the load template

```sh
ibmcloud is instance-group-update vpct-prod-web-ig --instance-template vpct-prod-web-tpl-load
```

```text
Updating instance group vpct-prod-web-ig under account <redacted> as user <redacted>...

ID                            r014-00000095-0000-4000-8000-000000000095
Name                          vpct-prod-web-ig
Status                        healthy
Instances(Membership count)   1
Instance template             0757-00000094-0000-4000-8000-000000000094
Managers                      ID                                          Name
                              r014-00000099-0000-4000-8000-000000000099   vpct-prod-web-ig-mgr

Load balancer pool            -
VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Subnets                       ID                                          Name
                              0757-0000006f-0000-4000-8000-00000000006f   vpct-prod-web-z1
                              0767-00000096-0000-4000-8000-000000000096   vpct-prod-web-z2
                              0777-00000097-0000-4000-8000-000000000097   vpct-prod-web-z3

Resource group                ID                                 Name
                              0123456789abcdef0123456789abcdef   vpct-lab

Created at                    2026-10-29T22:17:23+00:00
Updated at                    2026-10-29T22:17:51+00:00
```
<!-- ev: update -->

IBM does not say whether existing members change. They do not: the first member keeps the old template and its CPU stays low, so the manager adds nothing. Delete that member. The group replaces it from the load template, the new server burns CPU, and the manager adds servers while the average CPU is over 50%:

```sh
ibmcloud is instance-group-membership-delete vpct-prod-web-ig $(ibmcloud is instance-group-memberships vpct-prod-web-ig --output json | jq -r '.[0].id') -f
```

## Step 5: Watch the group scale

```sh
ibmcloud is instance-group-memberships vpct-prod-web-ig
ibmcloud is instance-group vpct-prod-web-ig | grep -E '^(Status|Instances)'
```

Repeat until the group has three members, or until the manager stops adding servers.

```text
# group over time
3s members=1 status=healthy
36s members=1 status=healthy
69s members=1 status=healthy
102s members=1 status=healthy
135s members=1 status=healthy
168s members=1 status=healthy
201s members=1 status=healthy
234s members=1 status=healthy
267s members=2 status=healthy
301s members=2 status=healthy
334s members=2 status=healthy
368s members=2 status=healthy
401s members=2 status=healthy
434s members=2 status=healthy
467s members=2 status=healthy
500s members=2 status=healthy
534s members=2 status=healthy
567s members=2 status=healthy
599s members=2 status=healthy
632s members=3 status=healthy

# members
Listing memberships of instance group vpct-prod-web-ig under account <redacted> as user <redacted>...
ID                                     Name                                  Status    Instance name                       Delete instance on membership delete   Pool member
0000009b-0000-4000-8000-00000000009b   attendant-cradling-cufflink-number    healthy   vpct-prod-web-ig-aobvw3kyik-bah07   true                                   -
0000009c-0000-4000-8000-00000000009c   explore-flier-paged-retinal           healthy   vpct-prod-web-ig-mywxvbmcle-mvu2y   true                                   -
0000009d-0000-4000-8000-00000000009d   dormitory-fanfare-pointer-luxurious   healthy   vpct-prod-web-ig-22zrjxtabb-tuszg   true                                   -
Status                        healthy
Instances(Membership count)   3

# parts of each member
{"name":"vpct-prod-web-ig-aobvw3kyik-bah07","zone":"us-east-3","boot":"vpct-prod-web-load-boot-oe420foqk6-pz3tk","nac":"vpct-prod-web-load-nic0-jb2cdmb97y-sv3oi","vni":"vpct-prod-web-load-vni0-rckq3qsqk4-p5hb1","rip":"vpct-prod-web-load-ip0-z7gxu0mqkp-l0tdt"}
{"name":"vpct-prod-web-ig-mywxvbmcle-mvu2y","zone":"us-east-2","boot":"vpct-prod-web-load-boot-7q9z41qf09-qi99r","nac":"vpct-prod-web-load-nic0-9pwi3xfi4h-jx9zv","vni":"vpct-prod-web-load-vni0-60fztazzkj-yru6j","rip":"vpct-prod-web-load-ip0-hghcrb7g6s-g6vfe"}
{"name":"vpct-prod-web-ig-22zrjxtabb-tuszg","zone":"us-east-1","boot":"vpct-prod-web-load-boot-258mlcadw0-wxr06","nac":"vpct-prod-web-load-nic0-3zotzdj0v0-5jeml","vni":"vpct-prod-web-load-vni0-ko0soueep6-bd5sd","rip":"vpct-prod-web-load-ip0-w04garj2tv-l8gra"}

# rename a membership
$ ibmcloud is instance-group-membership-update vpct-prod-web-ig <member> --name vpct-prod-web-ig-member-a
Updating instance group membership 0000009b-0000-4000-8000-00000000009b under account <redacted> as user <redacted>...
Name                                   vpct-prod-web-ig-member-a
```
<!-- ev: watch-c -->

The group stops at the maximum of three. The cooldown holds further changes for 300 seconds after each change.

## Step 6: Tag the group and its members

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:37"
tag() { ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$(ibmcloud is "$1" "$2" --output json | jq -r .crn)"; }
tag instance-group vpct-prod-web-ig
for m in $(ibmcloud is instance-group-memberships vpct-prod-web-ig --output json | jq -r '.[].instance.name'); do
  J=$(ibmcloud is instance $m --output json)
  for crn in $(echo "$J" | jq -r '.crn, .primary_network_attachment.virtual_network_interface.crn, .boot_volume_attachment.volume.crn'); do
    ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$crn"
  done
done
```

```text
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
```
<!-- ev: tags -->

The instance template cannot be tagged (chapter 36, Step 3). The members' servers, interfaces and boot volumes do not get the group's tags, and the `user_tags` in the template's boot volume do not reach them: this loop tags the members that exist now. A member that the group adds or replaces later has no tags until you run the loop again.

## Step 7: Give the members names of your own

Each member's server is named `vpct-prod-web-ig-<random>-<random>`, and the parts built from the template end in random strings. The membership gets four random words. A running member lets you rename every part, so each name is one you chose. This loop names each member's parts after its zone and tags the server and the boot volume. It assumes one member in each zone:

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
    ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:37" --resource-id "$CRN"
  done
done
```

A member that the group builds later, to replace one or to scale out, comes back with generated names and an untagged boot volume. Run the loop again after it.

## Next steps

To remove what this chapter built, delete the group, which deletes its servers, then both templates. Check that no server is left.

```sh
ibmcloud is instance-group-delete vpct-prod-web-ig -f
ibmcloud is instance-template-delete vpct-prod-web-tpl-load -f
ibmcloud is instance-template-delete vpct-prod-web-tpl-v1 -f
ibmcloud is instances | grep vpct-prod-web
```

```text
Deleting instance group vpct-prod-web-ig under account <redacted> as user <redacted>...
OK
Instance group vpct-prod-web-ig is deleted.
Deleting instance template vpct-prod-web-tpl-load under account <redacted> as user <redacted>...
OK
Instance template vpct-prod-web-tpl-load is deleted.
Deleting instance template vpct-prod-web-tpl-v1 under account <redacted> as user <redacted>...
OK
Instance template vpct-prod-web-tpl-v1 is deleted.
0757_0000009e-0000-4000-8000-00000000009e   vpct-prod-web-ig-22zrjxtabb-tuszg   deleting   10.20.0.17    -             bx2-2x8   vpct-prod-web-image-v2               vpct-prod   us-east-1   disabled                    false                vpct-lab         -                  -                    -                      -                             weighted                    -                  100               -                      standard             2
0757_0000009f-0000-4000-8000-00000000009f   vpct-prod-web-z1-01                 running    10.20.0.14    -             bx2-2x8   ibm-ubuntu-26-04-1-minimal-amd64-2   vpct-prod   us-east-1   disabled                    false                vpct-lab         -                  -                    -                      -                             weighted                    -                  100               -                      standard             2
0757_0000008f-0000-4000-8000-00000000008f   vpct-prod-web-z1-03                 running    10.20.0.15    -             bx2-2x8   vpct-prod-web-image-v2               vpct-prod   us-east-1   disabled                    false                vpct-lab         -                  -                    -                      -                             weighted                    -                  100               -                      standard             2
0767_000000a0-0000-4000-8000-0000000000a0   vpct-prod-web-ig-mywxvbmcle-mvu2y   deleting   10.20.64.5    -             bx2-2x8   vpct-prod-web-image-v2               vpct-prod   us-east-2   disabled                    false                vpct-lab         -                  -                    -                      -                             weighted                    -                  100               -                      standard             2
0777_000000a1-0000-4000-8000-0000000000a1   vpct-prod-web-ig-aobvw3kyik-bah07   deleting   10.20.128.5   -             bx2-2x8   vpct-prod-web-image-v2               vpct-prod   us-east-3   disabled                    false                vpct-lab         -                  -                    -                      -                             weighted                    -                  100               -                      standard             2
--- instances, volumes and interfaces naming vpct-prod-web after the delete
vpct-prod-web-z1-01
vpct-prod-web-z1-03
--- later, when the members are gone
vpct-prod-web-z1-01
vpct-prod-web-z1-03
vpct-prod-web-z1-01-boot-vol
vpct-prod-web-z1-03-boot-vol
(end of list)
```
<!-- ev: teardown -->

Next is chapter 38, server lifecycle.

## Where these come from

- [Creating an instance group for auto scaling](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-auto-scale-instance-group): the group, manager and policy; the sizing rule; scale-up and scale-down behaviour.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the instance group commands and their option ranges.
- [Scheduled scaling](https://cloud.ibm.com/docs/vpc?topic=vpc-scheduled-scaling-vpc): scheduled actions (search result description only).
