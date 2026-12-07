# Deleting the estate and checking that nothing is left
<!-- evidence: executed -->
<!-- style: v1 -->

Delete what you made by hand, destroy the estate module, and run the lab checks until they report that nothing that costs money remains.

This is chapter 96 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter. The lab account is shared with other teams, and the estate costs money by the hour. This chapter deletes only what the series made, and proves it.

By the end you can do six things:

- Delete the resources the module did not make, in an order that works.
- Plan and run the destroy of the module.
- Run the hygiene check and the cost guard.
- Find anything left with the project tag.
- Delete a leftover by its exact name.
- Say what the account keeps.

![The reader deletes hand-made resources by name, destroys the estate module with Terraform, deletes the share authorization, and then runs the hygiene check and the cost guard.](images/96/deleting-the-estate.drawio.svg)

[Download the diagram](images/96/deleting-the-estate.drawio.svg) to open and edit it in draw.io.

The diagram shows what the chapter removes and checks. Bold labels are the things removed or checked.

1. The resources chapters 91 to 94 made by hand, deleted by name.
2. Everything in the estate module, removed by `terraform destroy`.
3. The share authorization, deleted with `iam authorization-policy-delete`.
4. The hygiene check and the cost guard, which report whether anything that costs money remains.

## Terms used in this tutorial

- **Destroy**: a Terraform run that deletes every resource in the module's state.
- **Leftover**: a resource of the series that still exists after the destroy.
- **Cost guard**: `tools/cost-guard.sh`. It lists tagged resources that cost money and fails if any exist.
- **Hygiene check**: `tools/hygiene-check.sh`. It fails when a resource is outside the lab group, has a name without the prefix, or lacks a tag.

## Before you begin

- The lab account is shared. Delete only resources in the group `vpct-lab` or tagged `project:vpc-tutorials`. Delete by exact name or ID. Never delete by listing everything in a region.
- The estate built by chapter 90, from the module in the folder `terraform/estate`. Download that folder and the checks `tools/hygiene-check.sh` and `tools/cost-guard.sh` from this page, as one file: [vpc-tutorials-estate.tar.gz](../vpc-tutorials-estate.tar.gz). Unpack it and run the commands from the folder that holds `terraform` and `tools`.
- Your own `IBMCLOUD_HOME`, as the lab rules say, `IC_API_KEY` set, and the CLI targeted:

```sh
export IBMCLOUD_HOME=<your own folder>
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter removes

| What | How |
|---|---|
| Everything in the estate module | `terraform destroy` |
| What chapters 91 to 94 made by hand | `ibmcloud is ...-delete`, by name |
| The share authorization | `iam authorization-policy-delete` |

## What to know before you delete

- The destroy of a firewall pair is a Schematics destroy run by the module's script. A destroy can end `FAILED` with the firewall still there (chapter 85); the script stops if it does.
- A file share with a replica cannot be deleted while the replica exists. Delete the replica's mount target and the replica first. IBM says the replica's deletion splits it from its source in the background.
- A hand-made routing table or security group inside a module's VPC blocks the destroy of the VPC. Delete those first.

## Other options

How to remove an estate:

| Option | When to pick it | Notes |
|---|---|---|
| Delete the hand-made resources, then destroy the module (this chapter) | The estate came from code | The module removes what it made |
| Delete by tag | Everything made by hand | Search by tag, then delete each |
| Delete the resource group | The group holds only the series | It cannot hold anything else in this account |

## Step 1: Delete what the module did not make

Delete from the names you made, not from a listing. Remove the name from the zone first, then the servers and balancers, then the storage:

```sh
ibmcloud dns resource-record-delete <zone-id> <record-id> -f
ibmcloud is load-balancer-delete vpct-prod-app-nlb -f
ibmcloud is share-mount-target-delete vpct-dr-app-share-replica vpct-dr-app-share-mt1 -f
ibmcloud is share-delete vpct-dr-app-share-replica -f
ibmcloud is share-delete vpct-prod-app-share -f
```

The rest is the same pattern: the test server, the template, the images, the snapshots, the volumes you attached, the floating IP, the bucket, the routing table and the security groups you made. The authorization goes last of the file share steps:

```sh
ibmcloud iam authorization-policy-delete <policy-id> -f
```

```text
$ ibmcloud dns resource-record-delete <zone-id> A:<record-id> -f
$ ibmcloud dns permitted-network-remove <zone-id> <permitted-network-id> -f      (three; they show REMOVAL_IN_PROGRESS for a while)
$ ibmcloud is load-balancer-delete vpct-prod-app-nlb -f
$ ibmcloud is instance-delete vpct-dr-prod-test-z1-01 -f
$ ibmcloud is instance-template-delete vpct-dr-prod-web-tpl-v1 -f
$ ibmcloud is image-delete vpct-prod-web-image-v2 -f
$ ibmcloud is snapshot-delete vpct-dr-app-z1-01-data1-failback-snap -f      (and the other three snapshots)
$ ibmcloud is share-mount-target-delete vpct-dr-app-share-replica vpct-dr-app-share-mt1 -f
$ ibmcloud is share-delete vpct-dr-app-share-replica -f
$ ibmcloud is share-mount-target-delete vpct-prod-app-share vpct-prod-app-share-mt1 -f
$ ibmcloud is share vpct-prod-app-share      replication_role none   (the replica is gone, so the source has no replica)
$ ibmcloud is share-delete vpct-prod-app-share -f
$ ibmcloud is instance-volume-attachment-detach vpct-prod-app-z1-01 vpct-prod-app-z1-01-data1-failback-att -f
$ ibmcloud is volume-delete vpct-prod-app-z1-01-data1-failback -f
$ ibmcloud is image-delete vpct-prod-web-image-v1 -f
$ ibmcloud cos object-delete / bucket-delete   (the export file and bucket vpct-images-nrt92)
$ ibmcloud is floating-ip-release vpct-prod-bastion-fip -f
$ ibmcloud is vpc-routing-table-delete vpct-dr-hub vpct-dr-hub-tgw-ingress-rt -f
$ ibmcloud is security-group-delete <the six security groups made by hand> -f
$ ibmcloud iam authorization-policy-delete <policy-id> -f
```
<!-- ev: s1 -->

## Step 2: Destroy the module

```sh
cd terraform/estate
terraform plan -destroy -input=false -var series=9 -var-file=my.tfvars -out=destroy.tfplan
terraform apply -input=false destroy.tfplan
```

```text
$ terraform plan -destroy -input=false -var series=9 -var-file=my.tfvars -out=destroy.tfplan
Plan: 0 to add, 0 to change, 134 to destroy.
$ terraform apply -input=false destroy.tfplan          (11:53:57 to 11:59:15, 5 min 18 s)
terraform_data.fgt["dr-hub"] (local-exec): fgt: after destroy the workspace is INACTIVE
terraform_data.fgt["hub"] (local-exec): fgt: after destroy the workspace is INACTIVE
ibm_tg_gateway.local[0]: Destruction complete after 53s
Apply complete! Resources: 0 added, 0 changed, 134 destroyed.
```
<!-- ev: s2 -->

The module's script destroys each firewall pair's workspace before the VPCs go. The module also deletes the key it made for the firewall tile.

## Step 3: Check that nothing is left

```sh
bash tools/hygiene-check.sh
bash tools/cost-guard.sh
ibmcloud resource search 'tags:"project:vpc-tutorials"'
```

```text
$ bash tools/hygiene-check.sh
hygiene-check: 10 resources checked, 0 violations
$ bash tools/cost-guard.sh
us-east volume vpct-prod-app-z1-01-data1
cost-guard: FAIL: these cost money and no chapter is in progress. Tear them down.
$ ibmcloud is volume-delete vpct-prod-app-z1-01-data1 -f
Volume vpct-prod-app-z1-01-data1 is deleted.
$ bash tools/cost-guard.sh
cost-guard: nothing costing money is tagged project:vpc-tutorials
$ ibmcloud iam api-keys | grep -c vpct-hub-fgt-tile-key
0
```
<!-- ev: s3 -->

The cost guard exits non-zero while anything that costs money remains. Delete a leftover by its exact name and run it again.

## Step 4: Delete the idle services

Object Storage `vpct-cos`, DNS Services `vpct-dns`, Key Protect `vpct-key-protect` and Secrets Manager `vpct-secrets` do not appear in the cost guard's list. Secrets Manager and Key Protect bill while idle. Delete them in this order, after the chapters that use them are finished. The instances held no secrets and no keys, one DNS zone with no permitted network, an empty bucket and a bucket with one image export:

```sh
ibmcloud resource service-instance-delete vpct-secrets -g vpct-lab -f
ibmcloud iam authorization-policy-delete <authorization-id> -f
ibmcloud resource service-instance-delete vpct-key-protect -g vpct-lab -f
ibmcloud dns instance-target vpct-dns
ibmcloud dns zone-delete <zone-id> -f
ibmcloud resource service-instance-delete vpct-dns -g vpct-lab -f
ibmcloud cos object-delete --bucket <images-bucket> --key <export-name> --region us-east --force
ibmcloud cos bucket-delete --bucket <images-bucket> --region us-east --force
ibmcloud cos bucket-delete --bucket <backups-bucket> --region us --force
ibmcloud resource service-instance-delete vpct-cos -g vpct-lab -f
ibmcloud resource reclamations
```

```text
Service instance vpct-secrets with ID crn:v1:bluemix:public:secrets-manager:us-east:...: is deleted successfully
Authorization policy 000000f6-0000-4000-8000-0000000000f6 is deleted successfully
Service instance vpct-key-protect with ID crn:v1:bluemix:public:kms:us-east:...: is deleted successfully
Deleting zone '0000011d-0000-4000-8000-00000000011d' for service instance 'vpct-dns' ...
Service instance vpct-dns with ID crn:v1:bluemix:public:dns-svcs:global:...: is deleted successfully
Successfully deleted bucket 'vpct-images-nrt92'. The bucket name 'vpct-images-nrt92' will be available for reuse after 15 minutes.
Service instance vpct-cos with ID crn:v1:bluemix:public:cloud-object-storage:global:...: is deleted successfully
```

<!-- ev: services-delete -->

Each instance then shows in `ibmcloud resource reclamations` with the state `SCHEDULED` and a date seven days after the delete. The reclamations of Secrets Manager, Key Protect, DNS Services and Object Storage were created at 21:00 UTC and scheduled for 21:00 UTC seven days later.

## What the account keeps

- The resource group `vpct-lab`, the access group, the service ID and the tags.
- The account's other teams' resources. Nothing here touches them.

## What can go wrong

- A resource cannot be deleted because another one uses it. Delete the user first.
- A removal of a permitted network on a DNS zone shows `REMOVAL_IN_PROGRESS` for a while.
- A volume attached by hand outlives the server it was attached to if its attachment does not delete it.
- A resource without the project tag. Find it by the prefix `vpct-` and the group, and tell the owner.

## Next steps

The series ends here. To run it again, start at chapter 10, or at chapter 90 with the module.

## Where these come from

- [Managing replica file shares](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-manage-replication): a replica deleted after its mount targets is split from its source first, and then the source can be deleted.
- `tools/README.md`: the hygiene check and the cost guard.
- Chapters 45, 85, 91 to 94 of this series: the deletion orders.
