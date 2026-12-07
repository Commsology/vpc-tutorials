# Sharing files with a VPC file share and replicating it
<!-- evidence: executed -->
<!-- style: v1 -->

Create a zonal file share, mount it on an app server, replicate it to another zone, fail over to the zone replica, and replicate the new source to us-south.

This is chapter 45 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 44 ends. The share is for the app tier: server 01 mounts it. The failover test uses a replica in a second zone of the same VPC, because a replica in us-south has no VPC to mount from until series 7.

By the end you can do six things:

- Create a `dp2` file share and a mount target with a security group.
- Mount the share on a server over NFS.
- Create a replica in another zone.
- Fail over to the replica and read the data on it.
- Create a replica in another region.
- Delete a share and its replicas in the right order.

![The VPC vpct-prod in us-east. After the failover, the file share vpct-prod-app-share-replica in zone us-east-2 is the source. The server vpct-prod-app-z1-01 in zone us-east-1 mounts it through its mount target, and the share is replicated to vpct-dr-app-share-replica in us-south-1.](images/45/file-share-and-replicas.drawio.svg)

[Download the diagram](images/45/file-share-and-replicas.drawio.svg) to open and edit it in draw.io.

The diagram shows the end of Step 7: the first share in us-east-1 has been deleted. Grey labels were built in earlier chapters; bold labels are created here.

1. The security group `vpct-prod-fs-sg` allows inbound TCP 2049 from `vpct-prod-app-sg` and protects the mount target.
2. The share `vpct-prod-app-share-replica` in us-east-2 is the source after the failover, with its mount target `vpct-prod-app-share-replica-mt1` in the subnet `vpct-prod-app-z2`. The first share, `vpct-prod-app-share` in us-east-1, is created, replicated and deleted in Step 7.
3. The server `vpct-prod-app-z1-01` mounts the share over NFS from another zone.
4. The replica `vpct-dr-app-share-replica` in us-south-1 is refreshed on a schedule from the share in us-east-2.

## Terms used in this tutorial

- **Zonal file share**: a file share in one zone, using the `dp2` profile.
- **Mount target**: the network endpoint of a share, built on a virtual network interface.
- **Replica**: a read-only copy of a share in another zone or region, updated on a schedule.
- **Replication schedule**: a cron expression for how often the replica is refreshed. IBM's shortest interval is 15 minutes.
- **Failover**: promoting a replica to a writable share.

## Before you begin

- Chapters 23, 33 and 41 done: `vpct-prod-app-sg`, and `vpct-prod-app-z1-01` running.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | Where |
|---|---|---|
| Security group for the mount target | `vpct-prod-fs-sg` | `vpct-prod` |
| File share | `vpct-prod-app-share` | us-east-1 |
| Its mount target | `vpct-prod-app-share-mt1` | `vpct-prod-app-z1` |
| Zone replica | `vpct-prod-app-share-replica` | us-east-2 |
| Its mount target | `vpct-prod-app-share-replica-mt1` | `vpct-prod-app-z2` |
| Regional replica | `vpct-dr-app-share-replica` | us-south-1 |

## Other options

Where shared files can live (chapter 40 has the table):

| Option | When to pick it | Notes |
|---|---|---|
| Zonal `dp2` share (this chapter) | Many servers need the same files | NFS 4.1 or higher. Replication to another zone or region |
| Regional `rfs` share | Servers in all three zones | Preview. Needs special access. No replica needed |
| Block volume (chapter 41) | One server's own disk | Not shared |
| Object Storage (chapter 46) | Objects over HTTP, not files over NFS | |

## Step 1: Create the security group for the mount target

IBM says the mount target's security group must allow inbound TCP on the NFS port from the servers that mount the share. Use the app group as the remote:

```sh
ibmcloud is security-group-create vpct-prod-fs-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-prod-fs-sg inbound tcp --port-min 2049 --port-max 2049 --remote vpct-prod-app-sg --name app-nfs-in --vpc vpct-prod
```

```text
Creating security group vpct-prod-fs-sg in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-000000c8-0000-4000-8000-0000000000c8
Name             vpct-prod-fs-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-000000c8-0000-4000-8000-0000000000c8
Created          2026-10-30T08:15:46+00:00
VPC              ID                                          Name
                 r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab

Creating rule for security group vpct-prod-fs-sg under account <redacted> as user <redacted>...

ID                     r014-000000c9-0000-4000-8000-0000000000c9
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   2049
Max destination port   2049
Local                  0.0.0.0/0
Name                   app-nfs-in
Remote                 vpct-prod-app-sg
```
<!-- ev: sg -->

