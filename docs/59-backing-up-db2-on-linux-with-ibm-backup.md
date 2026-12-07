# Backing up and restoring Db2 on Linux with IBM Backup
<!-- evidence: executed -->
<!-- style: v1 -->

Build a Red Hat server with Db2, register it with IBM Cloud Backup and Recovery, protect one database, back it up and restore it with the API.

This is chapter 59 of the series on building a hub-and-spoke IBM Cloud VPC estate. It follows chapter 58 and uses the instance, the connection and the connector from chapter 47. The source is a Red Hat Linux server, `vpct-prod-db2-z1-01`, with the database `VPCTDB`.

IBM documents Db2 protection on a VPC server only for the console. Its two Db2 pages give no command line steps. This chapter uses the command line for the server, Db2, the agent and the checks, and the console for the Db2 steps.

By the end you can do seven things:

- Create a Red Hat server that starts in a locked-down subnet.
- Install Db2 Community Edition and make a database ready for backup.
- Install the backup agent and the Db2 connector on the server.
- Register Db2 as a source and protect one database.
- Run a backup and read its result.
- Restore the database through the API when the console's search finds nothing.
- Say which parts of IBM's Db2 pages are unclear.

![The Red Hat server vpct-prod-db2-z1-01 with the database VPCTDB in the app subnet. Its agent works through the connector and the connection vpct-brs-conn to the instance vpct-brs, where the protection group vpct-brs-db2-data runs.](images/59/db2-backup.drawio.svg)

[Download the diagram](images/59/db2-backup.drawio.svg) to open and edit it in draw.io.

Bold labels are created in this chapter. Grey labels were built in chapter 47.

1. The Db2 server, registered as a source.
2. The protection group vpct-brs-db2-data with the policy vpct-brs-daily-7d.

## Terms used in this tutorial

- **Source**: a registered host, database or cluster that the service protects.
- **Data source connection**: the link between your VPC and the service. IBM's Db2 requirements page calls it a "rigel connection" and does not define the word. IBM's "Deploy Data Source Connector" page calls it a "Data Source Connection".
- **Agent**: the Linux backup agent, installed from an RPM. It listens on port 50051.
- **Db2 connector**: a second RPM that adds the Db2 scripts to the agent. The registration fails without it.
- **Protection group**: a set of objects on a source, with a policy. Here the object is one database.
- **Log archive method**: the Db2 setting that says where Db2 archives its transaction logs. `LOGARCHMETH1` is the first of two.

## Before you begin

- Chapters 47 and 48 done: the instance `vpct-brs`, the connection `vpct-brs-conn`, the connector `vpct-prod-brs-dsc-z1-01` claimed and connected, the policy `vpct-brs-daily-7d`, and the rule in `vpct-prod-app-sg` that allows TCP 50051 from the connector.
- The Db2 Community Edition 12.1.5 download, `v12.1.5_linuxx64_server_dec.tar`. IBM's download needs a sign-in with an IBM ID, so you download it yourself and copy it to the server.
- An RSA public key. This account refused an ed25519 key for new keys.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Server | `vpct-prod-db2-z1-01`, Red Hat 9.6, 2 vCPU, 8 GB |
| Db2 instance, database | `db2inst1`, `VPCTDB` |
| Source | `vpct-prod-db2-z1-01` |
| Protection group | `vpct-brs-db2-data` |

## Step 1: Create the server and open the way for it

A Red Hat server in the app subnet failed to start in this estate. Its status went to `failed` with `cannot_start_compute` after about nine minutes. The same image started in about 80 seconds in a VPC with the default allow-all network ACL. The cause was the subnet's network ACL: it did not allow traffic to IBM's private service ranges, `161.26.0.0/16` and `166.8.0.0/14`. IBM's page for a first Red Hat server names only security group rules. Opening the TCP and UDP ports on its list was not enough.

Add four rules to the app ACL, both directions to both ranges, before its `deny-all` rules:

