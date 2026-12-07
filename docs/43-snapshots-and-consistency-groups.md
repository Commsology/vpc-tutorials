# Taking consistent snapshots of a VPC server and copying them
<!-- evidence: executed -->
<!-- style: v1 -->

Snapshot the boot and data volumes of an app server together in a consistency group, copy the snapshots to us-south, and restore a volume there.

This is chapter 43 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 42 ends. The source is `vpct-prod-app-z1-01` from chapter 41, which has a boot volume and a data volume with a file on it.

By the end you can do five things:

- Take a snapshot of two volumes at the same moment, in a consistency group.
- Read a snapshot's state.
- Copy a snapshot to another region.
- Restore a new volume from the copy.
- Say what a snapshot does not do.

![In us-east, a consistency group holds snapshots of the boot volume and the data volume of the server vpct-prod-app-z1-01. The data snapshot is copied to us-south, and a new volume, vpct-dr-app-z1-01-data1, is restored from the copy in zone us-south-1.](images/43/snapshots-and-copy.drawio.svg)

[Download the diagram](images/43/snapshots-and-copy.drawio.svg) to open and edit it in draw.io.

The diagram shows `us-east` and `us-south` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The consistency group `vpct-prod-app-z1-01-cg` holds the snapshots `vpct-prod-app-z1-01-boot-snap` and `vpct-prod-app-z1-01-data1-snap`, taken of the two volumes of `vpct-prod-app-z1-01` at the same moment.
2. The data snapshot is copied to us-south as `vpct-dr-app-z1-01-data1-snap`.
3. The volume `vpct-dr-app-z1-01-data1` is restored in us-south-1 from the copy. No server in us-south mounts it yet.

## Terms used in this tutorial

- **Snapshot**: a point-in-time copy of one volume, kept in a regional storage repository. The first one copies the whole volume. Later ones copy only changes.
- **Consistency group**: snapshots of several volumes of one server, taken together so that they agree with each other.
- **Crash-consistent**: the snapshot holds what was on disk at that moment. Data still in the guest's memory is not in it.
- **Cross-regional copy**: a copy of a snapshot in another region. Only one copy can exist in each region.
- **Fast restore clone**: a copy of a snapshot kept in a zone so that a restored volume is fully available at once.

## Before you begin

- Chapters 33 and 41 done: `vpct-prod-app-z1-01` runs with `vpct-prod-app-z1-01-data1` mounted on `/data`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | Region |
|---|---|---|
| Consistency group | `vpct-prod-app-z1-01-cg` | us-east |
| Boot snapshot | `vpct-prod-app-z1-01-boot-snap` | us-east |
| Data snapshot | `vpct-prod-app-z1-01-data1-snap` | us-east |
| Copy of the data snapshot | `vpct-dr-app-z1-01-data1-snap` | us-south |
| Restored volume | `vpct-dr-app-z1-01-data1` | us-south |

## Other options

Which copy of the data to keep:

| Option | When to pick it | Notes |
|---|---|---|
| Snapshot of one volume | One independent volume | Taken while the volume is attached to a running server |
| Consistency group (this chapter) | Several volumes that must agree | A short pause in I/O, from a few milliseconds up to 4 seconds |
| Scheduled backups by tag | Regular copies without commands | VPC Backup (chapter 44) |
| Fast restore clone | The restore time matters | Billed at an hourly rate for each zone, and costs more than a regular snapshot |
| File-level backup inside the server | Single files | Backup and Recovery (chapters 47 and 48) |

## Step 1: Flush the guest's cache

IBM says to make sure cached data is on disk before a snapshot. Connect as in chapter 41, Step 3, and run:

```sh
sync
exit
```

## Step 2: Take the consistency group

Read the volume IDs of the server, then create the group:

```sh
BOOT=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.boot_volume_attachment.volume.id')
DATA=$(ibmcloud is volume vpct-prod-app-z1-01-data1 --output json | jq -r .id)
cat > cg.json <<JSON
[{"name": "vpct-prod-app-z1-01-boot-snap", "source_volume": {"id": "$BOOT"}},
 {"name": "vpct-prod-app-z1-01-data1-snap", "source_volume": {"id": "$DATA"}}]
JSON
ibmcloud is snapshot-consistency-group-create --snapshots @cg.json --name vpct-prod-app-z1-01-cg --resource-group-name vpct-lab
```