## Step 2: Create the share and its mount target

`--initial-owner-uid 1000 --initial-owner-gid 1000` makes the `ubuntu` user the owner of the share's top folder, so that user can write there.

```sh
ibmcloud is share-create --profile dp2 --zone us-east-1 --size 10 --iops 100 --name vpct-prod-app-share --initial-owner-uid 1000 --initial-owner-gid 1000 --resource-group-name vpct-lab --user-tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:45"
ibmcloud is share-mount-target-create vpct-prod-app-share --name vpct-prod-app-share-mt1 \
  --transit-encryption none --access-protocol nfs4 \
  --vni-name vpct-prod-app-share-mt1-vni0 --vni-auto-delete true \
  --subnet vpct-prod-app-z1 --vni-sgs vpct-prod-fs-sg --vpc vpct-prod --resource-group-name vpct-lab
```

```text
Creating file share vpct-prod-app-share in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                 r014-000000ca-0000-4000-8000-0000000000ca
Name                               vpct-prod-app-share
CRN                                crn:v1:bluemix:public:is:us-east-1:a/<redacted>::share:r014-000000ca-0000-4000-8000-0000000000ca
Lifecycle state                    pending
Access control mode                security_group
Accessor binding role              none
Allowed transit encryption modes   ipsec,none
Zone                               us-east-1
Profile                            dp2
Size(GB)                           10
IOPS                               100
User Tags                          chapter:45,owner:<your-user-name>,project:vpc-tutorials,series:4
Encryption                         provider_managed
Mount Targets                      ID                          Name
                                   No mounted targets found.

Resource group                     ID                                 Name
                                   0123456789abcdef0123456789abcdef   vpct-lab

Created                            2026-10-30T08:15:54+00:00
Replication role                   none
Replication status                 none
Replication status reasons         Status code   Status message
                                   -             -

Snapshot count                     0
Snapshot size                      0
Source snapshot                    -
Allowed Access Protocols           nfs4
Availability Mode                  zonal
Bandwidth(Mbps)                    -
Storage Generation                 1
Initial owner                      gid    uid
                                   1000   1000

Mounting target for share r014-000000ca-0000-4000-8000-0000000000ca under account <redacted> as user <redacted>...

ID                          r014-000000cb-0000-4000-8000-0000000000cb
Name                        vpct-prod-app-share-mt1
VPC                         ID                                          Name
                            r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Access control mode         security_group
Resource type               share_mount_target
Virtual network interface   ID                                          Name                           Protocol State Filtering Mode
                            0757-000000cc-0000-4000-8000-0000000000cc   vpct-prod-app-share-mt1-vni0   auto

Lifecycle state             pending
Mount path                  -
Transit Encryption          none
Created                     2026-10-30T08:16:00+00:00
Access Protocol             nfs4
```
<!-- ev: share -->

Read the mount path:

```sh
ibmcloud is share-mount-target vpct-prod-app-share vpct-prod-app-share-mt1
```

```text
Getting mount target ID vpct-prod-app-share-mt1 for share ID vpct-prod-app-share under account <redacted> as user <redacted>...

ID                          r014-000000cb-0000-4000-8000-0000000000cb
Name                        vpct-prod-app-share-mt1
VPC                         ID                                          Name
                            r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Access control mode         security_group
Resource type               share_mount_target
Virtual network interface   ID                                          Name                           Protocol State Filtering Mode
                            0757-000000cc-0000-4000-8000-0000000000cc   vpct-prod-app-share-mt1-vni0   auto

Lifecycle state             stable
Mount path                  10.20.1.17:/249535af_4dd6_4ab8_801d_1ed3a4196f14
Transit Encryption          none
Created                     2026-10-30T08:16:00+00:00
Access Protocol             nfs4
```
<!-- ev: mt -->

## Step 3: Mount the share

Join server 01 to the maintenance group and connect through the bastion, as in chapter 41, Step 3. Replace `<mount-path>` with the path from Step 2:

```sh
sudo apt-get install -y nfs-common
sudo mkdir -p /mnt/share
sudo mount -t nfs4 -o sec=sys <mount-path> /mnt/share
echo "written on vpct-prod-app-z1-01" > /mnt/share/hello.txt
df -h /mnt/share
```

```text
$ sudo apt-get install -y nfs-common
$ sudo mkdir -p /mnt/share
$ sudo mount -t nfs4 -o sec=sys 10.20.1.17:/249535af_4dd6_4ab8_801d_1ed3a4196f14 /mnt/share
$ echo "written on vpct-prod-app-z1-01" > /mnt/share/hello.txt
$ df -h /mnt/share
Reading package lists...
Building dependency tree...
Reading state information...
nfs-common is already the newest version (1:2.8.5-1ubuntu1).
Solving dependencies...
0 upgraded, 0 newly installed, 0 to remove and 4 not upgraded.
Filesystem                                        Size  Used Avail Use% Mounted on
10.20.1.17:/249535af_4dd6_4ab8_801d_1ed3a4196f14   11G  384K   10G   1% /mnt/share
```
<!-- ev: mount -->

`-o sec=sys` sets the NFS security flavour. Without it the Ubuntu 26.04 client mounted with `sec=null`, and every write failed with `Permission denied`. The share is mounted without encryption in transit here. IBM says encryption in transit costs performance and needs a benchmark of your workload.

## Step 4: Replicate to another zone

A source share can have one replica only. This step makes the zone replica. The replica in us-south comes in Step 7, from the share that is the source after the failover.

```sh
ibmcloud is share-replica-create --profile dp2 --zone us-east-2 --replication-cron-spec "*/15 * * * *" --source-share vpct-prod-app-share --name vpct-prod-app-share-replica --replica-share-user-tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:45" --resource-group-name vpct-lab
ibmcloud is share vpct-prod-app-share-replica | grep -E '^(Lifecycle|Replication|Latest Sync|Zone)'
```

```text
Creating replica file share vpct-prod-app-share-replica in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                 r014-000000cd-0000-4000-8000-0000000000cd
Name                               vpct-prod-app-share-replica
CRN                                crn:v1:bluemix:public:is:us-east-2:a/<redacted>::share:r014-000000cd-0000-4000-8000-0000000000cd
Lifecycle state                    pending
Access control mode                security_group
Accessor binding role              none
Allowed transit encryption modes   ipsec,none
Zone                               us-east-2
Profile                            dp2
Size(GB)                           10
IOPS                               100
User Tags                          chapter:45,owner:<your-user-name>,project:vpc-tutorials,series:4
Encryption                         provider_managed
Mount Targets                      ID                          Name
                                   No mounted targets found.

Resource group                     ID                                 Name
                                   0123456789abcdef0123456789abcdef   vpct-lab

Created                            2026-10-30T08:16:33+00:00
Latest job                         Job status   Job status reasons
                                   running      -

Replication cron spec              */15 * * * *
Replication role                   replica
Replication status                 initializing
Replication status reasons         Status code   Status message
                                   -             -

Source share                       ID                                          Name                  Resource type
                                   r014-000000ca-0000-4000-8000-0000000000ca   vpct-prod-app-share   share

Snapshot count                     0
Snapshot size                      0
Source snapshot                    -
Allowed Access Protocols           nfs4
Availability Mode                  zonal
Bandwidth(Mbps)                    -
Storage Generation                 1
Initial owner                      gid   uid
                                   0     0

Lifecycle state                    pending
Zone                               us-east-2
Replication cron spec              */15 * * * *
Replication role                   replica
Replication status                 initializing
Replication status reasons         Status code   Status message
Lifecycle state                    stable
Zone                               us-east-2
Replication cron spec              */15 * * * *
Replication role                   replica
Replication status                 active
Replication status reasons         Status code   Status message
{"completed_at":"2026-10-30T08:16:46.000Z","data_transferred":22687,"started_at":"2026-10-30T08:16:45.000Z"}
```
<!-- ev: replica -->

The replica is read-only. Its `Replication status` is `active` after the first sync.

## Step 5: Fail over to the zone replica

```sh
ibmcloud is share-replica-failover vpct-prod-app-share-replica
ibmcloud is share vpct-prod-app-share-replica | grep -E '^(Lifecycle|Replication)'
ibmcloud is share vpct-prod-app-share | grep -E '^(Lifecycle|Replication)'
```

