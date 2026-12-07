# Recovering the prod tier in the recovery region
<!-- evidence: executed -->
<!-- style: v1 -->

Rebuild the prod app server from its snapshot copy, promote the file share replica, scale an instance group up in vpct-dr-prod, and record the times.

This is chapter 92 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 9, End to end. It starts after chapter 91. The recovery region has a hub and a spoke, and no servers. The data that survives a loss of us-east is a snapshot copy, a file share replica and an image in a bucket. This chapter uses all three.

By the end you can do six things:

- Restore the data volume from the us-south snapshot copy.
- Create the app server in `vpct-dr-prod` and attach the volume.
- Promote the us-south file share replica.
- Create an instance template and an instance group for the web tier in `vpct-dr-prod`.
- Scale the group up and read its members.
- Say what each recovery needed, and how long it took.

![What survives in us-east on the left, and what is rebuilt from it in us-south on the right: a volume from the snapshot copy, an app server, a promoted share replica with a mount target, and an image, template and instance group for the web tier.](images/92/recovering-prod-in-us-south.drawio.svg)

[Download the diagram](images/92/recovering-prod-in-us-south.drawio.svg) to open and edit it in draw.io.

The diagram shows the recovery region at the end of this chapter. The VPC and its subnets were built in chapter 91, and the snapshot copy was made before this chapter; bold labels are created here.

1. The volume `vpct-dr-app-z1-01-data1`, restored from the snapshot copy.
2. The server `vpct-dr-prod-app-z1-01` in `vpct-dr-prod-app-z1`, with the volume attached.
3. The share replica `vpct-dr-app-share-replica`, promoted, and its mount target `vpct-dr-app-share-mt1` in `vpct-dr-prod`.
4. The image `vpct-prod-web-image-v2`, created from the file in the us-east bucket.
5. The template `vpct-dr-prod-web-tpl-v1` and the instance group `vpct-dr-prod-web-ig` of two servers.

## Terms used in this tutorial

- **Recovery time**: the time from the start of the recovery to a working service.
- **Snapshot copy**: a copy of a snapshot kept in another region. Only one copy can exist in each region.
- **Replica**: a file share kept in step with a source share on a schedule. Failover makes it writable.
- **Instance group**: a set of identical servers made from one template. It can add and remove members.

## Before you begin

- Chapter 91 done: `vpct-dr-prod` with its subnets, and the path from the primary.
- In us-east, a data volume on the prod app server with a snapshot, a file share mounted on that server, and the web image exported to a bucket. Chapters 32, 41, 43 and 45 build them. The estate module does not, so build them first or follow the short commands in the next section.
- An IAM authorization from file shares to file shares (Editor). A replica cannot be created without it, and it covers every share in the account. Create it once, and delete it when you finish.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-south -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Data volume | `vpct-dr-app-z1-01-data1`, restored from the copy |
| Server | `vpct-dr-prod-app-z1-01` |
| Share | `vpct-dr-app-share-replica`, promoted |
| Template and group | `vpct-dr-prod-web-tpl-v1`, `vpct-dr-prod-web-ig` |

## What must exist in us-east

- A snapshot of the data volume, copied to us-south with `ibmcloud is snapshot-copy-create`. Only one copy can exist in each region.
- A file share, with a replica in us-south-1. The replica is created in step 2.
- The web image exported to an Object Storage bucket in us-east. An image in us-south is created from that file. A us-east bucket serves a us-south image.

## Other options

How to recover a server in another region:

| Option | When to pick it | Notes |
|---|---|---|
| Volume from a snapshot copy, with a new server (this chapter) | The data and the server are separate | Keeps the boot image of your choice |
| Restore with Backup and Recovery (chapters 47 and 48) | File or database level restore | A connector in the region |
| Rebuild from code and restore data | The estate is code | Chapter 90's module |

## Step 1: Restore the data volume and create the server

The volume from chapter 43 exists. Create the server in the recovery app subnet, and attach it:

```sh
ibmcloud is instance-create vpct-dr-prod-app-z1-01 vpct-dr-prod us-south-1 bx2-2x8 vpct-dr-prod-app-z1 \
  --image ibm-ubuntu-24-04-5-minimal-amd64-2 --keys vpct-dr-lab-key \
  --boot-volume '{"name": "vpct-dr-prod-app-z1-01-boot", "volume": {"name": "vpct-dr-prod-app-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:9", "chapter:92"]}}' \
  --pnac-name vpct-dr-prod-app-z1-01-nic0 --pnac-vni-name vpct-dr-prod-app-z1-01-vni0 \
  --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-dr-prod-app-z1-01-ip0 --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-dr-prod-app-sg --resource-group-name vpct-lab
ibmcloud is instance-volume-attachment-add vpct-dr-app-z1-01-data1-att vpct-dr-prod-app-z1-01 vpct-dr-app-z1-01-data1
```

The volume is created from the snapshot copy first, with `ibmcloud is volume-create vpct-dr-app-z1-01-data1 general-purpose us-south-1 --snapshot vpct-dr-app-z1-01-data1-snap`. The security group `vpct-dr-prod-app-sg` is the recovery app tier's, made as chapter 23 makes the prod one. The volume and the server are in the same zone, us-south-1.

