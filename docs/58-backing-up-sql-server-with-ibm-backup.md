# Backing up and restoring SQL Server with IBM Backup
<!-- evidence: executed -->
<!-- style: v1 -->

Build a Windows server with SQL Server, register it as a source, back up one database, drop it and restore it, and keep the protection group pointed at it.

This is chapter 58 of the series on building a hub-and-spoke IBM Cloud VPC estate. It follows chapter 48, which protected files, and uses the instance, the connection and the connector from chapter 47. The source is a Windows server, `vpct-prod-sql-z1-01`, with the database `vpct_db`.

By the end you can do six things:

- Create a Windows server with SQL Server and reach it over SSH.
- Install the backup agent and register the server and SQL Server as a source.
- Open the ports between the agent and the connector.
- Create a protection group for the database and run a full backup.
- Drop the database, restore it, and check the row count and a checksum.
- Say why the protection group stops protecting a restored database, and fix it.

![In us-east, the Windows server vpct-prod-sql-z1-01 with the database vpct_db and the backup agent exchanges traffic with the connector vpct-prod-brs-dsc-z1-01 on TCP 11117 and 50051. A protection group in the Backup and Recovery instance vpct-brs backs up the database.](images/58/sql-server-backup.drawio.svg)

[Download the diagram](images/58/sql-server-backup.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` and the Backup and Recovery instance at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The Windows server `vpct-prod-sql-z1-01` (10.20.1.6) is created in the subnet `vpct-prod-app-z1`, with SQL Server and the database `vpct_db`. The backup agent is installed and the server is registered as a source.
2. Two security group rules open the data paths: inbound TCP 11117 in `vpct-prod-brs-sg` from `vpct-prod-app-sg`, and inbound TCP 50051 in `vpct-prod-app-sg` from `vpct-prod-brs-sg`.
3. The policy `vpct-brs-sql-7d` and the protection group `vpct-brs-sql-data` back up `vpct_db`, and the restore is named `vpct-brs-sql-restore`. The connector `vpct-prod-brs-dsc-z1-01` (10.20.1.5) and the instance `vpct-brs` come from chapter 47.

## Terms used in this tutorial

- **Source**: a registered host, database or cluster that the service protects.
- **Protection group**: a set of objects on a source, with a policy. Here the object is one database.
- **Object ID**: the number the service gives a database in the source tree. A group names a database by this number.
- **Snapshot**: one backup of one object from one run. A restore needs its ID.
- **Virtual device**: the interface SQL Server writes a backup to when a backup agent takes the backup.

## Before you begin

- Chapters 47 and 48 done as far as the policy: the instance `vpct-brs`, the connection, and the connector `vpct-prod-brs-dsc-z1-01` at `10.20.1.5`, claimed and connected. Set `T`, `GUID` and the connection ID as in chapter 47.
- The estate at series 2, with the bastion and its floating IP (chapter 27), the maintenance group `vpct-prod-maint-sg` and the app security group `vpct-prod-app-sg`.
- An RSA SSH key in the region, here `vpct-lab-rsa-key`, and its private key on your machine.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

A Windows server needs a Windows licence and SQL Server needs its own. IBM's catalogue image bills both per hour while the server runs.

## What this chapter builds

| What | Name |
|---|---|
| Windows server with SQL Server | `vpct-prod-sql-z1-01` |
| Database | `vpct_db` |
| Policy | `vpct-brs-sql-7d` |
| Protection group | `vpct-brs-sql-data` |
| Restore | `vpct-brs-sql-restore` |
| Rules | inbound TCP 50051 in `vpct-prod-app-sg`, inbound TCP 11117 in `vpct-prod-brs-sg`, both from the other group |

## Other options

How to protect SQL Server on a VPC server:

| Option | When to pick it | Notes |
|---|---|---|
| Group of type `kNative` (this chapter), IBM's VDI-based method | One database, restored over the original or to a new place | The agent runs SQL Server native backup commands through the virtual device interface. The SQL error log shows `BACKUP DATABASE` to a virtual device |
| Volume-based group | The whole server | IBM: a volume-based group protects all databases on a server |
| Backup for VPC (chapter 44) | Whole volumes | No database-level restore |

IBM's page "Supported database types for microsoft sql server" lists adapter-based, volume-based, file-based and VDI-based protection for a stand-alone database. It names no SQL Server edition.

## Step 1: Create the Windows server

The catalogue image `ibm-windows-server-2019-full-sqlsvr-2019-amd64-40` is Windows Server 2019 Standard with SQL Server 2019 Web edition. Its minimum boot volume is 250 GB.

The server runs a start-up script. The script installs the OpenSSH server, starts it and writes your public key where Windows reads administrator keys. Save it as `userdata.ps1` with Windows line endings (CRLF), with your public key on the `Set-Content` line:

```powershell
#ps1_sysnative
Start-Transcript -Path C:\userdata.log
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
Set-Service -Name sshd -StartupType Automatic
Start-Service sshd
New-NetFirewallRule -Name sshd -DisplayName 'OpenSSH Server' -Enabled True -Direction Inbound -Protocol TCP -Action Allow -LocalPort 22
Set-Content -Path C:\ProgramData\ssh\administrators_authorized_keys -Value '<public-key>' -Encoding ascii
icacls.exe C:\ProgramData\ssh\administrators_authorized_keys /inheritance:r /grant 'Administrators:F' /grant 'SYSTEM:F'
New-ItemProperty -Path HKLM:\SOFTWARE\OpenSSH -Name DefaultShell -Value 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' -PropertyType String -Force
Stop-Transcript
```

Create the server with a virtual network interface, in the app security group:

```sh
ibmcloud is instance-create vpct-prod-sql-z1-01 vpct-prod us-east-1 bx2-4x16 vpct-prod-app-z1 \
  --image ibm-windows-server-2019-full-sqlsvr-2019-amd64-40 --keys vpct-lab-rsa-key --user-data @userdata.ps1 \
  --boot-volume '{"name": "vpct-prod-sql-z1-01-boot", "volume": {"name": "vpct-prod-sql-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:5", "chapter:58"]}}' \
  --pnac-name vpct-prod-sql-z1-01-nac0 --pnac-vni-name vpct-prod-sql-z1-01-vni0 --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-prod-sql-z1-01-ip0 --pnac-vni-rip-auto-delete true --pnac-vni-sgs vpct-prod-app-sg --resource-group-name vpct-lab
```

```text
Name                                  vpct-prod-sql-z1-01
Status                                pending
Profile                               bx2-4x16
```

<!-- ev: windows-create -->

The bastion's security group allows SSH out only to `vpct-prod-maint-sg`. Add the new server's virtual network interface to that group:

```sh
ibmcloud is security-group-target-add vpct-prod-maint-sg $(ibmcloud is virtual-network-interface vpct-prod-sql-z1-01-vni0 --output json | jq -r .id) --vpc vpct-prod
```

```text
Name            vpct-prod-sql-z1-01-vni0
Resource type   virtual_network_interface
```

<!-- ev: maint-group -->

Without the group, every port on the server answered as closed from the bastion, including the SSH port that was listening, and the server's own firewall made no difference.

## Step 2: Reach the server and create the database

Connect through the bastion. The first start of Windows takes some minutes, so retry until it answers:

```sh
ssh -i <private-key> -o ProxyCommand="ssh -i <private-key> -W %h:%p ubuntu@<bastion-floating-ip>" Administrator@10.20.1.6 hostname
```

```text
vpct-prod-sql-z
```

<!-- ev: ssh -->

SQL Server is installed and running on port 1433. The local `Administrator` has no SQL login, so the first `sqlcmd` fails with `Login failed for user 'VPCT-PROD-SQL-Z\Administrator'`. Add the login in single-user mode. Save this as `login.ps1`, copy it to the server with `scp` and run it with `ssh`:

```powershell
net stop MSSQLSERVER /y
net start MSSQLSERVER /mSQLCMD
sqlcmd -S localhost -E -Q "CREATE LOGIN [VPCT-PROD-SQL-Z\Administrator] FROM WINDOWS; ALTER SERVER ROLE sysadmin ADD MEMBER [VPCT-PROD-SQL-Z\Administrator];"
net stop MSSQLSERVER /y
net start MSSQLSERVER
sqlcmd -S localhost -E -h -1 -Q "SET NOCOUNT ON; SELECT @@VERSION"
```

```text
Microsoft SQL Server 2019 (RTM-CU16) (KB5011644) - 15.0.4223.1 (X64)
	Web Edition (64-bit) on Windows Server 2019 Standard 10.0 <X64> (Build 17763: ) (Hypervisor)
```

<!-- ev: sql-login -->

Create the database with 100,000 rows and read the row count and a checksum:

```sql
CREATE DATABASE vpct_db;
GO
USE vpct_db;
CREATE TABLE dbo.vpct_rows (id INT NOT NULL PRIMARY KEY, val INT NOT NULL, note CHAR(100) NOT NULL);
;WITH n AS (SELECT TOP (100000) ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) AS i FROM sys.all_objects a CROSS JOIN sys.all_objects b)
INSERT INTO dbo.vpct_rows (id, val, note) SELECT i, (i * 7919) % 100003, 'vpct row ' + CAST(i AS VARCHAR(10)) FROM n;
GO
SELECT COUNT(*) AS row_count, CHECKSUM_AGG(CHECKSUM(id, val, note)) AS checksum FROM dbo.vpct_rows;
```

```text
row_count   checksum
----------- -----------
     100000  1620878498
