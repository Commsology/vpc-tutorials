# Backing up VPC volumes by tag with IBM Backup for VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Authorize the Backup service, create a backup policy that matches servers by a user tag, run one backup, and restore a volume from it.

This is chapter 44 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 43 ends. The target is `vpct-prod-app-z1-01` with its boot volume and its data volume, backed up together as a consistency group.

By the end you can do five things:

- Create the four authorizations the Backup service needs.
- Create a backup policy with a plan that matches resources by tag.
- Tag a server so the policy backs it up.
- Read a backup job and the snapshots it made.
- Restore a volume from a backup.

![In us-east, the backup policy vpct-prod-daily-bp matches the tag backup:vpct-daily on the server vpct-prod-app-z1-01. Each run makes backups of the server's volumes, and a volume, vpct-prod-app-z1-01-data1-restore, is restored from one.](images/44/backup-policy.drawio.svg)

[Download the diagram](images/44/backup-policy.drawio.svg) to open and edit it in draw.io.

The diagram shows `us-east` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The backup policy `vpct-prod-daily-bp` with the plan `vpct-prod-daily-plan` is created. It backs up every server whose user tag matches `backup:vpct-daily`. The four authorizations the service needs are not drawn.
2. The tag `backup:vpct-daily` is attached to the server `vpct-prod-app-z1-01`, so the policy matches it.
3. Each run of the plan backs up the boot volume and the data volume of the server together, as a snapshot consistency group.
4. The volume `vpct-prod-app-z1-01-data1-restore` is created from the backup of the data volume.

## Terms used in this tutorial

- **Backup for VPC**: IBM Cloud's service that makes snapshots on a schedule and deletes them after a retention period.
- **Backup policy**: a set of target tags and one or more plans. A resource whose user tag matches a policy tag is backed up.
- **Backup plan**: a schedule, written as a cron expression, with a retention rule. A policy holds up to four.
- **Backup job**: one run of a plan on one resource.
- **Cron expression**: a schedule of five fields: minute, hour, day of month, month, day of week.

## Before you begin

- Chapters 33, 41 and 43 done: `vpct-prod-app-z1-01` runs with its data volume.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Backup policy | `vpct-prod-daily-bp` |
| Plan | `vpct-prod-daily-plan` |
| Match tag | `backup:vpct-daily` |
| Restored volume | `vpct-prod-app-z1-01-data1-restore` |

## Other options

How to get copies of volumes (chapter 49 compares them all):

| Option | When to pick it | Notes |
|---|---|---|
| Backup for VPC (this chapter) | Scheduled snapshots with automatic deletion | Backups are snapshots made by a policy. They have a retention date |
| Manual snapshots (chapter 43) | One copy now | No schedule and no automatic deletion |
| Backup and Recovery service (chapters 47 and 48) | File-level backups and databases | A separate IBM service |

IBM says backups and snapshots are not a disaster recovery solution: restoring from either is a manual operation that takes time.

## Step 1: Create the authorizations

The Backup service needs access to volumes, snapshots, snapshot consistency groups and servers. IBM gives one rule for each, and says to keep the wildcard `*` so that the scope covers every resource. A narrower scope makes backups fail without an error at creation.

Check what exists first. Another team may have made the same rules:

```sh
ibmcloud iam authorization-policies --output json | jq '.[] | select(.subjects[0].attributes[]?.value=="backup-policy") | {id, roles: [.roles[].display_name]}'
```

```text
{
  "id": "000000b8-0000-4000-8000-0000000000b8",
  "roles": [
    "Editor"
  ]
}
{
  "id": "000000b9-0000-4000-8000-0000000000b9",
  "roles": [
    "Operator"
  ]
}
{
  "id": "000000ba-0000-4000-8000-0000000000ba",
  "roles": [
    "Editor"
  ]
}
{
  "id": "000000bb-0000-4000-8000-0000000000bb",
  "roles": [
    "Editor"
  ]
}
{
  "id": "000000bc-0000-4000-8000-0000000000bc",
  "roles": [
    "Operator"
  ]
}
```
<!-- ev: auth-list -->

Create the four rules from a loop:

```sh
ACCT=$(ibmcloud account show --output json | jq -r .account_id)
mk() {  # name role resource-attribute
cat > bp-$1.json <<JSON
{
 "type": "authorization",
 "subjects": [{"attributes": [
  {"name": "accountId", "value": "$ACCT"},
  {"name": "serviceName", "value": "is"},
  {"name": "resourceType", "value": "backup-policy"}]}],
 "roles": [{"role_id": "crn:v1:bluemix:public:iam::::role:$2"}],
 "resources": [{"attributes": [
  {"name": "accountId", "value": "$ACCT"},
  {"name": "serviceName", "operator": "stringEquals", "value": "is"},
  {"name": "$3", "operator": "stringEquals", "value": "*"}]}]
}
JSON
ibmcloud iam authorization-policy-create --file bp-$1.json
}
mk instance Operator instanceId
mk volume Operator volumeId
mk snapshot Editor snapshotId
mk cgroup Editor snapshotConsistencyGroupId
```

```text
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 000000bd-0000-4000-8000-0000000000bd was created.

ID:                        000000bd-0000-4000-8000-0000000000bd
Source service name:       is
Source service instance:   All instances
Source resource type:      backup-policy
Target service name:       is
Target service instance:   All instances
Roles:                     Operator
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 000000be-0000-4000-8000-0000000000be was created.

ID:                        000000be-0000-4000-8000-0000000000be
Source service name:       is
Source service instance:   All instances
Source resource type:      backup-policy
Target service name:       is
Target service instance:   All instances
Roles:                     Operator
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 000000bf-0000-4000-8000-0000000000bf was created.

ID:                        000000bf-0000-4000-8000-0000000000bf
Source service name:       is
Source service instance:   All instances
Source resource type:      backup-policy
Target service name:       is
Target service instance:   All instances
Roles:                     Editor
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 000000c0-0000-4000-8000-0000000000c0 was created.

ID:                        000000c0-0000-4000-8000-0000000000c0
Source service name:       is
Source service instance:   All instances
Source resource type:      backup-policy
Target service name:       is
Target service instance:   All instances
Roles:                     Editor
```
<!-- ev: auth-create -->

## Step 2: Create the policy and plan

Pick a time a few minutes from now and replace `MM HH` with its minute and hour in UTC. IBM's console labels the cron field "Cron expression (UTC)":

```sh
ibmcloud is backup-policy-create --name vpct-prod-daily-bp \
  --match-tags backup:vpct-daily --match-resource-type instance \
  --included-content boot_volume,data_volumes \
  --plan-name vpct-prod-daily-plan --plan-cron-spec "MM HH * * *" --plan-active \
  --plan-delete-after 1 \
  --resource-group-name vpct-lab
```

```text
Creating backup policy vpct-prod-daily-bp in resource group vpct-lab under account <redacted> as user <redacted>...

ID                    r014-000000c1-0000-4000-8000-0000000000c1
Name                  vpct-prod-daily-bp
CRN                   crn:v1:bluemix:public:is:us-east:a/<redacted>::backup-policy:r014-000000c1-0000-4000-8000-0000000000c1
Status                pending
Plans                 ID                                          Name                   Resource type
                      r014-000000c2-0000-4000-8000-0000000000c2   vpct-prod-daily-plan   backup_policy_plan

Backup tags           backup:vpct-daily
Match resource type   instance
Included Content      boot_volume,data_volumes
Resource group        ID                                 Name
                      0123456789abcdef0123456789abcdef   vpct-lab

Scope                 ID                                 Resource type
                      <redacted>   account

Health State          ok
Created at            2026-10-30T08:02:52+00:00
```
<!-- ev: policy -->

`--match-resource-type instance` backs up the volumes of a server as a consistency group. For that, IBM says the tag goes on the server, not on the volumes. `--plan-delete-after 1` sets the retention to one day: IBM describes the option as the maximum number of days that backups are kept. The job list shows `Auto delete after 30` whatever the plan says; that figure is not the snapshot's retention, and the snapshot has no expiry field of its own.

## Step 3: Tag the server

```sh
CRN=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "backup:vpct-daily" --resource-id "$CRN"
```

```text
The tag was attached
```
<!-- ev: tag-server -->

A user tag is visible account-wide. Tag the policy as well:

```sh
CRN=$(ibmcloud is backup-policy vpct-prod-daily-bp --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:44" --resource-id "$CRN"
```

## Step 4: Wait for the job

IBM says a backup job can start up to 90 minutes after the scheduled time. Until then `backup-policy-jobs` lists no jobs. Allow at least that long.

```sh
ibmcloud is backup-policy-jobs vpct-prod-daily-bp
```

```text
Listing jobs of backup policy vpct-prod-daily-bp under account <redacted> as user <redacted>...
ID                                          Auto delete   Auto delete after   Completed at                Created at                  Job type   Status      Match resource type
r014-000000c3-0000-4000-8000-0000000000c3   true          30                  2026-10-30T08:24:14+00:00   2026-10-30T08:23:15+00:00   creation   succeeded   -
```
<!-- ev: jobs -->

When the status is `succeeded`, list the snapshots the policy made:

```sh
ibmcloud is snapshots --backup-policy vpct-prod-daily-bp --backup-policy-plan vpct-prod-daily-plan
ibmcloud is snapshot-consistency-groups --backup-policy vpct-prod-daily-bp --backup-policy-plan vpct-prod-daily-plan
```

```text
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                                     Status   Source volume                               Bootable   Resource group   Created                     Catalog Offering Version   Catalog Offering Plan   Storage Generation   Software Attachments
r014-000000c4-0000-4000-8000-0000000000c4   vpct-prod-daily-plan-4c9a6760481b-4868   stable   r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T08:23:20+00:00   -                          -                       1                    -
r014-000000c5-0000-4000-8000-0000000000c5   vpct-prod-daily-plan-5bea3d03b8f7-46e2   stable   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T08:23:19+00:00   -                          -                       1                    -
Listing snapshot consistency groups in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
    ID                                          Name                                     Backup policy job   Backup policy plan                          Snapshots count   Lifecycle State   Service Tags                                            Resource group
1   r014-000000c6-0000-4000-8000-0000000000c6   vpct-prod-daily-plan-101d26922314-4387   -                   r014-000000c2-0000-4000-8000-0000000000c2   2                 stable            is.instance:0757_000000a8-0000-4000-8000-0000000000a8   vpct-lab
```
<!-- ev: snaps -->

If a job fails, IBM says the health status code shows why.

## Step 5: Restore a volume from the backup

Restoring creates a new volume and leaves the source untouched:

```sh
SNAP=$(ibmcloud is snapshots --backup-policy vpct-prod-daily-bp --output json | jq -r '.[] | select(.source_volume.name | test("data1")) | .name' | head -1)
ibmcloud is volume-create vpct-prod-app-z1-01-data1-restore general-purpose us-east-1 --snapshot $SNAP --resource-group-name vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:44"
ibmcloud is volume vpct-prod-app-z1-01-data1-restore | grep -E '^(Status|Capacity|Profile)'
```

```text
Creating volume vpct-prod-app-z1-01-data1-restore in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                     r014-000000c7-0000-4000-8000-0000000000c7
Name                                   vpct-prod-app-z1-01-data1-restore
CRN                                    crn:v1:bluemix:public:is:us-east-1:a/<redacted>::volume:r014-000000c7-0000-4000-8000-0000000000c7
Status                                 pending
Attachment state                       unattached
Capacity                               20
IOPS                                   3000
Bandwidth(Mbps)                        393
Profile                                general-purpose
Encryption key                         -
Encryption                             provider_managed
Resource group                         vpct-lab
Created                                2026-10-30T08:26:27+00:00
Zone                                   us-east-1
Health State                           inapplicable
Volume Attachment Instance Reference   -
Source snapshot                        ID                                          Name
                                       r014-000000c4-0000-4000-8000-0000000000c4   vpct-prod-daily-plan-4c9a6760481b-4868

Active                                 false
Adjustable IOPS                        false
Adjustable Capacity States             attached
Busy                                   false
Tags                                   chapter:44,owner:<your-user-name>,project:vpc-tutorials,series:4
Storage Generation                     1
Status                                 available
Capacity                               20
Profile                                general-purpose
```
<!-- ev: restore -->

The restored volume has the same capacity and profile as the original. Its performance is reduced until all the data has copied from the regional repository.

## Next steps

To remove what this chapter built, remove the tag so that no further backups run, delete the policy, then the backups and the restored volume. IBM says deleting a policy deletes its plans, and that existing backups stay until you delete them.

```sh
CRN=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r .crn)
ibmcloud resource tag-detach --tag-names "backup:vpct-daily" --resource-id "$CRN"
ibmcloud is backup-policy-delete vpct-prod-daily-bp -f
ibmcloud is volume-delete vpct-prod-app-z1-01-data1-restore -f
ibmcloud is snapshots --resource-group-name vpct-lab
```

```text
The tag was detached
Deleting backup policy vpct-prod-daily-bp under account <redacted> as user <redacted>...
OK
Deletion request for backup policy vpct-prod-daily-bp has been accepted.
Deleting volume vpct-prod-app-z1-01-data1-restore under account <redacted> as user <redacted>...
OK
Volume vpct-prod-app-z1-01-data1-restore is deleted.
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                                     Status   Source volume                               Bootable   Resource group   Created                     Catalog Offering Version   Catalog Offering Plan   Storage Generation   Software Attachments
r014-000000c4-0000-4000-8000-0000000000c4   vpct-prod-daily-plan-4c9a6760481b-4868   stable   r014-000000a2-0000-4000-8000-0000000000a2   false      vpct-lab         2026-10-30T08:23:20+00:00   -                          -                       1                    -
r014-000000c5-0000-4000-8000-0000000000c5   vpct-prod-daily-plan-5bea3d03b8f7-46e2   stable   r014-000000b5-0000-4000-8000-0000000000b5   true       vpct-lab         2026-10-30T08:23:19+00:00   -                          -                       1                    -
$ ibmcloud is snapshot-consistency-group-delete <group> -f
OK
Deletion request for snapshot consistency group r014-000000c6-0000-4000-8000-0000000000c6 has been accepted.
$ ibmcloud is snapshots --resource-group-name vpct-lab
Listing snapshots in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
No snapshots were found.
```
<!-- ev: teardown -->

The backups are in a snapshot consistency group, one for each run. Deleting the group deletes its member snapshots:

```sh
for g in $(ibmcloud is snapshot-consistency-groups --output json | jq -r '.[] | select(.name | startswith("vpct-prod-daily-plan")) | .id'); do
  ibmcloud is snapshot-consistency-group-delete $g -f
done
ibmcloud is snapshots --resource-group-name vpct-lab
```

Keep the four authorizations if chapters 45 to 49 need them.

Next is chapter 45, file storage and replication.

## Where these come from

- [About Backup for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-backup-service-about): policies, plans, tags, consistency groups, retention, restore, limits.
- [Establishing service-to-service authorizations for the Backup service](https://cloud.ibm.com/docs/vpc?topic=vpc-backup-s2s-auth): the four rules and the wildcard warning.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `backup-policy-create`, `backup-policy-jobs`, `snapshots --backup-policy`.
