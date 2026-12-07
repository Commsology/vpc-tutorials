# Creating a cross-region bucket for VPC backups and logs
<!-- evidence: executed -->
<!-- style: v1 -->

Create a cross-region bucket in the Object Storage instance from chapter 32, store a test backup and log file in it, and read the endpoints a VPC uses.

This is chapter 46 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 45 ends. Chapter 62 explains why flow logs need a regional bucket, not this one.

By the end you can do four things:

- Create a cross-region bucket in a named resource group.
- Upload, list, download and delete objects.
- Say which endpoints a VPC server uses to reach a bucket.
- Say what a bucket holds that a block volume or a file share does not.

![The Object Storage instance vpct-cos holds a new bucket, named vpct-backups plus a unique suffix, in the us cross-region location. The ibmcloud cos commands store two test objects in it and read them back.](images/46/cross-region-bucket.drawio.svg)

[Download the diagram](images/46/cross-region-bucket.drawio.svg) to open and edit it in draw.io.

The diagram shows the Object Storage instance at the end of Step 2. Grey labels were built in earlier chapters; bold labels are created here.

1. The bucket `vpct-backups-<unique-suffix>` is created in the `us` cross-region location of the instance `vpct-cos`.
2. The objects `backups/backup-test.txt` and `logs/log-test.txt` are stored, listed and read back with the `ibmcloud cos` commands. Step 3 only reads the bucket's endpoints and sends no traffic from a VPC.

## Terms used in this tutorial

- **Object Storage**: IBM Cloud's store for unstructured data, reached through an S3-compatible API.
- **Bucket**: a container for objects. Its name is unique across all of Object Storage.
- **Object**: a file and its metadata, stored under a key in a bucket.
- **Cross-region bucket**: a bucket whose data is spread across the regions of one geography.
- **Direct endpoint**: an Object Storage address that a VPC reaches over IBM's network, with no added bandwidth charge.

## Before you begin

- Chapter 32 done: the Object Storage instance `vpct-cos` exists. If you deleted it, create it with the command in chapter 32, Step 1.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## Block, file and object storage

| | Block volume (chapter 41) | File share (chapter 45) | Bucket (this chapter) |
|---|---|---|---|
| Attached to | One server | Many servers over NFS | No server. Reached through an API |
| Data unit | Disk blocks | Files in folders | Objects in a flat bucket |
| Location | One zone | One zone, with replicas | A region, or a geography for a cross-region bucket |
| Used in this series for | Server data disks | Shared app files | Backups, logs, image files |

IBM says Object Storage data is encrypted and dispersed across multiple geographic locations and is reached through an implementation of the S3 API.

## Other options

Where a bucket's data lives:

| Option | When to pick it | Notes |
|---|---|---|
| Cross-region bucket (this chapter) | Backups and logs that must survive the loss of a region | See IBM's Endpoints and storage locations page for the locations |
| Regional bucket | Data that stays in one metropolitan area, spread over three or more zones | Chapter 32 used one in us-east |

The list of storage locations and their endpoints is on IBM's Endpoints and storage locations page.

## Step 1: Create the bucket

```sh
ibmcloud cos bucket-create --bucket vpct-backups-<unique-suffix> --class standard --region us-geo --ibm-service-instance-id $COS_GUID
```

```text
OK
Details about bucket vpct-backups-nrt30c:
Region: us
Class: Standard
```
<!-- ev: bucket -->

Bucket names are unique across Object Storage, so add a suffix of your own. Set `COS_GUID` as in chapter 32, Step 1. The `--region` value `us-geo` creates a bucket in the `us` cross-region location. Every later command on the bucket names that location, `--region us`: the plug-in otherwise looks in its default region and answers that the bucket is not found.

Tag the instance if it has no tags yet:

```sh
CRN=$(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].crn')
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:46" --resource-id "$CRN"
```

```text
The tags were attached
```
<!-- ev: tag -->

## Step 2: Store and read objects