```

<!-- ev: database -->

The database is in the `FULL` recovery model. Keep the two numbers for step 8.

## Step 3: Let the agent and the connector reach each other

The connector's security group has no inbound rule for the agent's data channel. When the agent cannot reach the connector, the backup fails after several minutes (see "What can go wrong"). Open TCP 11117 into the connector from the app group, and TCP 50051 into the server from the connector:

```sh
ibmcloud is security-group-rule-add vpct-prod-brs-sg inbound tcp --port-min 11117 --port-max 11117 --remote vpct-prod-app-sg --vpc vpct-prod
ibmcloud is security-group-rule-add vpct-prod-app-sg inbound tcp --port-min 50051 --port-max 50051 --remote vpct-prod-brs-sg --vpc vpct-prod
```

<!-- ev: ports -->

IBM lists 445, 11113, 11117 and 50051 for a server with an installed agent ([requirements](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-requirements_for_microsoft_sql_server_protection)). With only 50051 into the server and 11117 into the connector, the registration, a full backup, a restore and later runs all worked. Ports 445 and 11113 were opened for one failed run and not needed after it was removed. The ACL of the app subnet allowed all traffic inside the VPC.

## Step 4: Install the backup agent

Download the Windows installer through the CLI and copy it to the server:

```sh
ibmcloud backup-recovery agent-download --xibm-tenant-id $T --platform kWindows --output-file brs-agent.exe
scp -i <private-key> -o ProxyCommand="ssh -i <private-key> -W %h:%p ubuntu@<bastion-floating-ip>" brs-agent.exe Administrator@10.20.1.6:C:/brs-agent.exe
```

```text
Output written to brs-agent.exe
-rw-r--r--  1 user  wheel  21952176  brs-agent.exe
```

<!-- ev: agent-download -->

The download took 4 seconds and the copy through the bastion 47 seconds. On the server, run the installer silently with the service account `LocalSystem`. IBM says to choose it if you are unsure which account to use:

```powershell
Start-Process C:\brs-agent.exe -ArgumentList '/type=onlyagent','/ACCEPTEULA=yes','/verysilent' -Wait
Get-Service CohesityAgent
Get-NetTCPConnection -State Listen -LocalPort 50051
Get-NetFirewallRule -DisplayName 'Cohesity*'
```

```text
Name           Status StartType
CohesityAgent Running Automatic