```text
The file share r014-000000cd-0000-4000-8000-0000000000cd failover request was accepted under account <redacted> as user <redacted>...
The file share failover request was accepted.
Lifecycle state                    stable
Replication cron spec              */15 * * * *
Replication role                   replica
Replication status                 failover_pending
Replication status reasons         Status code   Status message
Lifecycle state                    stable
Replication share                  ID                                          Name                          Resource type
Replication role                   source
Replication status                 failover_pending
Replication status reasons         Status code   Status message
```
<!-- ev: failover -->

A failover swaps the roles. The share in us-east-2 becomes the source and the share in us-east-1 becomes its replica.

## Step 6: Mount the new source

Give the new source a mount target in its zone, and read the data from server 01. The mount target subnet must be in the share's zone, us-east-2, which is `vpct-prod-app-z2`:

```sh
ibmcloud is share-mount-target-create vpct-prod-app-share-replica --name vpct-prod-app-share-replica-mt1 \
  --transit-encryption none --access-protocol nfs4 \
  --vni-name vpct-prod-app-share-replica-mt1-vni0 --vni-auto-delete true \
  --subnet vpct-prod-app-z2 --vni-sgs vpct-prod-fs-sg --vpc vpct-prod --resource-group-name vpct-lab
ibmcloud is share-mount-target vpct-prod-app-share-replica vpct-prod-app-share-replica-mt1
```

```text
Mounting target for share r014-000000cd-0000-4000-8000-0000000000cd under account <redacted> as user <redacted>...

ID                          r014-000000ce-0000-4000-8000-0000000000ce
Name                        vpct-prod-app-share-replica-mt1
VPC                         ID                                          Name
                            r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Access control mode         security_group
Resource type               share_mount_target
Virtual network interface   ID                                          Name                                   Protocol State Filtering Mode
                            0767-000000cf-0000-4000-8000-0000000000cf   vpct-prod-app-share-replica-mt1-vni0   auto

Lifecycle state             pending
Mount path                  -
Transit Encryption          none
Created                     2026-10-30T08:17:09+00:00
Access Protocol             nfs4
Getting mount target ID vpct-prod-app-share-replica-mt1 for share ID vpct-prod-app-share-replica under account <redacted> as user <redacted>...

ID                          r014-000000ce-0000-4000-8000-0000000000ce
Name                        vpct-prod-app-share-replica-mt1
VPC                         ID                                          Name
                            r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Access control mode         security_group
Resource type               share_mount_target
Virtual network interface   ID                                          Name                                   Protocol State Filtering Mode
                            0767-000000cf-0000-4000-8000-0000000000cf   vpct-prod-app-share-replica-mt1-vni0   auto

Lifecycle state             stable
Mount path                  10.20.65.6:/a6a4af91_c796_4a37_8093_d2d9147cac17
Transit Encryption          none
Created                     2026-10-30T08:17:09+00:00
Access Protocol             nfs4
mount path: 10.20.65.6:/a6a4af91_c796_4a37_8093_d2d9147cac17
```
<!-- ev: mt2 -->

On server 01:

```sh
sudo mkdir -p /mnt/replica
sudo mount -t nfs4 -o sec=sys <replica-mount-path> /mnt/replica
cat /mnt/replica/hello.txt
echo "written after failover" > /mnt/replica/after.txt
```

```text
$ sudo mkdir -p /mnt/replica
$ sudo mount -t nfs4 -o sec=sys 10.20.65.6:/a6a4af91_c796_4a37_8093_d2d9147cac17 /mnt/replica
$ cat /mnt/replica/hello.txt
$ echo "written after failover" > /mnt/replica/after.txt
written on vpct-prod-app-z1-01
```
<!-- ev: read -->

IBM says a server in another zone can mount a share through a mount target in the share's zone, and that performance can be impacted when the server and the share are in different zones.

## Step 7: Replicate to us-south

A share that has a replica cannot get a second one. Delete the old source in us-east-1, which is now a replica, with its mount target. Then the share in us-east-2 has no replica.

```sh
sudo umount /mnt/share
ibmcloud is share-mount-target-delete vpct-prod-app-share vpct-prod-app-share-mt1 -f
ibmcloud is share-delete vpct-prod-app-share -f
ibmcloud is share vpct-prod-app-share-replica | grep -E '^(Lifecycle|Replication)'
```