```text
$ ibmcloud is volume-create vpct-dr-app-z1-01-data1 general-purpose us-south-1 --snapshot vpct-dr-app-z1-01-data1-snap ...
Name  vpct-dr-app-z1-01-data1   Capacity 10
$ ibmcloud is instance-create vpct-dr-prod-app-z1-01 vpct-dr-prod us-south-1 bx2-2x8 vpct-dr-prod-app-z1 ...
Name  vpct-dr-prod-app-z1-01   Status pending
$ ibmcloud is instance-volume-attachment-add vpct-dr-app-z1-01-data1-att vpct-dr-prod-app-z1-01 vpct-dr-app-z1-01-data1
Name  vpct-dr-app-z1-01-data1-att   Status attaching
first command 08:18:20, server running and volume available 08:19:06, volume attached 08:19:12 (52 seconds)
```
<!-- ev: s1 -->

On the server, mount the volume and read the checksum list of chapter 41:

```sh
ssh -J <bastion>,<prod-app-server> ubuntu@<server-address> 'sudo mount /dev/vdd /data; ls /data; sudo sha256sum -c /data/SUMS'
```

```text
$ ssh -J <prod-bastion>,<prod-app-server> ubuntu@vpct-dr-prod-app-z1-01 "lsblk; sudo mount /dev/vdd /data; ls /data; sudo sha256sum -c /data/SUMS"
vdd    10G
SUMS
file1.bin
file2.bin
file3.bin
lost+found
file1.bin: OK
file2.bin: OK
file3.bin: OK
(the data volume is vdd)
```
<!-- ev: s2 -->

## Step 2: Promote the file share replica

Create the authorization, then the replica from the source share's CRN, then wait for the first sync:

```sh
ibmcloud iam authorization-policy-create is is Editor --source-resource-type share --target-resource-type share
ibmcloud is share-replica-create --name vpct-dr-app-share-replica --zone us-south-1 --profile dp2 \
  --replication-cron-spec '*/15 * * * *' --source-share <source-share-crn> --resource-group-name vpct-lab
ibmcloud is share vpct-dr-app-share-replica --output json | jq '{replication_status,latest_sync}'
```

Promote it, give it a mount target in `vpct-dr-prod`, and mount it on the new server:

```sh
ibmcloud is share-replica-failover vpct-dr-app-share-replica --fallback-policy fail --timeout 1200
ibmcloud is share-mount-target-create vpct-dr-app-share-replica --name vpct-dr-app-share-mt1 \
  --transit-encryption none --access-protocol nfs4 --vni-name vpct-dr-app-share-mt1-vni --vni-auto-delete true \
  --subnet vpct-dr-prod-app-z1 --vni-sgs vpct-dr-prod-fs-sg --vni-rip-auto-delete true \
  --resource-group-name vpct-lab --vpc vpct-dr-prod
ssh -J <bastion>,<prod-app-server> ubuntu@<server-address> 'sudo mount -t nfs4 -o sec=sys,nfsvers=4.1 <mount-path> /mnt/share'
```

```text
$ ibmcloud iam authorization-policy-create is is Editor --source-resource-type share --target-resource-type share
Authorization policy <policy-id> was created.
Source resource type:      share
Target resource type:      share
Roles:                     Editor

$ ibmcloud is share-replica-create --name vpct-dr-app-share-replica --zone us-south-1 --profile dp2 --replication-cron-spec '*/15 * * * *' --source-share <source-share-crn>
Replication role                   replica
Replication status                 initializing

$ ibmcloud is share vpct-dr-app-share-replica --output json | jq '{replication_status,latest_sync,latest_job}'
{
  "replication_status": "active",
  "latest_sync": { "started_at": "2026-11-02T10:17:59.000Z", "completed_at": "2026-11-02T10:17:59.000Z", "data_transferred": 22675 },
  "latest_job": { "status": "succeeded", "type": "replication_init" }
}

$ ibmcloud is share-replica-failover vpct-dr-app-share-replica --fallback-policy fail --timeout 1200
The file share failover request was accepted.
(10:22:19)  replica  failover_pending
(10:22:57)  source   active

$ ibmcloud is share-mount-target-create vpct-dr-app-share-replica --name vpct-dr-app-share-mt1 --transit-encryption none --access-protocol nfs4 \
    --vni-name vpct-dr-app-share-mt1-vni --vni-auto-delete true --subnet vpct-dr-prod-app-z1 --vni-sgs vpct-dr-prod-fs-sg \
    --vni-rip-auto-delete true --resource-group-name vpct-lab --vpc vpct-dr-prod
Lifecycle state             stable
Mount path                  <mount-target-address>:/<path>

$ ssh -J <bastion>,<prod-app-server> ubuntu@<dr-app-server> 'sudo mount -t nfs4 -o sec=sys,nfsvers=4.1 <mount-path> /mnt/share; df -h /mnt/share; ls /mnt/share; cat /mnt/share/hello.txt'
10.120.1.x:/<path>   11G  384K   10G   1% /mnt/share
hello.txt
written in us-east

$ echo "written in us-south after failover" | sudo tee /mnt/share/after.txt
written in us-south after failover
```
<!-- ev: s3 -->