LocalAddress LocalPort State
::               50051 Listen

DisplayName               Enabled Direction Action
Cohesity Agent Port 50051    True   Inbound  Allow
```

<!-- ev: agent-install -->

The install took 15 seconds. It opens only port 50051 in the Windows firewall.

## Step 5: Register the server and SQL Server

Register the server as a physical source. Then register it again with SQL Server and `forceRegister`:

```sh
ibmcloud backup-recovery protection-source register --environment kPhysical --xibm-tenant-id $T \
  --data-source-connection-id <connection-id> \
  --physical-params '{"endpoint":"10.20.1.6","hostType":"kWindows","physicalType":"kHost"}'
ibmcloud backup-recovery protection-source register --environment kPhysical --xibm-tenant-id $T \
  --data-source-connection-id <connection-id> \
  --physical-params '{"endpoint":"10.20.1.6","hostType":"kWindows","physicalType":"kHost","applications":["kSQL"],"forceRegister":true}'
```

```text
{"id":4619,"environment":"kPhysical"}
{"id":4619,"environment":"kPhysical"}
```

<!-- ev: register -->

Both calls return the source ID 4619. Check that the registration holds the SQL application. Set `TOK` to an IAM token first:

```sh
TOK=$(curl -s -X POST https://iam.cloud.ibm.com/identity/token -H 'Content-Type: application/x-www-form-urlencoded' \
  -d "grant_type=urn:ibm:params:oauth:grant-type:apikey&apikey=$IC_API_KEY" | jq -r .access_token)