```sh
ACL=$(ibmcloud is network-acl vpct-prod-app-acl --output json)
DI=$(echo "$ACL" | jq -r '.rules[]|select(.name=="deny-all-in")|.id')
DO=$(echo "$ACL" | jq -r '.rules[]|select(.name=="deny-all-out")|.id')
for R in 161.26.0.0/16 166.8.0.0/14; do
  ibmcloud is network-acl-rule-add vpct-prod-app-acl allow outbound all 10.20.0.0/16 $R --name allow-ibm-out-${R%%.*} --before-rule-id $DO
  ibmcloud is network-acl-rule-add vpct-prod-app-acl allow inbound all $R 10.20.0.0/16 --name allow-ibm-in-${R%%.*} --before-rule-id $DI
done
```

Make an IBM key from your RSA public key. Write a cloud-config file that adds a login user, because the stock image accepts no key for `root` or `cloud-user`:

```yaml
#cloud-config
users:
  - name: vpct
    groups: wheel
    sudo: "ALL=(ALL) NOPASSWD:ALL"
    shell: /bin/bash
    ssh_authorized_keys:
      - <your RSA public key>
```

Create the server:

```sh
ibmcloud is instance-create vpct-prod-db2-z1-01 vpct-prod us-east-1 bx2-2x8 vpct-prod-app-z1 \
  --image ibm-redhat-9-6-minimal-amd64-14 --keys <key-name> --user-data @db2-userdata.yaml \
  --boot-volume '{"name": "vpct-prod-db2-z1-01-boot", "volume": {"name": "vpct-prod-db2-z1-01-boot-vol", "profile": {"name": "general-purpose"}}}' \
  --pnac-name vpct-prod-db2-z1-01-nac0 --pnac-vni-name vpct-prod-db2-z1-01-vni0 --pnac-vni-ein true --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-prod-db2-z1-01-ip0 --pnac-vni-rip-auto-delete true --pnac-vni-sgs vpct-prod-app-sg \
  --resource-group-name vpct-lab
```

The bastion can open SSH only to servers in `vpct-prod-maint-sg`. Add the server's network interface to it:

```sh
VNI=$(ibmcloud is instance vpct-prod-db2-z1-01 --output json | jq -r '.primary_network_attachment.virtual_network_interface.id')
ibmcloud is security-group-target-add vpct-prod-maint-sg $VNI
DB2HOST=$(ibmcloud is instance vpct-prod-db2-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
ssh -J ubuntu@$BASTION vpct@$DB2HOST 'cat /etc/redhat-release; nproc; free -g | sed -n 2p'
```

The server reached `running` in about 80 seconds after the ACL rules were in place. The login shows Red Hat Enterprise Linux release 9.6, 2 CPUs and 7 GB of memory.

`ssh`, `scp` and `rsync` with `-J` all work as written in this chapter. Two things can stop the first login:

- `ssh` accepts a new host key only after you confirm it. Without a terminal to answer on, the login fails with `Host key verification failed`.
- `ssh` offers every key in your agent, and the bastion drops the connection after six refused keys: `Too many authentication failures`. The `-i` and `-o IdentitiesOnly=yes` options apply to the final server only, not to the jump host. Put them in an SSH config file, where both connections read them (`~/.ssh/config`, or a file you pass with `-F`). This block applies to every host:

```text
Host *
  IdentitiesOnly yes
  IdentityFile ~/.ssh/<your-key>.pub
```

## Step 2: Install Db2 and make a database

Copy the tar to the server. A resumable copy survives a dropped connection:

```sh
rsync --partial --append-verify -e "ssh -J ubuntu@$BASTION" v12.1.5_linuxx64_server_dec.tar vpct@$DB2HOST:/home/vpct/
ssh -J ubuntu@$BASTION vpct@$DB2HOST 'sha256sum v12.1.5_linuxx64_server_dec.tar'
```

The checksum is `2fb012e5739e51583eabb6fa1af3737c70928f7b1c9ecdbd3fc99db848215a0e`. Unpack the tar and run Db2's own check. On CentOS Stream 9 the check refuses the distribution; on Red Hat 9.6 it passes the distribution and lists missing packages:

```sh
sudo mkdir -p /opt/db2src && sudo tar -xf v12.1.5_linuxx64_server_dec.tar -C /opt/db2src
sudo dnf -y install perl kernel-headers kernel-devel NetworkManager-config-server m4 net-tools gcc-c++ cpp gcc libaio libstdc++.i686 pam.i686 ksh
sudo dnf -y install "kernel-devel-$(uname -r)" "kernel-headers-$(uname -r)"
cd /opt/db2src/server_dec && sudo ./db2prereqcheck -v 12.1.5.0
```

After the packages the check passes for the server. It still reports a missing `patch` package for the pureScale feature, which this chapter does not use.

Create the users with locked passwords, so no password goes in a file. Copy the sample response file from the tar and set `LIC_AGREEMENT` to `ACCEPT`, `DB2_INST.ENABLE_SHARED_GROUP` to `NO`, and remove the two password lines:

```sh
sudo groupadd db2iadm1; sudo groupadd db2fsdm1
sudo useradd -g db2iadm1 -m db2inst1; sudo useradd -g db2fsdm1 -m db2sdfe1
sudo passwd -l db2inst1; sudo passwd -l db2sdfe1
sudo cp /opt/db2src/server_dec/db2/linuxamd64/samples/db2server.rsp /root/db2server.rsp
sudo sed -i -e 's/^LIC_AGREEMENT .*/LIC_AGREEMENT = ACCEPT/' -e 's/^DB2_INST.ENABLE_SHARED_GROUP .*/DB2_INST.ENABLE_SHARED_GROUP = NO/' -e '/^DB2_INST.PASSWORD/d' -e '/^DB2_INST.FENCED_PASSWORD/d' /root/db2server.rsp
cd /opt/db2src/server_dec && sudo ./db2setup -c -r /root/db2server.rsp && sudo ./db2setup -r /root/db2server.rsp
sudo /opt/ibm/db2/V12.1/adm/db2licm -l
```

The check `-c` ends with "db2setup validated the response file successfully". The install ends with "The execution completed successfully". The licence list shows Db2 Community Edition, licence type Community, a maximum of 8 GB of memory and 4 cores.

Create the database and a table, and note the row count. As `db2inst1`, with the SQL in files because the shell mangles the quotes:

```sh
sudo su - db2inst1 -c 'db2 create database vpctdb'
sudo su - db2inst1 -c 'db2 connect to vpctdb && db2 "create table orders (id int not null primary key, item varchar(40))"'
# insert.sql: insert into orders with t(n) as (select 1 from sysibm.sysdummy1 union all select n+1 from t where n<1000) select n, 'item-' || varchar(n) from t;
sudo su - db2inst1 -c 'db2 -tvf insert.sql'
```

The count is 1000.

IBM's Db2 planning page asks for `TRACKMOD YES`, `LOGARCHMETH1` set to a path, and an offline backup, because the database goes into BACKUP PENDING after the change:

```sh
sudo mkdir -p /db2/archlogs /db2/backup && sudo chown -R db2inst1:db2iadm1 /db2
sudo su - db2inst1 -c 'db2 update db cfg for vpctdb using LOGARCHMETH1 DISK:/db2/archlogs TRACKMOD YES'
sudo su - db2inst1 -c 'db2 backup db vpctdb to /db2/backup'
sudo su - db2inst1 -c 'db2stop force; db2start; db2 activate db vpctdb'
```

A connection before the backup fails with SQL1116N, "BACKUP PENDING". The backup ends with "Backup successful". After the restart `get db cfg` shows `LOGARCHMETH1 = DISK:/db2/archlogs/` and `TRACKMOD = YES`.

## Step 3: Install the agent and the Db2 connector

Download the agent and install it. The minimal Red Hat image has no `lsof` or `wget`, and the RPM refuses to install without them:

```sh
ibmcloud backup-recovery agent-download --xibm-tenant-id $T --platform kLinux --linux-params-package-type kRPM --output-file brs-agent.rpm
scp -J ubuntu@$BASTION brs-agent.rpm vpct@$DB2HOST:/tmp/
ssh -J ubuntu@$BASTION vpct@$DB2HOST 'sudo dnf -y install lsof wget; sudo rpm -Uvh /tmp/brs-agent.rpm; sudo systemctl is-active cohesity-agent; sudo ss -ltn | grep -E "50051|59999"'
```

