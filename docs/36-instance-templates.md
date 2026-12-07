# Creating an instance template for the web tier in IBM VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Create an instance template for the web tier from the custom image of chapter 32, then create one server from it with names of your own.

This is chapter 36 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It starts where chapter 35 ends. An instance template records everything chapters 25 to 33 passed to `instance-create`, so servers and instance groups (chapter 37) can be made from one object.

By the end you can do four things:

- Create an instance template in a named resource group.
- Read what a template holds.
- Create a server from a template and override its names.
- Say what an instance group does not accept in a template.

![In region us-east, a new instance template, vpct-prod-web-tpl-v1, is built from the custom image vpct-prod-web-image-v2. A new server in the web subnet of zone us-east-1 is created from the template.](images/36/instance-template-server.drawio.svg)

[Download the diagram](images/36/instance-template-server.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. The instance template `vpct-prod-web-tpl-v1` is created. It records the image `vpct-prod-web-image-v2`, the zone `us-east-1`, the profile `bx2-2x8`, the subnet `vpct-prod-web-z1`, the SSH key and the user data.
2. The server `vpct-prod-web-z1-03` is created from the template, with names of its own for the server and its parts.

## Terms used in this tutorial

- **Instance template**: a saved set of server settings: zone, profile, image, subnet, keys, volumes, network interface and user data.
- **Instance group**: a set of servers created from one template. Chapter 37 covers it.
- **Override**: a value given to `instance-create-from-template` that replaces the one in the template.

## Before you begin

- Chapter 32 done, with `vpct-prod-web-image-v2` in the account. If you deleted it, use the stock image from chapter 25 and say so when you name the template.
- Chapters 23 and 25 done: `vpct-prod-web-sg` and `vpct-lab-key`.
- The `web-userdata.yaml` file from chapter 31.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Instance template | `vpct-prod-web-tpl-v1` |
| Server from the template | `vpct-prod-web-z1-03` |

## Other options

How to make a server like another:

| Option | When to pick it | Notes |
|---|---|---|
| Instance template (this chapter) | You make the same server more than once, or you need an instance group | Settings are fixed in the template |
| `instance-create` with all the options (chapters 25 to 33) | One-off servers | No object to keep |
| Terraform (chapter 14) | The settings live in code | The estate's checkpoints use it |

## Step 1: Create the template

```sh
ibmcloud is instance-template-create vpct-prod-web-tpl-v1 vpct-prod us-east-1 bx2-2x8 vpct-prod-web-z1 \
  --image vpct-prod-web-image-v2 \
  --keys vpct-lab-key \
  --user-data @web-userdata.yaml \
  --boot-volume '{"name": "vpct-prod-web-tpl-boot", "volume": {"name": "vpct-prod-web-tpl-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:3", "chapter:36"]}}' \
  --pnac-name vpct-prod-web-nic0 \
  --pnac-vni-name vpct-prod-web-vni0 \
  --pnac-vni-rip-name vpct-prod-web-ip0 \
  --pnac-vni-ais false \
  --pnac-vni-ein true \
  --pnac-vni-auto-delete true \
  --pnac-vni-sgs vpct-prod-web-sg \
  --resource-group-name vpct-lab
```

```text
Creating instance template vpct-prod-web-tpl-v1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                            0757-0000008d-0000-4000-8000-00000000008d
Name                          vpct-prod-web-tpl-v1
CRN                           crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance-template:0757-0000008d-0000-4000-8000-00000000008d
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

Boot volume                   Name                         Capacity   Profile           IOPS   Attachment name          Auto delete   Tags                                                  Allowed Use API Version   Allowed Use Bare Metal Server   Allowed Use Instance
                              vpct-prod-web-tpl-boot-vol   100        general-purpose   -      vpct-prod-web-tpl-boot   true          chapter:36,owner:<your-user-name>,project:vpc-tutorials,series:3   -                         -                               -

Primary Network Attachment    Name                 Subnet ID                                   VNI   Reserved IP Address   Reserved IP ID   Reserved IP Name    Reserved IP Auto Delete
                              vpct-prod-web-nic0   0757-0000006f-0000-4000-8000-00000000006f   -     -                     -                vpct-prod-web-ip0   -

Placement                     -
Reservation Affinity Policy   -
Reservation Affinity Pool     -
Created                       2026-10-29T22:16:35+00:00
Volume bandwidth qos mode     -
```
<!-- ev: tpl -->

The template names the primary network attachment, the virtual network interface and its reserved IP. Without `--pnac-name` the attachment gets four random words, and without the other two the interface and its address do too. These names must be unique in the VPC, so one server made from the template needs its own (Step 4), but an instance group (chapter 37) adds two random strings to each and builds as many members as it needs. IBM validates the template when you create it, so that a server can be created from it. The template names no floating IP, because IBM's instance groups do not accept one (see "What an instance group does not accept").

## Step 2: Read the template

```sh
ibmcloud is instance-template vpct-prod-web-tpl-v1
ibmcloud is instance-templates --resource-group-name vpct-lab
```

```text
Getting instance template vpct-prod-web-tpl-v1 under account <redacted> as user <redacted>...

ID                            0757-0000008d-0000-4000-8000-00000000008d
Name                          vpct-prod-web-tpl-v1
CRN                           crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance-template:0757-0000008d-0000-4000-8000-00000000008d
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

Boot volume                   Name                         Capacity   Profile           IOPS   Attachment name          Auto delete   Tags                                                  Allowed Use API Version   Allowed Use Bare Metal Server   Allowed Use Instance
                              vpct-prod-web-tpl-boot-vol   100        general-purpose   -      vpct-prod-web-tpl-boot   true          chapter:36,owner:<your-user-name>,project:vpc-tutorials,series:3   -                         -                               -

Primary Network Attachment    Name                 Subnet ID                                   VNI   Reserved IP Address   Reserved IP ID   Reserved IP Name    Reserved IP Auto Delete
                              vpct-prod-web-nic0   0757-0000006f-0000-4000-8000-00000000006f   -     -                     -                vpct-prod-web-ip0   -

Placement                     -
Reservation Affinity Policy   -
Reservation Affinity Pool     -
Created                       2026-10-29T22:16:35+00:00
Volume bandwidth qos mode     -
Listing instance templates in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                   Image                                       VPC                                         Zone        Profile   Resource group   Created                     Reservation Affinity Policy   Reservation Affinity Pool   Cluster Network Attachments Name   Volume bandwidth qos mode   vCPU Percentage   Availability Class   Threads per core
0757-0000008d-0000-4000-8000-00000000008d   vpct-prod-web-tpl-v1   r014-0000007d-0000-4000-8000-00000000007d   r014-0000006d-0000-4000-8000-00000000006d   us-east-1   bx2-2x8   vpct-lab         2026-10-29T22:16:35+00:00   -                             -                           -                                  -                           -
```
<!-- ev: read -->

The detail shows the settings from Step 1.

## Step 3: Tags

An instance template takes no tags. `ibmcloud resource tag-attach` with the template's CRN fails with `The specified resource type is not supported: project`. The template carries the tags of the resources it makes: the boot volume in the previous output has them in `user_tags`.

```text
$ ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
FAILED
The specified resource type is not supported: project
```
<!-- ev: tag-error -->

## Step 4: Create a server from the template

The names in the template fit one server only, so give the server its own in the command. The template also names the boot volume `vpct-prod-web-tpl-boot-vol`, and a volume name must be unique, so a second server from the template fails with `Volume with name "vpct-prod-web-tpl-boot-vol" already exists`. The command therefore gives the boot volume its own name:

```sh
ibmcloud is instance-create-from-template --template vpct-prod-web-tpl-v1 \
  --name vpct-prod-web-z1-03 \
  --pnac-name vpct-prod-web-z1-03-nic0 \
  --pnac-vni-name vpct-prod-web-z1-03-vni0 \
  --pnac-vni-rip-name vpct-prod-web-z1-03-ip0 \
  --boot-volume '{"name": "vpct-prod-web-z1-03-boot", "volume": {"name": "vpct-prod-web-z1-03-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:3", "chapter:36"]}}' \
  --resource-group-name vpct-lab
```

```text
Creating instance vpct-prod-web-z1-03 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_0000008f-0000-4000-8000-00000000008f
Name                                  vpct-prod-web-z1-03
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_0000008f-0000-4000-8000-00000000008f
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
                                      r014-0000007d-0000-4000-8000-00000000007d   vpct-prod-web-image-v2

Numa Count                            -
VPC                                   ID                                          Name
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-29T22:16:46+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z1-03-nic0   0757-00000090-0000-4000-8000-000000000090   vpct-prod-web-z1   0757-0000006f-0000-4000-8000-00000000006f   -             0757-00000091-0000-4000-8000-000000000091   10.20.0.15

Boot volume                           ID   Name   Attachment ID                               Attachment name
                                      -    -      0757-00000092-0000-4000-8000-000000000092   vpct-prod-web-z1-03-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Threads per core                      2
```
<!-- ev: server -->

Check the server and its parts:

```sh
ibmcloud is instance vpct-prod-web-z1-03
```

```text
Getting instance vpct-prod-web-z1-03 under account <redacted> as user <redacted>...

ID                                    0757_0000008f-0000-4000-8000-00000000008f
Name                                  vpct-prod-web-z1-03
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_0000008f-0000-4000-8000-00000000008f
Status                                running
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
Lifecycle Reasons                     Code   Message
                                      -      -

Lifecycle State                       stable
Metadata service                      Enabled   Protocol   Response hop limit
                                      false     http       1

Image                                 ID                                          Name
                                      r014-0000007d-0000-4000-8000-00000000007d   vpct-prod-web-image-v2

Numa Count                            1
VPC                                   ID                                          Name
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-29T22:16:46+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z1-03-nic0   0757-00000090-0000-4000-8000-000000000090   vpct-prod-web-z1   0757-0000006f-0000-4000-8000-00000000006f   -             0757-00000091-0000-4000-8000-000000000091   10.20.0.15

Boot volume                           ID                                          Name                           Attachment ID                               Attachment name
                                      r014-00000093-0000-4000-8000-000000000093   vpct-prod-web-z1-03-boot-vol   0757-00000092-0000-4000-8000-000000000092   vpct-prod-web-z1-03-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Threads per core                      2
```
<!-- ev: check -->

The server runs from the template's image and user data. Chapter 31's user data starts the web server on port 80. Tag the server and its interface:

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:36"
tag() { ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$(ibmcloud is "$1" "$2" --output json | jq -r .crn)"; }
tag instance vpct-prod-web-z1-03
tag virtual-network-interface vpct-prod-web-z1-03-vni0
```

```text
The tags were attached
The tags were attached
```
<!-- ev: tags -->

## What an instance group does not accept

IBM says an instance group does not support templates with a secondary network interface, or with a primary IP address or a floating IP address on the primary interface. All resources in a template must be in the same resource group as the instance group.

## Next steps

To remove the server, delete it. Keep the template: chapter 37 builds an instance group from it.

```sh
ibmcloud is instance-delete vpct-prod-web-z1-03 -f
```

```text
Deleting instance vpct-prod-web-z1-03 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-web-z1-03 has been accepted.
```
<!-- ev: teardown -->

To remove the template, run `ibmcloud is instance-template-delete vpct-prod-web-tpl-v1 -f`.

Next is chapter 37, instance groups and autoscale.

## Where these come from

- [Creating an instance group for auto scaling](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-auto-scale-instance-group): what a template is, what a group does not accept, same resource group, the CLI steps.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `instance-template-create` and `instance-create-from-template`.