curl -s "https://$GUID.us-east.backup-recovery.cloud.ibm.com/irisservices/api/v1/public/protectionSources/registrationInfo?ids=<source-id>" \
  -H "Authorization: Bearer $TOK" -H "X-IBM-Tenant-ID: $T" | jq '.rootNodes[].registrationInfo.registeredAppsInfo'
```

About 40 seconds after the second register, the application showed `authenticationStatus` `kPending`, then `kFinished` with one failed check:

```text
{"checkType":"kCheckServiceLoginsConfig","resultType":"kFail","userMessage":"The account NT AUTHORITY\\SYSTEM for the service Cohesity Agent Service is not a sysadmin of the sql instance(s) MSSQLSERVER."}
```

<!-- ev: registration-fail -->

On this image `NT AUTHORITY\SYSTEM` has a SQL login but is not a sysadmin. Make it one, register again and read the checks:

```powershell
sqlcmd -S localhost -E -Q "ALTER SERVER ROLE sysadmin ADD MEMBER [NT AUTHORITY\SYSTEM];"
```

```text
{"authenticationStatus":"kFinished","checks":[{"checkType":"kAreSQLInstancesRunning","resultType":"kPass"},{"checkType":"kCheckServiceLoginsConfig","resultType":"kPass"},{"checkType":"kIsAgentRunning","resultType":"kPass"},{"checkType":"kCheckSQLDiskSpace","resultType":"kPass"}]}
```

<!-- ev: registration-pass -->

## Step 6: Find the database

The CLI command `protection-source list` with `--output json` fails on this source with an unmarshalling error from the plug-in. Use the API:

```sh
curl -s "https://$GUID.us-east.backup-recovery.cloud.ibm.com/irisservices/api/v1/public/protectionSources?environments=kSQL&allUnderHierarchy=true" \
  -H "Authorization: Bearer $TOK" -H "X-IBM-Tenant-ID: $T" \
  | jq -c '[.. | objects | select(has("protectionSource")) | .protectionSource | select(.environment=="kSQL") | {id,name,t:.sqlProtectionSource.type}]'
```

```text
[{"id":4621,"name":"MS SQL Servers","t":"kRootContainer"},{"id":4622,"name":"MSSQLSERVER","t":"kInstance"},{"id":4629,"name":"MSSQLSERVER/master","t":"kDatabase"},{"id":4625,"name":"MSSQLSERVER/model","t":"kDatabase"},{"id":4624,"name":"MSSQLSERVER/msdb","t":"kDatabase"},{"id":4623,"name":"MSSQLSERVER/DWConfiguration","t":"kDatabase"},{"id":4628,"name":"MSSQLSERVER/DWDiagnostics","t":"kDatabase"},{"id":4627,"name":"MSSQLSERVER/DWQueue","t":"kDatabase"},{"id":4626,"name":"MSSQLSERVER/vpct_db","t":"kDatabase"}]
```

<!-- ev: tree -->

The ID of `vpct_db` is 4626.

## Step 7: Make a policy and a group, and run a full backup

A policy needs a periodic full backup for a SQL Server group. Create a policy with a weekly full, then the group:

```sh
ibmcloud backup-recovery protection-policy create --xibm-tenant-id $T --name vpct-brs-sql-7d --description "daily incremental, weekly full, kept 7 days" \
  --backup-policy '{"regular":{"incremental":{"schedule":{"unit":"Days","daySchedule":{"frequency":1}}},"full":{"schedule":{"unit":"Weeks","weekSchedule":{"dayOfWeek":["Sunday"]}}},"primaryBackupTarget":{"useDefaultBackupTarget":true},"retention":{"unit":"Days","duration":7}}}'