```text
Creating snapshot consistency group vpct-prod-app-z1-01-cg in resource group vpct-lab under account <redacted> as user <redacted>...

ID                          r014-000000b2-0000-4000-8000-0000000000b2
Name                        vpct-prod-app-z1-01-cg
CRN                         crn:v1:bluemix:public:is:us-east:a/<redacted>::snapshot-consistency-group:r014-000000b2-0000-4000-8000-0000000000b2
Href                        https://us-east.iaas.cloud.ibm.com/v1/snapshots/r014-000000b2-0000-4000-8000-0000000000b2
Status                      pending
Backup policy plan          -
Delete snapshot on delete   true
Source Snapshot             ID                                          Name                             Remote Region   CRN                                                                                                                       Resource type
                            r014-000000b3-0000-4000-8000-0000000000b3   vpct-prod-app-z1-01-boot-snap                    crn:v1:bluemix:public:is:us-east:a/<redacted>::snapshot:r014-000000b3-0000-4000-8000-0000000000b3   snapshot
                            r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap                   crn:v1:bluemix:public:is:us-east:a/<redacted>::snapshot:r014-000000b4-0000-4000-8000-0000000000b4   snapshot

Resource group              ID                                 Name
                            0123456789abcdef0123456789abcdef   vpct-lab

Created                     2026-10-30T07:59:53+00:00
Service Tags                -
```
<!-- ev: cg -->

Look at the snapshots:

```sh
ibmcloud is snapshots --snapshot-consistency-group vpct-prod-app-z1-01-cg
```

```text
2s
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                             Status    Source volume                               Bootable   Resource group   Created                     Catalog Offer
r014-000000b3-0000-4000-8000-0000000000b3   vpct-prod-app-z1-01-boot-snap    pending   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T07:59:49+00:00   -            
r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap   pending   r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T07:59:51+00:00   -            
14s
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                             Status    Source volume                               Bootable   Resource group   Created                     Catalog Offer
r014-000000b3-0000-4000-8000-0000000000b3   vpct-prod-app-z1-01-boot-snap    pending   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T07:59:49+00:00   -            
r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap   pending   r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T07:59:51+00:00   -            
27s
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                             Status    Source volume                               Bootable   Resource group   Created                     Catalog Offer
r014-000000b3-0000-4000-8000-0000000000b3   vpct-prod-app-z1-01-boot-snap    pending   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T07:59:49+00:00   -            
r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap   stable    r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T07:59:51+00:00   -            
39s
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                             Status    Source volume                               Bootable   Resource group   Created                     Catalog Offer
r014-000000b3-0000-4000-8000-0000000000b3   vpct-prod-app-z1-01-boot-snap    pending   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T07:59:49+00:00   -            
r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap   stable    r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T07:59:51+00:00   -            
51s
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                             Status   Source volume                               Bootable   Resource group   Created                     Catalog Offeri
r014-000000b3-0000-4000-8000-0000000000b3   vpct-prod-app-z1-01-boot-snap    stable   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T07:59:49+00:00   -             
r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap   stable   r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T07:59:51+00:00   -             
```
<!-- ev: snaps -->

Wait until both are `stable`. IBM says snapshot creation is asynchronous and a snapshot is `pending` until its data reaches the regional repository. Do not detach a volume until its snapshot is `stable`.

Tag the group and its snapshots:

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:43"
for s in vpct-prod-app-z1-01-boot-snap vpct-prod-app-z1-01-data1-snap; do
  CRN=$(ibmcloud is snapshot $s --output json | jq -r .crn)
  ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