```text
$ sudo umount /mnt/share
umount=0
Deleting mounted target vpct-prod-app-share-mt1 for share ID vpct-prod-app-share under account <redacted> as user <redacted>...
OK
Share mount target vpct-prod-app-share-mt1 is deleted.
Deleting file share vpct-prod-app-share under account <redacted> as user <redacted>...
OK
File share vpct-prod-app-share is deleted.
Lifecycle state                    stable
Replication role                   none
Replication status                 none
Replication status reasons         Status code   Status message
```
<!-- ev: delold -->

Run `sudo umount /mnt/share` on server 01. The `ibmcloud` commands run on your computer. Wait until `share-mount-targets` lists no mount target before the `share-delete`. After the delete, the share in us-east-2 can still show `Replication role source` for a short time. Wait until the last command shows `Replication role none`: until then the us-south replica fails with `shares_replica_cannot_be_created`.

Cross-region replication needs an authorization between the file services, and both regions must be in the same account. Look up the share's CRN before you change region, because the name only resolves in the region of the share:

```sh
ibmcloud iam authorization-policy-create is is Editor --source-resource-type share --target-resource-type share
SRC=$(ibmcloud is share vpct-prod-app-share-replica --output json | jq -r .crn)
ibmcloud target -r us-south -g vpct-lab
ibmcloud is share-replica-create --profile dp2 --zone us-south-1 --replication-cron-spec "0 * * * *" --source-share $SRC --name vpct-dr-app-share-replica --replica-share-user-tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:45" --resource-group-name vpct-lab
ibmcloud is share vpct-dr-app-share-replica | grep -E '^(Lifecycle|Replication|Latest Sync|Zone)'
```

```text
Creating authorization policy under account <redacted> as <redacted>...
FAILED
Error response from server. Status code: 409; description: {"trace":"000000000000e5a00000000000000003","status_code":409,"errors":[{"code":"policy_conflict_error","message":"The policy wasn't created because an access policy with identical attributes already exists. Please update the roles in the existing policy (000000d0-0000-4000-8000-0000000000d0), or update the one you're trying to assign to include a different attribute assignment.","details":{"conflicts_with":{"etag":"1-000000000000e5a00000000000000004","policy":{"id":"000000d0-0000-4000-8000-0000000000d0","type":"authorization","subjects":[{"attributes":[{"name":"accountId","value":"<redacted>"},{"name":"serviceName","value":"is"},{"name":"resourceType","value":"share"}]}],"roles":[{"role_id":"crn:v1:bluemix:public:iam::::role:Editor","display_name":"Editor","description":"As an editor, you can perform all platform actions except for managing the account and assigning access policies."}],"resources":[{"attributes":[{"name":"accountId","value":"<redacted>","operator":"stringEquals"},{"name":"serviceName","value":"is","operator":"stringEquals"},{"name":"resourceType","value":"share","operator":"stringEquals"}]}],"href":"https://iam.cloud.ibm.com/v1/policies/000000d0-0000-4000-8000-0000000000d0","created_at":"2026-10-30T06:25:01.845Z","created_by_id":"IBMid-120000A3H9","last_modified_at":"2026-10-30T06:25:01.845Z","last_modified_by_id":"IBMid-120000A3H9","state":"active"}}}}]}.

Targeted resource group vpct-lab

Switched to region us-south

API endpoint:     https://cloud.ibm.com
Region:           us-south
User:             <redacted>
Account:          <redacted> (<redacted>) <-> 3127753
Resource group:   vpct-lab
Creating replica file share vpct-dr-app-share-replica in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                 r006-000000d1-0000-4000-8000-0000000000d1
Name                               vpct-dr-app-share-replica
CRN                                crn:v1:bluemix:public:is:us-south-1:a/<redacted>::share:r006-000000d1-0000-4000-8000-0000000000d1
Lifecycle state                    pending
Access control mode                security_group
Accessor binding role              none
Allowed transit encryption modes   ipsec,none
Zone                               us-south-1
Profile                            dp2
Size(GB)                           10
IOPS                               100
User Tags                          chapter:45,owner:<your-user-name>,project:vpc-tutorials,series:4
Encryption                         provider_managed
Mount Targets                      ID                          Name
                                   No mounted targets found.

Resource group                     ID                                 Name
                                   0123456789abcdef0123456789abcdef   vpct-lab

Created                            2026-10-30T08:21:39+00:00
Latest job                         Job status   Job status reasons
                                   running      -

Replication cron spec              0 * * * *
Replication role                   replica
Replication status                 initializing
Replication status reasons         Status code   Status message
                                   -             -

Source share                       ID                                          Name                          Resource type   Remote
                                   r014-000000cd-0000-4000-8000-0000000000cd   vpct-prod-app-share-replica   share           us-east

Snapshot count                     0
Snapshot size                      0
Source snapshot                    -
Allowed Access Protocols           nfs4
Availability Mode                  zonal
Bandwidth(Mbps)                    -
Storage Generation                 1
Initial owner                      gid   uid
                                   0     0

Lifecycle state                    pending
Zone                               us-south-1
Replication cron spec              0 * * * *
Replication role                   replica
Replication status                 initializing
Replication status reasons         Status code   Status message
Lifecycle state                    stable
Zone                               us-south-1
Latest job                         Job status   Job status reasons
Latest Sync                        Completed At                Data Transferred   Started At
Replication cron spec              0 * * * *
Replication role                   replica
Replication status                 active
Replication status reasons         Status code   Status message
```
<!-- ev: xr -->