The service is active, and the agent listens on 50051 and 59999.

The agent alone is not enough. IBM's planning page lists a separate Db2 connector RPM and Java 1.8.0_382 or later. In the console, step 2 of the registration (Step 4) has a **Download Backup Agent** link. Choose the agent **DB2** and the type **RPM**:

![The Download Agents dialog with Agent set to DB2 and Type set to RPM.](images/59/download-agents-db2.png)

The file is `cohesity-db2-connector-7.3.13-1.x86_64.rpm`, 260,468,329 bytes. Copy it to the server and install it with Java:

```sh
ssh -J ubuntu@$BASTION vpct@$DB2HOST 'sudo dnf -y install java-1.8.0-openjdk-headless; java -version 2>&1 | head -1; sudo rpm -ivh /tmp/cohesity-db2-connector-7.3.13-1.x86_64.rpm; ls /opt/cohesity/db2/scripts | head -3'
```

Java 1.8.0_504 installed. The connector installs under `/opt/cohesity/db2`, with its scripts in `/opt/cohesity/db2/scripts`.

## Step 4: Register Db2 as a source

In the console of the Backup and Recovery instance, open the dashboard with **Launch dashboard**. Sign in again if the console asks. Then open **Data Protection**, then **Sources**, and click **Register Source**:

![The Select Source dialog with DB2 selected and the list of what a Db2 registration needs.](images/59/select-source.png)

Click **Start Registration**. Step 1 offers two connection types. **Direct** runs on the source and asks for a Connector Agent, a list that was empty. **External Data Source** uses a dedicated connector:

![Step 1 of Register DB2 with the connection type Direct selected and an empty Connector Agent field.](images/59/register-connection-direct.png)

Choose **External Data Source**, choose the connection `vpct-brs-conn` from the list, and click **Continue**:

![Step 1 with External Data Source selected and the connection vpct-brs-conn in the list.](images/59/register-connection-external.png)

Step 2 asks for the server's details. Enter the name `vpct-prod-db2-z1-01`, the address `10.20.1.10`, the user `db2inst1` and the profile path `/home/db2inst1/sqllib/db2profile`:

![Step 2 of Register DB2 with the name, the Linux host type, the address 10.20.1.10 and the username db2inst1 filled in.](images/59/register-source-details.png)

**Optional Settings** holds the install path of the Db2 connector, which defaults to `/opt/cohesity/db2/scripts`, and a switch for Kerberos:

![Step 2 scrolled down: the profile path, and Optional Settings with the Datasource Agent Installation Path and the Use Kerberos Authentication switch.](images/59/register-source-optional.png)

Click **Complete**. Without the Db2 connector installed, the console shows `[kScriptNotFound]: Could not find /opt/cohesity/db2/scripts/discover-source.sh` and registers nothing. With it, the source appears under **DB2 (1)**:

![The Sources page with one Db2 source, vpct-prod-db2-z1-01, not yet protected.](images/59/sources-registered.png)

The hierarchy of instance and database was in the Protect dialog about two minutes after registration. The source's own **Objects** tab still listed one object.

## Step 5: Protect the database

Open **Data Protection**, then **Protection**. Click **Protect**, then **Databases**, then **DB2**. In **Add Objects**, choose the registered source. The tree shows the source, the instance `db2inst1` and the database `VPCTDB`. Ticking the database ticks the instance and the source too:

![Add Objects with the source, db2inst1 and VPCTDB all ticked and a count of one database.](images/59/protect-add-objects.png)

Name the group `vpct-brs-db2-data` and choose the policy `vpct-brs-daily-7d`:

![New Protection with Add Objects, Protection Group and Policy complete: source vpct-prod-db2-z1-01, group vpct-brs-db2-data, policy vpct-brs-daily-7d.](images/59/protect-new-protection.png)

**More Options** opens the group's settings. **Additional Settings** shows Log Archival Disabled, Database State Online, End Date Never, 16 backup streams and Medium priority. Leave them as they are:

![Additional Settings of the new protection: Log Archival Disabled, Database State Online, End Date Never, 16 backup streams, Priority Medium and the backup completion objective.](images/59/protect-additional-settings.png)