done
```

```text
The tags were attached
The tags were attached
```
<!-- ev: tag -->

## Step 3: Copy the data snapshot to us-south

The copy is made from the target region, with the source snapshot's CRN:

```sh
SRC=$(ibmcloud is snapshot vpct-prod-app-z1-01-data1-snap --output json | jq -r .crn)
ibmcloud target -r us-south -g vpct-lab
ibmcloud is snapshot-create --source-snapshot-crn $SRC --name vpct-dr-app-z1-01-data1-snap --resource-group-name vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:43"
ibmcloud is snapshot vpct-dr-app-z1-01-data1-snap | grep -E '^(Status|Source|Encryption)'
```

```text
Targeted resource group vpct-lab

Switched to region us-south

API endpoint:     https://cloud.ibm.com
Region:           us-south
User:             <redacted>
Account:          <redacted> (<redacted>) <-> 3127753
Resource group:   vpct-lab
Creating snapshot vpct-dr-app-z1-01-data1-snap in resource group vpct-lab under account <redacted> as user <redacted>...

ID                     r006-000000b6-0000-4000-8000-0000000000b6
Name                   vpct-dr-app-z1-01-data1-snap
CRN                    crn:v1:bluemix:public:is:us-south:a/<redacted>::snapshot:r006-000000b6-0000-4000-8000-0000000000b6
Status                 pending
Clones                 Zone   Available   Created

Source volume          ID                                          Name                   Remote Region   CRN                                                                                                                       Resource type
                       r014-000000a2-0000-4000-8000-0000000000a2   -remote-94d920a30198   us-east         crn:v1:bluemix:public:is:us-east-1:a/<redacted>::volume:r014-000000a2-0000-4000-8000-0000000000a2   volume

Backup policy plan     -
Snapshot Copies        -
Bootable               false
Encryption             provider_managed
Encryption key         -
Source Snapshot        ID                                          Name                             Remote Region   CRN                                                                                                                       Resource type
                       r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap   us-east         crn:v1:bluemix:public:is:us-east:a/<redacted>::snapshot:r014-000000b4-0000-4000-8000-0000000000b4   snapshot

Minimum capacity(GB)   20
Size(GB)               1
Source Image           -
Resource group         ID                                 Name
                       0123456789abcdef0123456789abcdef   vpct-lab

Created                2026-10-30T08:00:59+00:00
Captured at            2026-10-30T07:59:54+00:00
Tags                   chapter:43,owner:<your-user-name>,project:vpc-tutorials,series:4
Service Tags           -
Storage Generation     1
Status                 pending
Source volume          ID                                          Name                   Remote Region   CRN                                                                                                                       Resource type
Encryption             provider_managed
Encryption key         -
Source Snapshot        ID                                          Name                             Remote Region   CRN                                                                                                                       Resource type
Source Image           -
76s copy pending
89s copy stable
```
<!-- ev: copy -->

The copy takes time that grows with the volume's size; IBM's example is up to 12.5 hours for a 3 TB volume. The volume here holds a small file system, so the first copy is a full copy of 10 GB.

The source volume uses IBM-managed encryption, so the copy does too. If the source were protected by a customer key, the copy would need a key of your own in us-south.

## Step 4: Restore a volume from the copy

```sh
ibmcloud target -r us-south -g vpct-lab
ibmcloud is volume-create vpct-dr-app-z1-01-data1 general-purpose us-south-1 --snapshot vpct-dr-app-z1-01-data1-snap --resource-group-name vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:43"
ibmcloud is volume vpct-dr-app-z1-01-data1 | grep -E '^(Status|Capacity|Profile|Zone)'
```

```text
Targeted resource group vpct-lab

Switched to region us-south

API endpoint:     https://cloud.ibm.com
Region:           us-south
User:             <redacted>
Account:          <redacted> (<redacted>) <-> 3127753
Resource group:   vpct-lab
Creating volume vpct-dr-app-z1-01-data1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                     r006-000000b7-0000-4000-8000-0000000000b7
Name                                   vpct-dr-app-z1-01-data1
CRN                                    crn:v1:bluemix:public:is:us-south-1:a/<redacted>::volume:r006-000000b7-0000-4000-8000-0000000000b7
Status                                 pending
Attachment state                       unattached
Capacity                               20
IOPS                                   3000
Bandwidth(Mbps)                        393
Profile                                general-purpose
Encryption key                         -
Encryption                             provider_managed
Resource group                         vpct-lab
Created                                2026-10-30T08:01:29+00:00
Zone                                   us-south-1
Health State                           inapplicable
Volume Attachment Instance Reference   -
Source snapshot                        ID                                          Name
                                       r006-000000b6-0000-4000-8000-0000000000b6   vpct-dr-app-z1-01-data1-snap