ibmcloud backup-recovery protection-group create --xibm-tenant-id $T --environment kSQL --name vpct-brs-sql-data \
  --policy-id <policy-id> --is-paused \
  --mssql-params '{"protectionType":"kNative","nativeProtectionTypeParams":{"objects":[{"id":4626}],"numStreams":3,"backupSystemDbs":false,"fullBackupsCopyOnly":false,"userDbBackupPreferenceType":"kBackupAllDatabases"}}'
ibmcloud backup-recovery protection-group-run create --id <group-id> --run-type kRegular --xibm-tenant-id $T
ibmcloud backup-recovery protection-group-run list --id <group-id> --xibm-tenant-id $T --include-object-details --output json \
  | jq -c '.runs[0].objects[]|{n:.object.name,a:(.archivalInfo.archivalTargetResults[0]|{status,startTimeUsecs,endTimeUsecs,stats})}'
```

The run lists two objects, the host and the database. A first full backup, run with chapter 48's daily-only policy `vpct-brs-daily-7d` and the ports of step 3 open, ended as:

```text
{"n":"10.20.1.6","a":{"status":"SucceededWithWarning","bytesRead":29486080,"physicalBytesTransferred":1149310,"logicalSizeBytes":150994944}}
{"n":"MSSQLSERVER/vpct_db","a":{"status":"Succeeded","bytesRead":29486080,"physicalBytesTransferred":1149310,"logicalSizeBytes":150994944}}
```

<!-- ev: first-run -->

The database part took 5 seconds and the host part 15. The host's warning reads "Protection Policy vpct-brs-daily-7d does not specify a periodic full backup. VDI backups require a periodic full to be configured in the protection policy." A group with the policy `vpct-brs-sql-7d` ended with both objects as `Succeeded` and no message:

```text
{"n":"10.20.1.6","a":{"status":"Succeeded","bytesRead":25290752}}
{"n":"MSSQLSERVER/vpct_db","a":{"status":"Succeeded","bytesRead":25290752}}
```

<!-- ev: full-policy -->

Check the run list after every `run create`. A request that returned `OK` once started no run, and a second `run create` while a run is active answers `Cannot add a new request`.

## Step 8: Drop the database and restore it

Record the row count and the checksum, then drop the database:

```powershell
sqlcmd -S localhost -E -Q "SELECT COUNT(*), CHECKSUM_AGG(CHECKSUM(id,val,note)) FROM vpct_db.dbo.vpct_rows"
sqlcmd -S localhost -E -Q "ALTER DATABASE vpct_db SET SINGLE_USER WITH ROLLBACK IMMEDIATE; DROP DATABASE vpct_db"
sqlcmd -S localhost -E -Q "SELECT COUNT(*) FROM sys.databases WHERE name='vpct_db'"
```

```text
before      100000  1620878498
dbs_with_name           0
```

<!-- ev: drop -->

Restore it over the original. The snapshot ID is `archivalInfo.archivalTargetResults[0].snapshotId` of the database object in the run:

```sh
cat > rec-sql.json <<EOF
{"recoverAppParams":[{"snapshotId":"<snapshot-id>","targetEnvironment":"kSQL","sqlTargetParams":{"recoverToNewSource":false,"originalSourceConfig":{"overwritingPolicy":"Overwrite","captureTailLogs":false,"withNoRecovery":false}}}],"recoveryAction":"RecoverApps"}
EOF
ibmcloud backup-recovery recovery create --name vpct-brs-sql-restore --snapshot-environment kSQL --xibm-tenant-id $T --mssql-params @rec-sql.json
ibmcloud backup-recovery recovery list --xibm-tenant-id $T --output json | jq -r '.recoveries[]|select(.name=="vpct-brs-sql-restore")|.status'
```

```text
{"id":"8009179080677672:1753125047518:215830","name":"vpct-brs-sql-restore","status":"Running"}
Succeeded
```

<!-- ev: restore -->

The restore took 23 seconds. On the server the count and the checksum are the values from before the drop:

```text
after      100000  1620878498
```

<!-- ev: restore-check -->

## Step 9: Point the group at the restored database

A group names a database by its object ID. The next run after the restore ended as `SucceededWithWarning` with 0 bytes read and listed only the host. No message says why. The source tree still showed ID 4626 for `vpct_db`.

Refresh the source, then read the tree again with the call from step 6. The ID is now 4630:

```sh
curl -s -X POST "https://$GUID.us-east.backup-recovery.cloud.ibm.com/irisservices/api/v1/public/protectionSources/refresh/<source-id>" \
  -H "Authorization: Bearer $TOK" -H "X-IBM-Tenant-ID: $T" -w "http=%{http_code}\n"