```sh
echo "test backup" > backup-test.txt
echo "test log line" > log-test.txt
ibmcloud cos object-put --bucket vpct-backups-<unique-suffix> --region us --key backups/backup-test.txt --body backup-test.txt
ibmcloud cos object-put --bucket vpct-backups-<unique-suffix> --region us --key logs/log-test.txt --body log-test.txt
ibmcloud cos objects --bucket vpct-backups-<unique-suffix> --region us
ibmcloud cos object-get --bucket vpct-backups-<unique-suffix> --region us --key logs/log-test.txt log-copy.txt
cat log-copy.txt
```

```text
OK
Successfully uploaded object 'backups/backup-test.txt' to bucket 'vpct-backups-nrt30c'.
OK
Successfully uploaded object 'logs/log-test.txt' to bucket 'vpct-backups-nrt30c'.
OK
Found 2 objects in bucket 'vpct-backups-nrt30c':

Name                      Last Modified (UTC)        Object Size   
backups/backup-test.txt   Oct 30, 2026 at 08:25:32   12 B   
logs/log-test.txt         Oct 30, 2026 at 08:25:33   14 B   

WARNING: An object with the name 'log-copy.txt' already exists at '/tmp/vpct/files46'.
Are you sure you would like to continue? [y/N]> 
Operation canceled.
test log line
```
<!-- ev: objects -->

A bucket has no folders: IBM says it stores data in a flat structure and simulates a folder hierarchy with identical prefixes in related object names. The `backups/` and `logs/` parts are part of each key. Tools show them as folders.

## Step 3: Reach the bucket from a VPC

IBM says a VPC reaches a bucket anywhere in the world through the Object Storage direct endpoint, which gives high-speed, direct connections and no added bandwidth charge. A VPC client can also use the public endpoint. Connecting takes three things: an instance, a bucket, and the endpoint of the bucket's location.

Read the location of the bucket:

```sh
ibmcloud cos bucket-location-get --bucket vpct-backups-<unique-suffix>
```

```text
OK
Details about bucket vpct-backups-nrt30c:
Region: us
Class: Standard
```
<!-- ev: location -->

IBM's endpoints page lists, for the `us` cross-region location, the public endpoint `s3.us.cloud-object-storage.appdomain.cloud` and the direct endpoint `s3.direct.us.cloud-object-storage.appdomain.cloud`. IBM says private endpoints are not available from a VPC, and that requests must go to the endpoint of the bucket's location. IBM says the data of a `us` bucket is spread across regions such as Dallas, Washington DC and San Jose.

## Next steps

To remove the test objects and the bucket:

```sh
ibmcloud cos object-delete --bucket vpct-backups-<unique-suffix> --region us --key backups/backup-test.txt --force
ibmcloud cos object-delete --bucket vpct-backups-<unique-suffix> --region us --key logs/log-test.txt --force
ibmcloud cos bucket-delete --bucket vpct-backups-<unique-suffix> --region us --force
```

```text
OK
Delete 'backups/backup-test.txt' from bucket 'vpct-backups-nrt30c' ran successfully.
OK
Delete 'logs/log-test.txt' from bucket 'vpct-backups-nrt30c' ran successfully.
OK
Successfully deleted bucket 'vpct-backups-nrt30c'. The bucket name 'vpct-backups-nrt30c' will be available for reuse after 15 minutes.
OK
No buckets found in your account.
```
<!-- ev: teardown -->

Keep the instance `vpct-cos` for later series.

Next is chapter 47, IBM Cloud Backup and Recovery: setting it up.

## Where these come from

- [Connecting to IBM Cloud Object Storage](https://cloud.ibm.com/docs/vpc?topic=vpc-connecting-vpc-cos): what Object Storage is, direct endpoints, how to connect from a VPC.
- [Endpoints and storage locations](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-endpoints): the locations and endpoints (search result description only).
- [Understanding high availability and disaster recovery for Object Storage](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-cos-ha-dr): cross-region and regional bucket resiliency.
- [Controlling access to individual objects in a bucket](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-object-access-tutorial): flat structure, prefixes and simulated folders.
