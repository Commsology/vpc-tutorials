# Choosing between the backup options for IBM VPC
<!-- evidence: cited -->
<!-- style: v1 -->

Compare Backup for VPC, snapshots, file share replication, Backup and Recovery, and sort out the names that get confused.

This is chapter 49 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter of series 4, Storage and backup. It has no steps. Chapters 43 to 48 built a snapshot, a backup policy, a file share replica and a Backup and Recovery instance. This chapter puts them side by side.

![A volume or file share and four ways to protect it: a snapshot, Backup for VPC, a file share replica and Backup and Recovery.](images/49/backup-options.drawio.svg)

[Download the diagram](images/49/backup-options.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows the four options this chapter compares.

1. A snapshot is made now, by hand (chapter 43).
2. Backup for VPC makes backups on a schedule (chapter 44).
3. A file share replica is a copy of a file share (chapter 45).
4. Backup and Recovery is IBM's backup service (chapters 47 and 48).

## Terms used in this tutorial

- **Snapshot**: a point-in-time copy of a volume or file share, made now by hand.
- **Backup (in Backup for VPC)**: a snapshot made by a backup policy on a schedule, with a retention date.
- **Replication**: a copy of a file share kept in another zone or region and refreshed on a schedule.
- **Application-consistent backup**: a backup made with the agreement of the application on the server, through an agent.
- **Disaster recovery**: recovering from a failure large enough that high availability cannot absorb it, such as the loss of a region.

## The options side by side

| | Snapshot | Backup for VPC | File share replication | Backup and Recovery |
|---|---|---|---|---|
| Chapter | 43 | 44 | 45 | 47 and 48 |
| What it copies | One volume, or several in a consistency group | Volumes or file shares, chosen by tag | A file share | Files, folders, databases, Kubernetes, VMs, through agents |
| Schedule | None. By hand | A cron schedule in a plan | A cron schedule, as often as every 15 minutes | Policies, such as daily or every 4 hours |
| Retention | Until you delete it | A set period or count, then deleted | The replica stays until deleted | Policy retention |
| Restore | A new volume | A new volume or share | Fail over to the replica | Files, folders or databases back to a server |
| Cross-region copy | Yes, one copy per region | Yes, for block volumes. Not for file shares | Yes, in the same account | Not documented |
| Application-consistent | No. Crash-consistent | No. A backup is a snapshot, and snapshots are crash-consistent | IBM does not say | Yes, through an agent |
| Runs as | Part of VPC | Part of VPC | Part of VPC | A separate IBM service with its own instance |
| Billed by | GB stored per month | GB stored per month | Share capacity in each location | GB-hour of backup stored |

IBM says backups and snapshots are not a disaster recovery solution: restoring from either is a manual operation that takes time.

## Which one when

| You need | Use |
|---|---|
| One copy of a volume now, before a change | Snapshot |
| Regular copies of volumes with automatic deletion | Backup for VPC |
| Copies of several volumes of one server that agree with each other | A consistency group, by hand or by a Backup for VPC policy on the server |
| A second copy of a file share that can take over | File share replication |
| Restore of single files, or of a database, with the application's help | Backup and Recovery |
| Backup of Kubernetes or OpenShift clusters | Backup and Recovery. Container backup has been generally available since April 2026 |
| A copy outside the region | A cross-regional snapshot copy or a cross-regional backup copy (block volumes), or a cross-region file share replica |

## The names that get confused

| Name | What it is |
|---|---|
| Backup for VPC, Backup policies for VPC | The scheduled snapshot service of chapter 44. IBM's Backup and Recovery documents say it is a different service |
| IBM Cloud Backup and Recovery | The managed service of chapters 47 and 48. Its service name in IAM, the CLI and endpoints is `backup-recovery` |
| BRS | An abbreviation used in IBM's IAM docs, Terraform module names and Helm chart names for Backup and Recovery |
| baas | The name in documentation file names, the Go SDK and one CLI install line. Not a separate product |
| BARS | Used in no public IBM page found. An internal name |
| Backup and Recovery Manager | IBM's name for the multi-instance console |
| Data Source Connector | The connector server or agent in your network. The FAQ says it was formerly called the SaaS connector |
| IBM Cloud Backup for Classic | An older, separate offering for Classic infrastructure |

## Where IBM's pages disagree

- **What Backup and Recovery covers on VPC.** IBM's workload table says Oracle on a VPC virtual server is not supported. IBM's region table lists Oracle in every region, and its supported software page lists Oracle 19c, 21c and 23ai on Red Hat 8 and 9.
- **The number of Kubernetes connectors.** IBM's [Deploy Data Source Connector](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-deploy_data_source_connector) page says the connector runs with 2 replicas by default, and its option list says the `replicaCount` default is 3. IBM's [Register Kubernetes or OpenShift as a data source](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-data-source-connector-iks-roks) page says 2.

## Next steps

Nothing to clean up: this chapter built nothing.

Next is series 5, load balancing and DNS, which starts with chapter 50.

## Where these come from

- [About Backup for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-backup-service-about): the service, the comparison of backups and snapshots, not a disaster recovery solution.
- [About Block Storage for VPC snapshots](https://cloud.ibm.com/docs/vpc?topic=vpc-snapshots-vpc-about): snapshots, consistency groups, cross-regional copies.
- [About File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about): replication.
- [Deploy Data Source Connector](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-deploy_data_source_connector): the connector replica counts.
- [Register Kubernetes or OpenShift as a data source](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-data-source-connector-iks-roks): the connector replica count.
