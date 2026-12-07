# Returning prod to us-east after a recovery in us-south
<!-- evidence: executed -->
<!-- style: v1 -->

Copy the data back to us-east, reverse the file share replication, move the DNS name back to the us-east balancer, and then remove the recovery servers.

This is chapter 94 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 9, End to end. It starts after chapter 93. Prod runs in us-south. Data written there since the recovery exists only there. This chapter returns it, moves the users back and cleans up.

By the end you can do six things:

- Snapshot the recovery volume and copy the snapshot to us-east.
- Restore a volume from the copy and attach it to the us-east server.
- Reverse the file share replication and fail back.
- Point `app.vpct.internal` back at the us-east balancer.
- Remove the recovery servers and balancer.
- Say which data was written during the recovery, and how you know it came back.

![Two regions, us-south above and us-east below. Data written in us-south comes back to us-east as a snapshot copy and a restored volume, the file share fails back, the DNS record returns to the east balancer, and the recovery servers and balancer are removed.](images/94/failback.drawio.svg)

[Download the diagram](images/94/failback.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate during this chapter. The VPCs, the servers and the balancer were built in earlier chapters; bold labels are created or changed here.

1. The snapshot `vpct-dr-app-z1-01-data1-failback-snap` of the recovery volume.
2. The copy of it in us-east, `vpct-app-z1-01-data1-failback-snap`.
3. The volume `vpct-prod-app-z1-01-data1-failback`, restored from the copy and attached to `vpct-prod-app-z1-01`.
4. The share `vpct-prod-app-share` fails back and becomes the source again; `vpct-dr-app-share-replica` is its replica.
5. The record `app.vpct.internal` points at the east balancer `vpct-prod-app-nlb` again.
6. The recovery group `vpct-dr-prod-web-ig`, server `vpct-dr-prod-app-z1-01` and balancer `vpct-dr-prod-app-nlb` are removed.

## Terms used in this tutorial

- **Failback**: returning production to the primary region.
- **Reverse replication**: making the share that now holds the newest data the source, and the primary share its replica.
- **Split**: separating a replica from its source so it becomes an independent share.
- **Cutback**: changing the DNS record to the primary balancer.

## Before you begin

- Chapters 92 and 93 done: prod runs in us-south, and `app.vpct.internal` points at `vpct-dr-prod-app-nlb`.
- The us-east servers and balancer from the earlier chapters still exist.
- The CLI logged in:

```sh
ibmcloud target -r us-south -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Snapshot of the recovery volume | `vpct-dr-app-z1-01-data1-failback-snap` |
| Copy in us-east | `vpct-app-z1-01-data1-failback-snap` |
| Restored volume | `vpct-prod-app-z1-01-data1-failback` |
| Share | `vpct-prod-app-share` fails back to the source role |

## What the earlier chapters give

- Snapshots copy across regions, one copy per region (chapter 43).
- A file share replica can be made writable by failover and detached by split. The CLI has `share-replica-create`, `share-replica-failover` and `share-replica-split` (VPC CLI reference).
- After a share failover the roles swap: the promoted replica becomes the source and the old source becomes its replica. Step 4 shows it.

## Other options

How to return the data:

| Option | When to pick it | Notes |
|---|---|---|
| Snapshot, copy, restore (this chapter) | Block volumes | Copies the changed blocks only after the first |
| New replica in the other direction | Shares | A replica is created from a source share in the other region |
| Backup and restore | File level | Chapters 47 and 48; the connector is in us-east |

## Step 1: Write something in the recovery region

Make a file that exists only in us-south, so the failback is provable:

```sh
ssh -J <bastion>,<prod-app-server> ubuntu@<dr-server> 'echo "written in us-south $(date -u +%FT%TZ)" | sudo tee /data/failback-test.txt; sync'
```

```text
$ ssh -J <bastion>,<prod-app-server> ubuntu@<dr-server> 'echo "written in us-south $(date -u +%FT%TZ)" | sudo tee /data/failback-test.txt; sync'
written in us-south 2026-11-02T11:11:51Z
```
<!-- ev: s1 -->

## Step 2: Snapshot the volume and copy it

```sh
ibmcloud is snapshot-create --volume vpct-dr-app-z1-01-data1 --name vpct-dr-app-z1-01-data1-failback-snap --resource-group-name vpct-lab
SRC=$(ibmcloud is snapshot vpct-dr-app-z1-01-data1-failback-snap --output json | jq -r .crn)
ibmcloud target -r us-east -g vpct-lab
ibmcloud is snapshot-create --source-snapshot-crn $SRC --name vpct-app-z1-01-data1-failback-snap --resource-group-name vpct-lab
```

The copy is made from the target region with the source snapshot's CRN. Wait for the first snapshot to be `stable` before you copy it.

```text
$ ibmcloud is snapshot-create --volume vpct-dr-app-z1-01-data1 --name vpct-dr-app-z1-01-data1-failback-snap --resource-group-name vpct-lab     (11:11:54)
Name  vpct-dr-app-z1-01-data1-failback-snap
(stable 11:12:22, 28 seconds)
$ ibmcloud is snapshot-create --source-snapshot-crn <crn> --name vpct-app-z1-01-data1-failback-snap --resource-group-name vpct-lab     (us-east, 11:12:27)
Name  vpct-app-z1-01-data1-failback-snap
11:13:03 pending
11:13:16 stable      (49 seconds)
```
<!-- ev: s2 -->

## Step 3: Restore and attach in us-east

```sh
ibmcloud is volume-create vpct-prod-app-z1-01-data1-failback general-purpose us-east-1 --snapshot vpct-app-z1-01-data1-failback-snap --resource-group-name vpct-lab
ibmcloud is instance-volume-attachment-add vpct-prod-app-z1-01-data1-failback-att vpct-prod-app-z1-01 vpct-prod-app-z1-01-data1-failback
ssh -J <bastion> ubuntu@<server> 'sudo mkdir -p /mnt/failback && sudo mount /dev/vde /mnt/failback; cat /mnt/failback/failback-test.txt'
```

```text
$ ibmcloud is volume-create vpct-prod-app-z1-01-data1-failback general-purpose us-east-1 --snapshot vpct-app-z1-01-data1-failback-snap --resource-group-name vpct-lab     (11:13:30)
Name  vpct-prod-app-z1-01-data1-failback   Capacity 10
volume status available
$ ibmcloud is instance-volume-attachment-add vpct-prod-app-z1-01-data1-failback-att vpct-prod-app-z1-01 vpct-prod-app-z1-01-data1-failback     (11:13:48)
Name  vpct-prod-app-z1-01-data1-failback-att   Status attaching
$ ssh -J <bastion> ubuntu@<server> 'sudo mount /dev/vde /mnt/failback; ls /mnt/failback; cat /mnt/failback/failback-test.txt; cd /mnt/failback && sudo sha256sum -c SUMS'
SUMS
failback-test.txt
file1.bin
file2.bin
file3.bin
lost+found
written in us-south 2026-11-02T11:11:51Z
file1.bin: OK
file2.bin: OK
file3.bin: OK
(the device is vde; the original data volume is vdd)
```
<!-- ev: s3 -->

The file written in us-south is on the us-east volume.

A snapshot of a volume that is being written is a crash-consistent copy. A writer added one numbered line to a file on the recovery volume 20 times a second, and the snapshot was taken while it ran. The volume restored in us-east mounted after the file system replayed its journal, held the first 487 lines in order with no torn last line, and all three checksummed files matched. Lines written after the snapshot were not in the copy. The us-east copy restored a volume after its us-south source snapshot had been deleted.

## Step 4: Fail the file share back

Do not create a new replica. After the failover of chapter 92 the original share is already a replica of the recovery share, so fail that one over:

```sh
ibmcloud target -r us-east -g vpct-lab
ibmcloud is share-replica-failover vpct-prod-app-share --fallback-policy fail --timeout 1200
ibmcloud is share vpct-prod-app-share
```

The failover first copies what the recovery share holds, so a file written in us-south a minute earlier is on the us-east share. Afterwards the roles are as they were before chapter 92: `vpct-prod-app-share` is the source and `vpct-dr-app-share-replica` is its replica.

```text
Before the failback (after chapter 92's failover):
$ ibmcloud is share vpct-dr-app-share-replica      replication_role source   replica share vpct-prod-app-share
$ ibmcloud is share vpct-prod-app-share            replication_role replica  source share vpct-dr-app-share-replica
$ echo "written in us-south share ..." | sudo tee /mnt/share/failback-share.txt     (11:14:26, on the recovery server)
$ ibmcloud is share-replica-create --name vpct-app-share-failback-replica --zone us-east-1 --profile dp2 --replication-cron-spec '0 * * * *' --source-share <recovery-share-crn>
Error code: shares_replica_cannot_be_created
Error message: Unable to create share replica for the source share ... The source share either already has a replica or the source_share field contains replica share id
$ ibmcloud is share-replica-failover vpct-prod-app-share --fallback-policy fail --timeout 1200     (11:15:03)
11:15:08 replica failover_pending
11:15:24 source active
$ ls /mnt/share    (on the us-east server)
after.txt
failback-share.txt
hello.txt
$ cat /mnt/share/failback-share.txt
written in us-south share 2026-11-02T11:14:26Z
After the failback:
vpct-prod-app-share            replication_role source   replica share vpct-dr-app-share-replica
vpct-dr-app-share-replica      replication_role replica  source share vpct-prod-app-share
```
<!-- ev: s4 -->

A new replica of the recovery share is refused with `shares_replica_cannot_be_created`, because that share already has a replica.

Stop every writer on the recovery share before the failback. The failback pulls a final copy and then makes the recovery share read-only. A writer that kept writing through the failback had its last write acknowledged as number 861, but the us-east share held only lines 1 to 409, in order and without a torn line. The writes accepted after the final copy were on neither share, and the writes after the switch failed with `Read-only file system`. If `--fallback-policy` is left out, IBM says the system defaults to `split` when the failover fails, which leaves two independent read/write shares ([IBM: Replication failover](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-failover)). This chapter passes `fail`.

## Step 5: Point the name back

```sh
ZONE=$(ibmcloud dns zones --output json | jq -r '.[0].id')
VIP=$(ibmcloud is load-balancer vpct-prod-app-nlb --vpc vpct-prod --output json | jq -r '.private_ips[0].address')
ibmcloud dns resource-record-update $ZONE <record-id> --name app --ipv4 $VIP --ttl 60
ssh -J <bastion> ubuntu@<client> 'getent hosts app.vpct.internal; curl -s http://app.vpct.internal:8080'
```

```text
$ ibmcloud dns resource-record-update <zone-id> A:<record-id> --name app --ipv4 10.20.1.8 --ttl 60     (11:15:54)
Name  app.vpct.internal
TTL   60
east client   11:16:03  10.20.1.8   curl: app served from us-east
dr client     11:16:07  10.20.1.8   curl: app served from us-east
```
<!-- ev: s5 -->

Both clients had the us-east address within 13 seconds of the change.

## Step 6: Remove the recovery servers

```sh
ibmcloud target -r us-south -g vpct-lab
ibmcloud is instance-group-delete vpct-dr-prod-web-ig -f
ibmcloud is load-balancer-delete vpct-dr-prod-app-nlb --vpc vpct-dr-prod -f
ibmcloud is instance-delete vpct-dr-prod-app-z1-01 -f
```

```text
$ ibmcloud is instance-group-delete vpct-dr-prod-web-ig -f      (11:22)
Instance group vpct-dr-prod-web-ig is deleted.
$ ibmcloud is load-balancer-delete vpct-dr-prod-app-nlb -f
Deletion request for load balancer vpct-dr-prod-app-nlb has been accepted.
$ ibmcloud is instance-delete vpct-dr-prod-app-z1-01 -f
Deletion request for instance vpct-dr-prod-app-z1-01 has been accepted.
11:24:37  instances in vpct-dr-prod: vpct-dr-prod-test-z1-01 only; the balancer is gone (about 2 minutes)
Left behind: template vpct-dr-prod-web-tpl-v1; snapshots vpct-dr-app-z1-01-data1-snap and vpct-dr-app-z1-01-data1-failback-snap; the test server.
The restored data volume vpct-dr-app-z1-01-data1 and the app server's boot volume were deleted with the server.
```
<!-- ev: s6 -->

Deleting the group removes its members. Deleting the server removes the volumes attached to it, including the restored data volume, so copy the data first (Step 3). The template, the snapshots and any test server stay until you delete them.

## What can go wrong

- The record returns before the data does. Users in us-east then see old data. Cut back only after Step 3 and 4.
- Writes continue in us-south during the copy. The copy is a point in time; stop writes first.
- You create a new replica of the recovery share. It is refused, because the share already has one. Fail the original share over instead.

## Next steps

Chapter 95 changes the estate through Schematics. The recovery region costs money while it runs. Destroy its firewalls when you are done.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `share-replica-create`, `share-replica-failover`, `share-replica-split`, `volume-create --snapshot`.
- Chapters 43, 45 and 93 of this series.