Click **Protect**. The console says "Protection Group successfully created". The group started its first run on its own.

## Step 6: Run a backup and read the result

A group's row menu has **Run Now**, **Pause Future Runs**, **Edit** and **Delete**:

![The row menu of the protection group with Run Now, Pause Future Runs, Edit, Delete and Export to CSV.](images/59/protection-row-menu.png)

**Run Now** opens a dialog with one Backup entry:

![The Run Now dialog for vpct-brs-db2-data with the policy vpct-brs-daily-7d and one Backup entry.](images/59/run-now.png)

While a run is active, the console refuses another: "Protection group can only have one active backup run at a time".

The first attempt of the run failed. The connector log on the server shows `Failed exists check for path ... Cause: kTransportError`. The Db2 server could not reach the connector on the data channel. Chapter 58 found the same for SQL Server. Open TCP 11117 into the connector's security group, from the app group only:

```sh
ibmcloud is security-group-rule-add vpct-prod-brs-sg inbound tcp --port-min 11117 --port-max 11117 --remote vpct-prod-app-sg --vpc vpct-prod
```

The retry ran about 90 seconds later. It took 2 minutes 52 seconds and read 165.3 MiB. The console shows the run as succeeded:

![The Protection page with one succeeded run and the group vpct-brs-db2-data, met backup completion objective.](images/59/protection-succeeded.png)

The group's page shows the run as a Full backup of 13 minutes 53 seconds from the first attempt's start, with 165.3 MiB read:

![The group details page with one Full run on 7 November, 13m 53s, 165.3 MiB read.](images/59/group-runs.png)

The run details list the source with its 165.3 MiB, and `VPCTDB` with no figures of its own:

![The run details: Succeeded, 13m 53s, the source vpct-prod-db2-z1-01 with 165.3 MiB read and VPCTDB with dashes.](images/59/run-details.png)

Read the run with the command line. The plug-in lists the group, with the environment `kDB2`, and its run:

```sh
ibmcloud backup-recovery protection-group list --xibm-tenant-id $T --output json | jq -c '.protectionGroups[]|{id,name,env:.environment}'
ibmcloud backup-recovery protection-group-run list --id <group-id> --xibm-tenant-id $T --include-object-details --output json | jq -c '.runs[0].objects[]|{n:.object.name,a:(.archivalInfo.archivalTargetResults[0]|{status,stats})}'
```

The source object shows `Succeeded` and `bytesRead` 173277184. The `VPCTDB` object shows no archival result.

## Step 7: Change the data, then restore

Delete rows and check the count changed:

```sh
sudo su - db2inst1 -c 'db2 connect to vpctdb && db2 "delete from orders where id > 600" && db2 commit && db2 "select count(*) from orders"'
```

The count was 1000 before the delete and 600 after.

IBM's console steps are **Data protection**, **Recoveries**, **Recover**, **Databases**, **Db2**, then the choice of backup. In both runs the **Recover** search found no backup, for the text `VPCTDB`, for the host's name and for `*`, with the source filter and with a date range that held the backup. The search page, **New Recovery**, asks for two things. One call, `search/protected-objects`, returns the host. The other, `search/indexed-objects` for Db2 objects, returned `null`, and the page shows the second one. The backup's snapshot belongs to the host object, a `kDB2Cluster`, with `indexingStatus` `Done`. The database object has no snapshot of its own. The plug-in agrees: `object-snapshots-list` for the host object returns the snapshot and for the database object returns none.

The plug-in's `recovery create` has no Db2 options. The service's API does. Find the host object and its snapshot, then post the recovery with the IAM token and the tenant ID:

```sh
ibmcloud backup-recovery protected-objects-search --xibm-tenant-id $T --search-string vpct --output json | jq -c '.objects[0]|{id,name,objectType}'
ibmcloud backup-recovery object-snapshots-list --id <host-object-id> --xibm-tenant-id $T --output json | jq '.snapshots[0]|{id,protectionGroupId,protectionGroupName}'
TOK=$(ibmcloud iam oauth-tokens --output json | jq -r '.iam_token' | sed 's/^Bearer //')
curl -s -X POST -H "Authorization: Bearer $TOK" -H "X-IBM-Tenant-Id: $T" -H "Content-Type: application/json" \
  "https://<instance-guid>.us-east.backup-recovery.cloud.ibm.com/v2/data-protect/recoveries" -d '{
  "name": "vpct-restore-1",
  "snapshotEnvironment": "kDB2",
  "db2Params": {
    "recoveryAction": "RecoverObjects",
    "recoverDB2Params": {
      "recoverToNewSource": false,
      "snapshots": [{
        "snapshotId": "<snapshot id>",
        "protectionGroupId": "<group id>",
        "protectionGroupName": "vpct-brs-db2-data",
        "objectInfo": {"id": <host-object-id>},
        "objects": [{"objectName": "VPCTDB", "overwrite": true}]
      }]
    }
  }
}'
```

The request needs all of these. Each of these, left out, failed:

- Without `"overwrite": true`, the task failed after 45 seconds with "Database VPCTDB already exits and overwrite is false".
- With `pointInTimeUsecs`, the task failed with "Could not find log backup run for PITR". The group has log archival disabled.
- Without `objects`, the call returned "No objects to restore".

The task with `overwrite` succeeded in 2 minutes 25 seconds. The console lists it, with the earlier failures:

![The Recoveries page with one succeeded recovery task, vpct-restore-8368, and three failed ones.](images/59/recoveries-list.png)

Run the count again:

```sh
sudo su - db2inst1 -c 'db2 connect to vpctdb && db2 "select count(*) from orders"'
```

The count was 1000, the value from before the delete.

## What IBM's Db2 pages do not say

- What a "rigel connection" is. IBM's requirements page asks for an "IBM Cloud VSI cluster" and an active connection attached to it, and does not define either.
- Where the Db2 connector download is. IBM's planning page says to log on to the "IBM Cloud Backup and Recovery Download portal" and links to the "Deploy Data Source Connector" page, which describes no download. It names the file `ibm-db2-connector-<version>.x86_64.rpm`; the console gave `cohesity-db2-connector-7.3.13-1.x86_64.rpm`. The console link is in step 2 of the registration. The command line cannot download it: `agent-download` accepts `--platform kDB2` and then fails with "Failed to get installer filename for host: DB2". The console's own request goes to an older API that accepts only the console session cookie.
- That a Red Hat server needs the ACL rules of Step 1. IBM's page for a first Red Hat server names only security groups.
- That the data channel needs TCP 11117 into the connector's group when the connection type is External Data Source.
- How to recover Db2 when the console's Recover search finds nothing, and any Db2 field of the recovery request. IBM's restore page describes the console only, and starts at **Recover**, **Universal Data Adapter**. The plug-in's `recovery create` has no Db2 option; the API route in Step 7 works.
- How to start a run: **Run Now** in the group's row menu. A new group also runs once on its own.
- That ticking a database in **Add Objects** ticks its instance and source too, and that the run then stores the snapshot against the source.

## Next steps

Delete the group and the source in the console. IBM's steps are the actions menu of the source, then **Unregister**. Then delete the server `vpct-prod-db2-z1-01`.

Chapters 47 and 48 delete the connector, the connection and the instance. Next is chapter 49, a comparison of the backup options.

## Where these come from

- [Planning and preparing for IBM Db2 protection](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-plan-prepare-db2): the connector RPM, Java, `TRACKMOD`, `LOGARCHMETH1` and the ports.
- [Register and manage the IBM Db2 source](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-register-ibm-db2-source): the registration and unregister steps.
- [Requirements for Db2 source registration](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-db2_requirements): the prerequisites and the registration steps.
- [Protect and recover Db2 on an IBM Cloud VSI cluster](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-db2_protect_recover): the protection and recovery steps.
- [Supported software](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-supported_software): the Red Hat versions the agent supports.
- [db2setup](https://www.ibm.com/docs/en/db2/12.1.x?topic=commands-db2setup-install-db2-database-products): the response file install and the `-c` check.
- [How do I deploy an RHEL virtual server instance on a new account](https://cloud.ibm.com/docs/vpc?topic=vpc-troubleshooting-deploying-RHEL-VSI-new-account): the security group rules for a first Red Hat server.
