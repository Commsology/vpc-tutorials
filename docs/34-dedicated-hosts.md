# Running a VPC server on a dedicated host and deleting it
<!-- evidence: executed -->
<!-- style: v1 -->

Create a dedicated host group and a dedicated host in us-east-1, run one server on it, and delete everything, in the order IBM requires.

This is chapter 34 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It starts where chapter 33 ends. A dedicated host is billed by the hour while it exists, so this chapter builds one, uses it for one server, and removes it in the same sitting.

By the end you can do four things:

- Choose the family and class of a dedicated host from the profile list.
- Create a dedicated host group and a dedicated host.
- Create a server on the host.
- Delete the server, the host and the group in the right order.

![The VPC vpct-prod in region us-east. A new dedicated host group, vpct-dhg-z1, holds a new dedicated host, vpct-dh-z1-01, in zone us-east-1. A new server in the app subnet runs on the host.](images/34/dedicated-host-server.drawio.svg)

[Download the diagram](images/34/dedicated-host-server.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. The dedicated host group `vpct-dhg-z1` is created in `us-east-1` with family balanced and class `bx2`.
2. The dedicated host `vpct-dh-z1-01` is created in the group with the profile `bx2-host-152x608`.
3. The server `vpct-prod-app-z1-03` is created in the subnet `vpct-prod-app-z1` and runs on the host. Step 6 deletes the server, the host and the group, in that order.

## Terms used in this tutorial

- **Dedicated host**: a physical compute node reserved for your account. Only your account's servers run on it.
- **Dedicated host group**: a set of dedicated hosts in one zone. Each host belongs to one group.
- **Family and class**: the profile family (such as balanced) and class (such as `bx2`) of a host group. Hosts and servers in the group must match.
- **Instance placement**: a setting on a host. When it is off, no new server can be created on the host.

## Before you begin

- Chapters 23 and 25 done: `vpct-prod-app-sg`, `vpct-lab-key` and the image name from chapter 25.
- Enough quota for a dedicated host in the account. The tester records the answer.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Dedicated host group | `vpct-dhg-z1` |
| Dedicated host | `vpct-dh-z1-01` |
| Server on the host | `vpct-prod-app-z1-03` |

## Other options

Where a server runs:

| Option | When to pick it | Notes |
|---|---|---|
| Shared host (all earlier chapters) | Most servers | Other accounts' servers run on the same host |
| Dedicated host (this chapter) | The server must not share a host with other accounts | IBM bills the host by the hour. It does not bill the vCPU and memory of the servers on it |
| Placement group (chapter 33) | Spread servers across shared hosts | A server in a placement group does not work with a dedicated host |
| Bare metal server (chapter 35) | You need the whole machine, not a virtual server | |

## Step 1: Choose a family and class

```sh
ibmcloud is dedicated-host-profiles
```

```text
Listing host profiles in region us-east under account <redacted> as user <redacted>...
Name                 Architecture   vCPU Manufacturer   CPU Socket Count   vCPUs   Memory   Family             Class   Storage(GB)   Status
cx3d-host-176x440    amd64          Intel               2                  176     440      compute            bx3d    2x3200        current
bx3d-host-176x880    amd64          Intel               2                  176     880      balanced           bx3d    2x3200        current
mx3d-host-176x1760   amd64          Intel               2                  176     1760     memory             mx3d    2x3200        current
vx3d-host-176x2816   amd64          Intel               2                  176     2816     very-high-memory   vx3d    2x3200        current
cx2-host-152x304     amd64          Intel               4                  152     304      compute            cx2     -             current
cx2d-host-152x304    amd64          Intel               4                  152     304      compute            cx2d    2x3200        previous
bx2-host-152x608     amd64          Intel               4                  152     608      balanced           bx2     -             current
bx2d-host-152x608    amd64          Intel               4                  152     608      balanced           bx2d    2x3200        previous
mx2-host-152x1216    amd64          Intel               4                  152     1216     memory             mx2     -             current
mx2d-host-152x1216   amd64          Intel               4                  152     1216     memory             mx2d    2x3200        previous
vx2d-host-176x2464   amd64          Intel               4                  176     2464     very-high-memory   vx2d    2x3200        current
ux2d-host-200x5600   amd64          Intel               4                  200     5600     high-memory        ux2d    2x3200        current
```
<!-- ev: profiles -->

Pick a balanced profile such as `bx2-host-152x608`, so the host matches the `bx2-2x8` server profile used since chapter 25. Note the family (`balanced`) and the class (`bx2`). The family and class of the group, the host and every server on it must be the same.

## Step 2: Create the group

```sh
ibmcloud is dedicated-host-group-create --zone us-east-1 --family balanced --class bx2 --name vpct-dhg-z1 --resource-group-name vpct-lab
```

```text
Creating host group vpct-dhg-z1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                            0757-00000086-0000-4000-8000-000000000086
Name                          vpct-dhg-z1
CRN                           crn:v1:bluemix:public:is:us-east-1:a/<redacted>::dedicated-host-group:0757-00000086-0000-4000-8000-000000000086
Zone                          us-east-1
Family                        balanced
Class                         bx2
Supported Instance Profiles   -
Resource Group                vpct-lab
Hosts                         ID   Name
```
<!-- ev: group -->

## Step 3: Create the host

```sh
ibmcloud is dedicated-host-create --profile bx2-host-152x608 --dhg vpct-dhg-z1 --name vpct-dh-z1-01 --resource-group-name vpct-lab
```

```text
Creating host vpct-dh-z1-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                            0757-00000087-0000-4000-8000-000000000087
Name                          vpct-dh-z1-01
CRN                           crn:v1:bluemix:public:is:us-east-1:a/<redacted>::dedicated-host:0757-00000087-0000-4000-8000-000000000087
Profile                       bx2-host-152x608
Supported Instance Profiles   bx2-2x8, bx2-4x16, bx2-8x32, bx2-16x64, bx2-32x128, bx2-48x192, bx2-64x256, bx2-96x384, bx2-128x512
Zone                          us-east-1
Instance Placement Enabled    true
State                         available
Lifecycle State               stable
Numa Count                    4
Numa Nodes                    Available vCPUs   vCPUs
                              38                38
                              38                38
                              38                38
                              38                38

vCPUs                         152
Architecture                  amd64
vCPU Manufacturer             intel
CPU Socket Count              4
Memory                        608
Available vCPUs               152
Available Memory              608
Created                       2026-10-29T22:15:00+00:00
Host Group                    ID                                          Name
                              0757-00000086-0000-4000-8000-000000000086   vpct-dhg-z1

Resource Group                vpct-lab
Instances                     ID   Name
```
<!-- ev: host-create -->

Tag the host. A dedicated host group takes no tags: `tag-attach` with the group's CRN fails with `The specified resource type is not supported: project`.

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:34"
tag() { ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$(ibmcloud is "$1" "$2" --output json | jq -r .crn)"; }
tag dedicated-host vpct-dh-z1-01
```

```text
FAILED
The specified resource type is not supported: project

The tags were attached
```
<!-- ev: tags -->

## Step 4: Create a server on the host

```sh
ibmcloud is instance-create vpct-prod-app-z1-03 vpct-prod us-east-1 bx2-2x8 vpct-prod-app-z1 \
  --image <image-name> \
  --keys vpct-lab-key \
  --dedicated-host vpct-dh-z1-01 \
  --boot-volume '{"name": "vpct-prod-app-z1-03-boot", "volume": {"name": "vpct-prod-app-z1-03-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:3", "chapter:34"]}}' \
  --pnac-name vpct-prod-app-z1-03-nic0 \
  --pnac-vni-name vpct-prod-app-z1-03-vni0 \
  --pnac-vni-ais false \
  --pnac-vni-ein true \
  --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-prod-app-z1-03-ip0 \
  --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-prod-app-sg \
  --resource-group-name vpct-lab
```

```text
Creating instance vpct-prod-app-z1-03 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_00000088-0000-4000-8000-000000000088
Name                                  vpct-prod-app-z1-03
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_00000088-0000-4000-8000-000000000088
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

Created                               2026-10-29T22:15:16+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-app-z1-03-nic0   0757-00000089-0000-4000-8000-000000000089   vpct-prod-app-z1   0757-00000081-0000-4000-8000-000000000081   -             0757-0000008a-0000-4000-8000-00000000008a   10.20.1.9

Boot volume                           ID   Name   Attachment ID                               Attachment name
```
<!-- ev: instance-c -->

To place the server in the group instead of on one host, use `--dedicated-host-group vpct-dhg-z1`.

Check where the server is:

```sh
ibmcloud is instance vpct-prod-app-z1-03 --output json | jq '{name, dedicated_host}'
ibmcloud is dedicated-host vpct-dh-z1-01
```

```text
{
  "name": "vpct-prod-app-z1-03",
  "dedicated_host": {
    "crn": "crn:v1:bluemix:public:is:us-east-1:a/<redacted>::dedicated-host:0757-00000087-0000-4000-8000-000000000087",
    "href": "https://us-east.iaas.cloud.ibm.com/v1/dedicated_hosts/0757-00000087-0000-4000-8000-000000000087",
    "id": "0757-00000087-0000-4000-8000-000000000087",
    "name": "vpct-dh-z1-01",
    "resource_type": "dedicated_host"
  }
}
Getting host vpct-dh-z1-01 under account <redacted> as user <redacted>...

ID                            0757-00000087-0000-4000-8000-000000000087
Name                          vpct-dh-z1-01
CRN                           crn:v1:bluemix:public:is:us-east-1:a/<redacted>::dedicated-host:0757-00000087-0000-4000-8000-000000000087
Profile                       bx2-host-152x608
Supported Instance Profiles   bx2-2x8, bx2-4x16, bx2-8x32, bx2-16x64, bx2-32x128, bx2-48x192, bx2-64x256, bx2-96x384, bx2-128x512
Zone                          us-east-1
Instance Placement Enabled    true
State                         available
Lifecycle State               stable
Numa Count                    4
Numa Nodes                    Available vCPUs   vCPUs
                              38                38
                              38                38
                              36                38
                              38                38

vCPUs                         152
Architecture                  amd64
vCPU Manufacturer             intel
CPU Socket Count              4
Memory                        608
Available vCPUs               150
Available Memory              600
Created                       2026-10-29T22:15:00+00:00
Host Group                    ID                                          Name
                              0757-00000086-0000-4000-8000-000000000086   vpct-dhg-z1

Resource Group                vpct-lab
Instances                     ID                                          Name
                              0757_00000088-0000-4000-8000-000000000088   vpct-prod-app-z1-03
```
<!-- ev: check -->

## Step 5: Try a server with the wrong profile

A balanced host accepts only balanced servers. Ask for a memory profile on the same host:

```sh
ibmcloud is instance-create vpct-prod-app-z1-bad vpct-prod us-east-1 mx2-2x16 vpct-prod-app-z1 --image <image-name> --keys vpct-lab-key --dedicated-host vpct-dh-z1-01 --pnac-vni-name vpct-prod-app-z1-bad-vni0 --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-sgs vpct-prod-app-sg --resource-group-name vpct-lab
```

```text
Creating instance vpct-prod-app-z1-bad in resource group vpct-lab under account <redacted> as user <redacted>...
FAILED
Error code: bad_field_instance_profile
Error message: instance profile not found in host's supported instance profile list
Trace ID: 0000008b-0000-4000-8000-00000000008b
```
<!-- ev: bad -->

## Step 6: Delete in order

IBM says placement on a host must be disabled before the host can be deleted. Delete the server first, then disable placement, then delete the host and the group:

```sh
ibmcloud is instance-delete vpct-prod-app-z1-03 -f
ibmcloud is dedicated-host-update vpct-dh-z1-01 --enabled false
ibmcloud is dedicated-host-delete vpct-dh-z1-01 -f
ibmcloud is dedicated-host-group-delete vpct-dhg-z1 -f
```

```text
Deleting instance vpct-prod-app-z1-03 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-app-z1-03 has been accepted.

(deleting the host before disabling placement)
Deleting host vpct-dh-z1-01 under account <redacted> as user <redacted>...
FAILED
Failed to delete host vpct-dh-z1-01.

FAILED
Error code: conflict_field
Error message: Instance placement must be disabled before deleting a dedicated host
Trace ID: 0000008c-0000-4000-8000-00000000008c

(after disabling placement)
Instance Placement Enabled    false

Deleting host vpct-dh-z1-01 under account <redacted> as user <redacted>...
OK
Host vpct-dh-z1-01 is deleted.

Deleting host group vpct-dhg-z1 under account <redacted> as user <redacted>...
OK
Host group vpct-dhg-z1 is deleted.
```
<!-- ev: delete -->

Check that nothing is left, and that the host no longer bills:

```sh
ibmcloud is dedicated-hosts
ibmcloud is dedicated-host-groups
```

```text
Listing dedicated hosts in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
No host is found
Listing dedicated host groups in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
No host group is found
```
<!-- ev: lists -->

## Next steps

This chapter leaves nothing behind: Step 6 is the clean-up.

Next is chapter 35, bare metal servers.

## Where these come from

- [Creating dedicated hosts and groups](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-dedicated-hosts-instances): host and group definitions, billing, family and class rules, the CLI commands.
- [Managing dedicated hosts and groups](https://cloud.ibm.com/docs/vpc?topic=vpc-manage-dedicated-hosts-groups): disabling placement before deleting a host.
- [About placement groups](https://cloud.ibm.com/docs/vpc?topic=vpc-about-placement-groups-for-vpc): placement groups and dedicated hosts do not mix.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the dedicated host commands and the `--dedicated-host` option.