```

```text
http=204
[{"id":4630,"name":"MSSQLSERVER/vpct_db"}]
```

<!-- ev: new-id -->

Update the group with the new ID and run again:

```sh
ibmcloud backup-recovery protection-group update --id <group-id> --xibm-tenant-id $T --environment kSQL --name vpct-brs-sql-data \
  --policy-id <policy-id> --is-paused \
  --mssql-params '{"protectionType":"kNative","nativeProtectionTypeParams":{"objects":[{"id":4630}],"numStreams":3,"backupSystemDbs":false,"fullBackupsCopyOnly":false,"userDbBackupPreferenceType":"kBackupAllDatabases"}}'
ibmcloud backup-recovery protection-group-run create --id <group-id> --run-type kRegular --xibm-tenant-id $T
```

The run listed the database and read 29,486,080 bytes:

```text
{"n":"10.20.1.6","a":{"status":"SucceededWithWarning","bytesRead":29486080}}
{"n":"MSSQLSERVER/vpct_db","a":{"status":"Succeeded","bytesRead":29486080}}
```

<!-- ev: repoint -->

IBM says the service refreshes the source tree every four hours and that you can refresh it by hand with the refresh call in the earlier step.

## What can go wrong

- **A backup fails after about six minutes with nothing in the run message.** The SQL error log on the server shows error 3041, "BACKUP failed to complete", and error 18210 with operating system error 995 on the virtual device. The agent's log, `C:\ProgramData\Cohesity\cohesity_windows_agent_service.exe.*`, says the agent is unable to connect to the connector on port 11117. Open the port as in step 3. The service retried the run by itself, and the third attempt succeeded.
- **Every port on the Windows server reads closed from the bastion.** The server's virtual network interface is not in `vpct-prod-maint-sg`.
- **`kCheckServiceLoginsConfig` fails at registration.** `NT AUTHORITY\SYSTEM` is not a sysadmin of the SQL instance.
- **The host ends as `SucceededWithWarning` and mentions a periodic full backup.** The policy has no full backup. Use a policy with one.

## Next steps

To remove what this chapter made, delete in this order and check that nothing is left to bill:

```sh
ibmcloud backup-recovery protection-group delete --id <group-id> --xibm-tenant-id $T --delete-snapshots --force
ibmcloud backup-recovery protection-source registration-delete --id <source-id> --xibm-tenant-id $T --force
ibmcloud backup-recovery protection-policy delete --id <policy-id> --xibm-tenant-id $T --force
ibmcloud is instance-delete vpct-prod-sql-z1-01 -f
```

```text
OK
OK
OK
Deletion request for instance vpct-prod-sql-z1-01 has been accepted.
```

<!-- ev: teardown -->

Deleting the server stops the Windows and SQL Server licences. Then delete the two security group rules from step 3. Chapters 47 and 48 delete the connector, the connection and the instance. Next is chapter 59, Db2 on Linux.

## Where these come from

- [Requirements for Microsoft SQL Server protection](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-requirements_for_microsoft_sql_server_protection): the service account, the ports, the prerequisites.
- [Supported database types for Microsoft SQL Server](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-supported_database_types_for_microsoft_sql_server): the protection methods.
- [Backup Microsoft SQL Server](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-backup_microsoft_sql_server): the backup methods.
- [About Microsoft SQL Server Backup](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-about_microsoft_sql_server_backup): the VDI-based method runs SQL Server native backup commands.
- [Backup Microsoft SQL Server (VDI-based)](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-backup_microsoft_sql_server_vdi-based): the source tree refresh interval, Auto Protect.
- [Generating an IBM Cloud IAM token by using an API key](https://cloud.ibm.com/docs/iam?topic=iam-iamtoken_from_apikey): the token request.
- [Recover Microsoft SQL Server](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-recover_microsoft_sql_server): the recovery options.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): security group rule and instance commands.
