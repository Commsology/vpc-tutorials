# Backing up and restoring server files with IBM Backup
<!-- evidence: executed -->
<!-- style: v1 -->

Register an app server as a source, back up its data folder in full and incrementally, restore a deleted folder, and see which databases are supported.

This is chapter 48 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 47 ends: the instance, the connection and the connector exist. The source is `vpct-prod-app-z1-01` with its data volume on `/data`.

By the end you can do five things:

- Install the backup agent on a server and register the server as a source.
- Create a protection policy and a file-based protection group.
- Run a full and an incremental backup and read how much each read.
- Restore a deleted folder and check every file against a checksum list.
- Say which databases the service backs up on VPC servers, and which are not proven.

![In us-east, the connector vpct-prod-brs-dsc-z1-01 reaches the backup agent on the server vpct-prod-app-z1-01 over TCP 50051. A protection group in the Backup and Recovery instance vpct-brs backs up the folder /data.](images/48/backup-agent-and-connector.drawio.svg)

[Download the diagram](images/48/backup-agent-and-connector.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` and the Backup and Recovery instance at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The backup agent is installed on `vpct-prod-app-z1-01` and the server is registered as a source.
2. The rule `brs-agent-in` in `vpct-prod-app-sg` allows inbound TCP 50051 from `vpct-prod-brs-sg`, so the connector can reach the agent.
3. The policy `vpct-brs-daily-7d` and the protection group `vpct-brs-app-data` back up the folder `/data`. The instance `vpct-brs`, the connection `vpct-brs-conn` and the connector come from chapter 47.

## Terms used in this tutorial

- **Source**: a registered host, database or cluster that the service protects.
- **Protection policy**: a schedule and a retention rule. A new instance has four: Gold, Silver, Bronze and Basic.
- **Protection group**: a set of objects on a source, with a policy. A file-based group names folders.
- **Run**: one execution of a group. A full run reads everything. An incremental run reads what changed.
- **Snapshot**: here, one backup of one object from one run. It has an ID that a restore needs.

## Before you begin

- Chapter 47 done, with the connector joined to `vpct-brs-conn`. Set `T` and the connection ID as in that chapter.
- Chapter 41 done: `/data` is mounted on `vpct-prod-app-z1-01`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Policy | `vpct-brs-daily-7d` |
| Protection group | `vpct-brs-app-data` |
| Rule in `vpct-prod-app-sg` | inbound TCP 50051 from `vpct-prod-brs-sg` |

## Other options

How to back up files on a server:

| Option | When to pick it | Notes |
|---|---|---|
| File-based group (this chapter) | Folders on a server | An incremental run reads only changes |
| Volume-based group | A whole volume | Reads the whole volume on every run |
| Backup for VPC (chapter 44) | Whole volumes on a schedule, restored as volumes | No file-level restore |
| Snapshots (chapter 43) | One copy now | No schedule |

## Step 1: Let the connector reach the agent

The connector talks to the backup agent on TCP 50051:

```sh
ibmcloud is security-group-rule-add vpct-prod-app-sg inbound tcp --port-min 50051 --port-max 50051 --remote vpct-prod-brs-sg --name brs-agent-in --vpc vpct-prod
```

```text
Creating rule for security group vpct-prod-app-sg under account <redacted> as user <redacted>...

ID                     r014-000000e0-0000-4000-8000-0000000000e0
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   50051
Max destination port   50051
Local                  0.0.0.0/0
Name                   brs-agent-in
Remote                 vpct-prod-brs-sg
```
<!-- ev: rule -->

## Step 2: Install the backup agent

Download the installer through the CLI. The package type must match the server's operating system. The command accepts `kScript`, `kRPM`, `kSuseRPM`, `kDEB` and `kPowerPCRPM`. The Ubuntu image uses `.deb` packages (`kDEB`) and the Red Hat image uses `.rpm` packages (`kRPM`):

```sh
ibmcloud backup-recovery agent-download --xibm-tenant-id $T --platform kLinux --linux-params-package-type kDEB --output-file brs-agent.deb
APP1=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
scp -J ubuntu@$BASTION brs-agent.deb ubuntu@$APP1:/tmp/
ssh -J ubuntu@$BASTION ubuntu@$APP1 'sudo apt-get install -y lsof wget nfs-common && sudo dpkg -i /tmp/brs-agent.deb'
ssh -J ubuntu@$BASTION ubuntu@$APP1 'sudo systemctl is-active cohesity-agent; sudo ss -ltn | grep -E "50051|59999"'
```

```text
...
OK
Output written to brs-agent.deb
Reading package lists...
Building dependency tree...
Reading state information...
lsof is already the newest version (4.99.4+dfsg-2build2).
lsof set to manually installed.
wget is already the newest version (1.25.0-2ubuntu4.4).
wget set to manually installed.
nfs-common is already the newest version (1:2.8.5-1ubuntu1).
Solving dependencies...
0 upgraded, 0 newly installed, 0 to remove and 4 not upgraded.
Selecting previously unselected package cohesity-agent.
(Reading database ... 87535 files and directories currently installed.)
Preparing to unpack /tmp/brs-agent.deb ...
Environment variable COHESITYUSER not defined..Using root User.
Unpacking cohesity-agent (7.3.13-1) ...
Setting up cohesity-agent (7.3.13-1) ...
Using resultant set_env file as: /opt/cohesity/agent/software/crux/bin/set_env.sh
Writing env of this upgrade to: /opt/cohesity/agent/software/crux/bin/set_env.sh
LVM: Using lvs from path: /usr/sbin/lvs
LVM: 2.03.31(2)(2025-02-27)
Adding systemd service
Synchronizing state of cohesity-agent.service with SysV service script with /usr/lib/systemd/systemd-sysv-install.
Executing: /usr/lib/systemd/systemd-sysv-install enable cohesity-agent
Created symlink '/etc/systemd/system/multi-user.target.wants/cohesity-agent.service' → '/usr/lib/systemd/system/cohesity-agent.service'.
Processing triggers for libc-bin (2.43-2ubuntu2.4) ...
active
LISTEN 0      4096               *:50051            *:*   
LISTEN 0      500                *:59999            *:*   
```
<!-- ev: agent -->

IBM lists `lsof` and `wget`, among others, as packages the Linux agent depends on, for Red Hat, SUSE, CentOS, Ubuntu and Debian. On the Red Hat image the install reported `lsof` and `wget` as missing. On the Ubuntu image used here, `lsof`, `wget` and `nfs-common` were already installed. Add whatever the package install reports.

On a Red Hat server, download the agent with `--linux-params-package-type kRPM` and `--output-file brs-agent.rpm`, copy it the same way, and install it with `rpm`. On the minimal Red Hat Enterprise Linux 9.6 image the first install stops with this output:

```text
error: Failed dependencies:
	lsof is needed by cohesity-agent-7.3.13-1.x86_64
	wget is needed by cohesity-agent-7.3.13-1.x86_64
```

Install the two packages, then install the agent again:

```sh
RHEL1=<the Red Hat server's private address>
ssh -J ubuntu@$BASTION vpct@$RHEL1 'sudo dnf -y install lsof wget; sudo rpm -Uvh /tmp/brs-agent.rpm; sudo systemctl is-active cohesity-agent'
```

The agent installs, `cohesity-agent` is `active`, and the server listens on TCP 50051 and 59999. The install prints `WARNING: LVM is not installed. Block based backups will not be allowed.`, because the minimal image has no LVM tools.

The bastion path needs the maintenance group from chapter 27 on the server while you copy and install.

## Step 3: Register the server

```sh
ibmcloud backup-recovery protection-source register --environment kPhysical --xibm-tenant-id $T \
  --data-source-connection-id <connection-id> \
  --physical-params '{"endpoint":"'$APP1'","hostType":"kLinux","physicalType":"kHost"}'
```

```text
...

id                       4616
sourceId                 4616
sourceInfo
                         id               4616
                         environment      kPhysical
                         name             10.20.1.12
                         objectType       kHost
                         osType           kLinux
                         protectionType   kVolume

environment              kPhysical
connectionId             4.4986671595325184e+18
dataSourceConnectionId   4498667159532518598
authenticationStatus     Pending
registrationTimeMsecs    1.793359824463e+12
physicalParams
                         endpoint       10.20.1.12
                         hostType       kLinux
                         physicalType   kHost
```
<!-- ev: register -->

If the command says it cannot find a valid connector, wait a few minutes: the connector had not finished joining. Save the source ID.

## Step 4: Make a policy and a group

```sh
ibmcloud backup-recovery protection-policy create --xibm-tenant-id $T --name vpct-brs-daily-7d --description "daily, kept 7 days" \
  --backup-policy '{"regular":{"incremental":{"schedule":{"unit":"Days","daySchedule":{"frequency":1}}},"primaryBackupTarget":{"useDefaultBackupTarget":true},"retention":{"unit":"Days","duration":7}}}'
ibmcloud backup-recovery protection-group create --xibm-tenant-id $T --environment kPhysical --name vpct-brs-app-data \
  --policy-id <policy-id> --is-paused \
  --physical-params '{"protectionType":"kFile","fileProtectionTypeParams":{"objects":[{"id":<source-id>,"filePaths":[{"includedPath":"/data","skipNestedVolumes":false}]}],"performSourceSideDeduplication":false}}'
```

```text
...

name                        vpct-brs-daily-7d
backupPolicy
                            regular
                                      incremental
                                                            schedule
                                                                       daySchedule
                                                                                     frequency   1

                                                                       unit          Days

                                      primaryBackupTarget
                                                            archivalTargetSettings
                                                                                     targetId     2.841351e+07
                                                                                     targetName   ExtTarget-000000e1-0000-4000-8000-0000000000e1

                                                            targetType               Archival

                                      retention
                                                            duration   1
                                                            unit       Weeks

description                 daily, kept 7 days
version                     0
lastModificationTimeUsecs   1.793359837005091e+15
id                          8009179080677672:1753125047518:213387

...

id                           8009179080677672:1753125047518:213388
name                         vpct-brs-app-data
policyId                     8009179080677672:1753125047518:213387
startTime
                             hour       2
                             minute     0
                             timeZone   America/Los_Angeles

lastModifiedTimestampUsecs   1.79335984883197e+15
sla
                             backupRunType   kIncremental
                             slaMinutes      60

                             backupRunType   kFull
                             slaMinutes      120

isActive                     true
isPaused                     true
environment                  kPhysical
physicalParams
                             fileProtectionTypeParams
                                                        cobmrBackup                      false
                                                        objects
                                                                                         id                                     4616
                                                                                         name                                   10.20.1.12
                                                                                         filePaths
                                                                                                                                includedPath        /data
                                                                                                                                skipNestedVolumes   false

                                                                                         usesPathLevelSkipNestedVolumeSetting   false

                                                        performSourceSideDeduplication   false

                             protectionType             kFile
```
<!-- ev: pg -->

The group is paused, so only the runs you start happen.

## Step 5: Put known files on the volume

On the server, create folders of files and a checksum list:

```sh
sudo mkdir -p /data/docs /data/big
for i in $(seq 1 100); do head -c 2048 /dev/urandom | base64 | sudo tee /data/docs/file$i.txt > /dev/null; done
sudo head -c 3M /dev/urandom | sudo tee /data/big/big.bin > /dev/null
sudo bash -c 'cd /; find /data -type f -exec sha256sum {} + > /root/manifest-before.sha256'
sudo wc -l /root/manifest-before.sha256
```

```text
102 /root/manifest-before.sha256
```
<!-- ev: files -->

## Step 6: Run a full backup, then an incremental one

```sh
ibmcloud backup-recovery protection-group-run create --id <group-id> --run-type kRegular --xibm-tenant-id $T
ibmcloud backup-recovery protection-group-run list --id <group-id> --xibm-tenant-id $T --include-object-details --output json \
  | jq -c '.runs[0].objects[0].archivalInfo.archivalTargetResults[0] | {status, startTimeUsecs, endTimeUsecs, stats}'
```

```text
...

protectionGroupId   8009179080677672:1753125047518:213388
$ ibmcloud backup-recovery protection-group-run list ... (final poll)
{"status":"Succeeded","startTimeUsecs":1793359903476011,"endTimeUsecs":1793359925480159,"stats":{"avgLogicalTransferRateBps":32513,"backupFileCount":106,"bytesRead":3422554,"fileWalkDone":true,"logicalBytesTransferred":3422554,"logicalSizeBytes":3422554,"physicalBytesTransferred":227596,"totalFileCount":106}}
```
<!-- ev: fullrun -->

If the first run starts soon after the registration and stays `Running` with 0 bytes, the backup agent was restarting. This happened when a run began 47 seconds after the registration. Cancel it with the run ID and the archival task ID, wait for the agent to restart, and run again:

```sh
ibmcloud backup-recovery protection-group-run perform-action --id <group-id> --xibm-tenant-id $T --action Cancel \
  --cancel-params '[{"runId":"<run-id>","archivalTaskId":["<archival-task-id>"]}]'
```

Change some files on the server, then run again:

```sh
sudo bash -c 'for i in 1 2 3 4 5; do head -c 2048 /dev/urandom | base64 > /data/docs/new$i.txt; done; head -c 3M /dev/urandom > /data/big/new.bin'
ibmcloud backup-recovery protection-group-run create --id <group-id> --run-type kRegular --xibm-tenant-id $T
```

```text
$ (no file changes) protection-group-run create ... ; the run:
{"status":"Succeeded","startTimeUsecs":1793359964484874,"endTimeUsecs":1793359983486796,"stats":{"avgLogicalTransferRateBps":0,"bytesRead":0,"fileWalkDone":true,"logicalBytesTransferred":0,"logicalSizeBytes":3422554,"physicalBytesTransferred":0,"totalFileCount":106}}
$ (after changing files) protection-group-run create ... ; the run:
{"status":"Succeeded","startTimeUsecs":1793360039492770,"endTimeUsecs":1793360059495018,"stats":{"avgLogicalTransferRateBps":0,"backupFileCount":8,"bytesRead":3159568,"fileWalkDone":true,"logicalBytesTransferred":3159568,"logicalSizeBytes":6582122,"physicalBytesTransferred":0,"totalFileCount":112}}
```
<!-- ev: incrrun -->

A file-based incremental run reads only what changed. A run with no changes reads 0 bytes.

## Step 7: Delete a folder and restore it

On the server, delete `/data/docs`. Then read the snapshot ID of the full run and restore the folder to its original place:

```sh
sudo rm -rf /data/docs
cat > rec.json <<JSON
{"objects":[{"snapshotId":"<snapshot-id>"}],"recoveryAction":"RecoverFiles",
 "recoverFileAndFolderParams":{"filesAndFolders":[{"absolutePath":"/data/docs","isDirectory":true}],"targetEnvironment":"kPhysical",
  "physicalTargetParams":{"recoverTarget":{"id":<source-id>},"restoreToOriginalPaths":true,"overwriteExisting":true,"preserveAttributes":true,"continueOnError":true}}}
JSON
ibmcloud backup-recovery recovery create --name vpct-brs-restore-docs --snapshot-environment kPhysical --xibm-tenant-id $T --physical-params @rec.json
ibmcloud backup-recovery recovery list --xibm-tenant-id $T --output json | jq -r '.recoveries[] | select(.name=="vpct-brs-restore-docs") | .status'
```

```text
$ sudo rm -rf /data/docs
big
hello.txt
lost+found
ls: cannot access '/data/docs': No such file or directory
$ ls /data/docs | wc -l
100
$ ibmcloud backup-recovery recovery create ... ; the recovery status over time:
11:35:15 Succeeded
```
<!-- ev: recoveryall -->

The snapshot ID is the `snapshotId` of `archivalInfo.archivalTargetResults[0]` of the run you restore from. Check the files against the list:

```sh
sudo bash -c 'cd /; grep "/data/docs/" /root/manifest-before.sha256 | sha256sum -c - | grep -c ": OK"'
```

```text
$ sudo bash -c 'cd /; grep "/data/docs/" /root/manifest-before.sha256 | sha256sum -c - | grep -c ": OK"'
100
```
<!-- ev: checksum -->

## Databases on VPC servers

This chapter protects files. For databases, IBM's workload table for VPC servers says:

| Database | Backup on a VPC virtual server | Note |
|---|---|---|
| Microsoft SQL Server | Yes | Needs a Windows server and its licence |
| SAP HANA | Yes | Uses a connector for SAP HANA on the host |
| Db2 | Yes, on Linux only | Needs an active IBM Cloud virtual server cluster and at least one active connection |
| Oracle | No on the workload table, Yes on the supported software page | IBM's pages disagree |

No database is built in this chapter. The series protects SQL Server in chapter 58 and Db2 on Linux in chapter 59.

## Next steps

To remove everything from chapters 47 and 48, delete in this order, and check that nothing is left to bill:

```sh
ibmcloud backup-recovery protection-group delete --id <group-id> --xibm-tenant-id $T --delete-snapshots --force
ibmcloud backup-recovery protection-source registration-delete --id <source-id> --xibm-tenant-id $T --force
ibmcloud backup-recovery data-source-connector delete --connector-id <connector-id> --xibm-tenant-id $T --force
ibmcloud backup-recovery data-source-connection delete --connection-id <connection-id> --xibm-tenant-id $T --force
ibmcloud backup-recovery protection-policy delete --id <policy-id> --xibm-tenant-id $T --force
ibmcloud is instance-delete vpct-prod-brs-dsc-z1-01 -f
ibmcloud resource service-instance-delete vpct-brs -f
```

```text
...
OK
...
OK
...
OK
...
OK
...
OK
Deleting instance vpct-prod-brs-dsc-z1-01 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-brs-dsc-z1-01 has been accepted.
Deleting service instance vpct-brs in resource group vpct-lab under account <redacted> as <redacted>...
FAILED
Error response from server. Status code: 504; description: upstream request timeout.

$ ibmcloud is instances / ibmcloud resource service-instances --service-name backup-recovery (afterwards)
vpct-prod-app-z1-01	running
vpct-prod-app-z1-02	running
vpct-prod-bastion-z1-01	running
vpct-prod-brs-dsc-z1-01	deleting
No service instance found.
```
<!-- ev: teardown -->

The four built-in policies stay with the instance. Delete the temporary files that held the claim token.

Next is chapter 49, a comparison of the backup options.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): security group rule and instance commands.