If the account already holds the authorization, for example from an earlier run, its creation fails with `policy_conflict_error` (status 409). The existing rule then does the work.

The us-south replica cannot be mounted until a VPC exists there. Series 7 builds one. The check here stops at the replica's state.

## Next steps

To remove what this chapter built, unmount the share on server 01, then delete in this order: the us-south replica, the mount target, the share, the security group. IBM says a share with a mount target, or with a replica operation in progress, cannot be deleted. Deleting a replica takes a moment: right after it, the source share can still fail to delete with `shares_with_replica_cannot_be_deleted`. Wait until `Replication role` shows `none` on the source. Take server 01 out of the maintenance group as in chapter 41, Step 6.

```sh
sudo umount /mnt/replica
ibmcloud target -r us-south -g vpct-lab
ibmcloud is share-delete vpct-dr-app-share-replica -f
ibmcloud target -r us-east -g vpct-lab
ibmcloud is share-mount-target-delete vpct-prod-app-share-replica vpct-prod-app-share-replica-mt1 -f
ibmcloud is share-delete vpct-prod-app-share-replica -f
ibmcloud is security-group-delete vpct-prod-fs-sg -f --vpc vpct-prod
ibmcloud is security-group-target-remove vpct-prod-maint-sg vpct-prod-app-z1-01-vni0 --trt virtual_network_interface --vpc vpct-prod -f
```

```text
$ sudo umount /mnt/replica
umount=0
Targeted resource group vpct-lab

Switched to region us-south

API endpoint:     https://cloud.ibm.com
Region:           us-south
User:             <redacted>
Account:          <redacted> (<redacted>) <-> 3127753
Resource group:   vpct-lab
Deleting file share vpct-dr-app-share-replica under account <redacted> as user <redacted>...
OK
File share vpct-dr-app-share-replica is deleted.
Targeted resource group vpct-lab

Switched to region us-east

API endpoint:     https://cloud.ibm.com
Region:           us-east
User:             <redacted>
Account:          <redacted> (<redacted>) <-> 3127753
Resource group:   vpct-lab
Deleting mounted target vpct-prod-app-share-replica-mt1 for share ID vpct-prod-app-share-replica under account <redacted> as user <redacted>...
OK
Share mount target vpct-prod-app-share-replica-mt1 is deleted.
Replication role                   none
Deleting file share vpct-prod-app-share-replica under account <redacted> as user <redacted>...
OK
File share vpct-prod-app-share-replica is deleted.

Deleting security group vpct-prod-fs-sg under account <redacted> as user <redacted>...
OK
Security group vpct-prod-fs-sg is deleted.
Detaching target vpct-prod-app-z1-01-vni0 from security group vpct-prod-maint-sg under account <redacted> as user <redacted>...
OK
Target vpct-prod-app-z1-01-vni0 is detached.
No file shares found
No file shares found
```
<!-- ev: teardown -->

Next is chapter 46, Object Storage.

## Where these come from

- [About File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about): profiles, mount targets and security groups, replication, limits, cross-zone mounting.
- [Establishing service-to-service authorizations for File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-s2s-auth): the cross-region replication authorization.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `share-create`, `share-mount-target-create`, `share-replica-create`, `share-replica-failover`.