After the failover the share's replication role is `source`, not `none`. The share is writable. The first sync of the replica ran 22 seconds after it was created, long before the 15-minute schedule. The security group `vpct-dr-prod-fs-sg` allows TCP 2049 in from `vpct-dr-prod-app-sg`.

A failover of a replica that is behind its source copies the missing data first. Ten files of 20 MB were written to the source after the last sync, and the failover was started six seconds later. The failover took 36 seconds, and the promoted share held all ten files with matching checksums. IBM says the source refuses all reads and writes while the final copy is pulled ([IBM: Replication failover](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-failover)).

## Step 3: Scale the web tier

Create a template from the image in us-south and a group of two:

```sh
ibmcloud is instance-template-create vpct-dr-prod-web-tpl-v1 vpct-dr-prod us-south-1 bx2-2x8 vpct-dr-prod-web-z1 \
  --image vpct-prod-web-image-v2 --keys vpct-dr-lab-key \
  --pnac-vni-ein true --pnac-vni-sgs vpct-dr-prod-web-sg --resource-group-name vpct-lab
SUBNETS=$(ibmcloud is subnet vpct-dr-prod-web-z1 --vpc vpct-dr-prod --output json | jq -r .id)
ibmcloud is instance-group-create vpct-dr-prod-web-ig --instance-template vpct-dr-prod-web-tpl-v1 --subnets $SUBNETS --membership-count 2 --resource-group-name vpct-lab
ibmcloud is instance-group-memberships vpct-dr-prod-web-ig
```

The image `vpct-prod-web-image-v2` is created in us-south from the file in the us-east bucket: `ibmcloud is image-create vpct-prod-web-image-v2 --file cos://us-east/<bucket>/<object> --os-name <os-name>`. No copy of the file was needed.

```text
$ ibmcloud is image-create vpct-prod-web-image-v1 --source-volume vpct-prod-web-z1-01-boot   (08:21:00; partially_available 08:28:23)
$ ibmcloud is image-export-job-create vpct-prod-web-image-v1 --bucket vpct-images-nrt92 --format qcow2
vpct-prod-web-image-v1-export  succeeded   (object of 2.8 GB)
$ ibmcloud is image-create vpct-prod-web-image-v2 --file cos://us-east/vpct-images-nrt92/<object> --os-name ubuntu-24-04-amd64   (in us-south, 08:29:08; available 08:36:12)
$ ibmcloud is instance-template-create vpct-dr-prod-web-tpl-v1 bx2-2x8 us-south-1 --image vpct-prod-web-image-v2 --keys vpct-dr-lab-key --pnac-vni-ein true --pnac-vni-sgs vpct-dr-prod-web-sg --subnet vpct-dr-prod-web-z1 --vpc vpct-dr-prod
Name  vpct-dr-prod-web-tpl-v1
$ ibmcloud is instance-group-create vpct-dr-prod-web-ig --instance-template vpct-dr-prod-web-tpl-v1 --subnets <subnet> --membership-count 2   (08:37:01)
Status scaling
$ ibmcloud is instance-group-memberships vpct-dr-prod-web-ig   (08:37:19)
healthy
healthy
$ ibmcloud is instance-group-membership-update vpct-dr-prod-web-ig <membership> --name vpct-dr-prod-web-ig-m1   (and -m2)
```
<!-- ev: s4 -->

Members take names the service makes and carry none of your tags. Rename them with `instance-group-membership-update`, then tag the instance, its virtual network interface and its boot volume.

## Step 4: Record the recovery times

| Step | Time |
|---|---|
```text
Step                                              Clock (2 Nov 2026)         Elapsed
Data volume restored and attached                 08:18:20 to 08:19:12       52 s
Image created in us-south from the us-east file   08:29:08 to 08:36:12       7 min 4 s
Two web servers running                           08:37:01 to 08:37:19       18 s
Replica created, first sync complete              10:17:37 to 10:17:59       22 s
Share promoted (role replica to source)           10:22:19 to 10:22:57       38 s (polled)
Mount target created, share mounted on DR server  10:24:17 to 10:25:59       1 min 42 s
```
<!-- ev: s5 -->

The image took the longest, and it can start only once the exported file exists. With the file already in the bucket, the share and the volume each took under a minute.

## What can go wrong

- The image cannot be created in us-south because it is in a bucket the region does not read.
- The replica is refused with `shares_access_forbidden`. The authorization from file shares to file shares is missing.
- A share failover times out. The replication was not in step.
- A template needs options that a server creation does not. Chapter 36 lists them.
- The network path to the recovery spoke is missing (chapter 91).

## Next steps

Chapter 93 moves users to the recovery region. Leave the servers in place for it.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `share-replica-failover`, `volume-create --snapshot`, `instance-volume-attachment-add`, the instance group commands.
- Chapters 32, 36, 37, 43 and 45 of this series: the sources of the copies.