Active                                 false
Adjustable IOPS                        false
Adjustable Capacity States             attached
Busy                                   false
Tags                                   chapter:43,owner:<your-user-name>,project:vpc-tutorials,series:4
Storage Generation                     1
Status                                 available
Capacity                               20
Profile                                general-purpose
Zone                                   us-south-1
Status                                 available
Capacity                               20
Profile                                general-purpose
Zone                                   us-south-1
```
<!-- ev: restore -->

IBM says restoring creates a new, fully provisioned volume and does not overwrite the parent volume. Data starts to copy at once and performance is reduced until all of it has arrived.

Mounting the volume needs a server in us-south, which the estate builds in series 7. The check here stops at the volume.

## What a snapshot does not do

- It is crash-consistent. It holds what was on disk, not what the guest held in memory.
- It cannot be taken of a volume in a degraded state.
- A consistency group cannot be copied to another zone or region. Copy its member snapshots one by one.
- A consistency group cannot include snapshots of mixed storage generations.
- IBM does not support restoring an instance directly from a consistency group. Restore its volumes separately.

## Next steps

To remove what this chapter built, delete the restored volume and the copy in us-south, then the group and snapshots in us-east. A snapshot being restored cannot be deleted.

```sh
ibmcloud target -r us-south -g vpct-lab
ibmcloud is volume-delete vpct-dr-app-z1-01-data1 -f
ibmcloud is snapshot-delete vpct-dr-app-z1-01-data1-snap -f
ibmcloud target -r us-east -g vpct-lab
ibmcloud is snapshot-consistency-group-delete vpct-prod-app-z1-01-cg -f
ibmcloud is snapshots --resource-group-name vpct-lab
```

```text
Targeted resource group vpct-lab

Switched to region us-south

API endpoint:     https://cloud.ibm.com
Region:           us-south
User:             <redacted>
Account:          <redacted> (<redacted>) <-> 3127753
Resource group:   vpct-lab
Deleting volume vpct-dr-app-z1-01-data1 under account <redacted> as user <redacted>...
OK
Volume vpct-dr-app-z1-01-data1 is deleted.
Deleting snapshot vpct-dr-app-z1-01-data1-snap under account <redacted> as user <redacted>...
OK
Snapshot vpct-dr-app-z1-01-data1-snap is deleted.
Targeted resource group vpct-lab

Switched to region us-east

API endpoint:     https://cloud.ibm.com
Region:           us-east
User:             <redacted>
Account:          <redacted> (<redacted>) <-> 3127753
Resource group:   vpct-lab
Deleting snapshot consistency group vpct-prod-app-z1-01-cg under account <redacted> as user <redacted>...
OK
Deletion request for snapshot consistency group vpct-prod-app-z1-01-cg has been accepted.
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                             Status     Source volume                               Bootable   Resource group   Created                     Catalog Offering Version   Catalog Offering Plan   Storage Generation   Software Attachments
r014-000000b3-0000-4000-8000-0000000000b3   vpct-prod-app-z1-01-boot-snap    deleting   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T07:59:49+00:00   -                          -                       1                    -
r014-000000b4-0000-4000-8000-0000000000b4   vpct-prod-app-z1-01-data1-snap   deleting   r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T07:59:51+00:00   -                          -                       1                    -
```
<!-- ev: teardown -->

Next is chapter 44, VPC Backup.

## Where these come from

- [About Block Storage for VPC snapshots](https://cloud.ibm.com/docs/vpc?topic=vpc-snapshots-vpc-about): snapshots, consistency groups, cross-regional copies, fast restore, limits.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `snapshot-consistency-group-create`, `snapshot-create --source-snapshot-crn`, `snapshots`, `volume-create --snapshot`.
