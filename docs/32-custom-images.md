# Creating, exporting and importing a custom VPC image
<!-- evidence: executed -->
<!-- style: v1 -->

Make an image from a server's boot volume, export it to Object Storage as a qcow2 file, and import that file as a second custom image.

This is chapter 32 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It starts where chapter 31 ends. The image source is the boot volume of `vpct-prod-web-z1-01` from chapter 25, so the import step needs no file from outside the account.

By the end you can do five things:

- Set up an Object Storage instance and bucket for images.
- Authorize the VPC image service to read and write the bucket.
- Create an image from a boot volume.
- Export an image to a bucket and import the file as a new image.
- Say what a custom image must contain.

![In region us-east, a new image is made from the boot volume of the stopped server vpct-prod-web-z1-01, exported to a bucket in the Object Storage instance vpct-cos as a qcow2 file, and imported as a second image.](images/32/custom-image-export-import.drawio.svg)

[Download the diagram](images/32/custom-image-export-import.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. The image `vpct-prod-web-image-v1` is made from the boot volume `vpct-prod-web-z1-01-boot-vol` of the stopped server `vpct-prod-web-z1-01`.
2. The bucket `vpct-images-<unique-suffix>` in the Object Storage instance `vpct-cos` receives the export of the first image as a qcow2 file.
3. The image `vpct-prod-web-image-v2` is imported from that file.

## Terms used in this tutorial

- **Custom image**: an image you create or import. It is private to your account unless you share it through a private catalog.
- **Image from volume**: a custom image made from the boot volume of a stopped server.
- **Export job**: a job that copies an image to an Object Storage bucket as a qcow2 or vhd file.
- **Authorization**: a service-to-service access rule. Here it lets the VPC Image Service use Object Storage.
- **qcow2**: a disk image file format.

## Before you begin

- Chapter 25 done, with `vpct-prod-web-z1-01` running. This chapter stops it for a while.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

- The Object Storage CLI plug-in: `ibmcloud plugin install cloud-object-storage`.

## What a custom image must contain

IBM's requirements for a custom image:

| Requirement | Value |
|---|---|
| Contents | A single file or volume |
| Format | qcow2 or vhd |
| Largest size | 250 GB |
| Smallest size | 10 GB. Smaller images are rounded up to 10 GB |
| Cloud-init | Installed and active on Linux. Cloudbase-init on Windows |
| Operating system | One supported as a stock image |

An image can be `available`, `deprecated` or `obsolete`. A deprecated or obsolete image is still billed until it is deleted. You cannot create a server from an obsolete image.

## Other options

How to get a custom image:

| Option | When to pick it | Notes |
|---|---|---|
| Image from a boot volume (this chapter, step 4) | You configured a server and want copies of it | The server must be stopped. IBM says the job takes 5 minutes to 1.5 hours |
| Import from Object Storage (this chapter, step 6) | You have a qcow2 or vhd file | Needs the Object Storage authorization |
| Cloud-init user data on a stock image (chapter 31) | The changes are small | No image to maintain |
| Migration of a Classic server | You move off Classic | IBM covers it in its migration pages |

## Step 1: Create the Object Storage instance and bucket

```sh
ibmcloud resource service-instance-create vpct-cos cloud-object-storage standard global -d premium-global-deployment-iam -g vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:32"
COS_GUID=$(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].guid')
ibmcloud cos config crn --crn $(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].id')
ibmcloud cos bucket-create --bucket vpct-images-<unique-suffix> --region us-east --class standard
```

```text
Creating service instance vpct-cos in resource group vpct-lab of account <redacted> as <redacted>...
OK
Service instance vpct-cos was created.

Name:                   vpct-cos
ID:                     crn:v1:bluemix:public:cloud-object-storage:global:a/<redacted>:00000075-0000-4000-8000-000000000075::
GUID:                   00000075-0000-4000-8000-000000000075
Location:               global
State:                  active
Type:                   service_instance
Sub Type:
Allow Cleanup:          false
Locked:                 false
One-time credentials:   false
Created at:             2026-10-29T21:55:24Z
Updated at:             2026-10-29T21:55:29Z
Last Operation:
                        Status    create succeeded
                        Message   Completed create instance operation

WARNING: You have already stored a Service Instance ID / CRN before.
It was last updated on Thursday, October 29 2026 at 18:31:59.
Select the Service Instance ID / CRN
1. crn:v1:bluemix:public:cloud-object-storage:global:a/<redacted>:00000075-0000-4000-8000-000000000075::
2. crn:v1:bluemix:public:cloud-object-storage:global:a/<redacted>:00000076-0000-4000-8000-000000000076::
Enter a number (1)> 
Saving new Service Instance ID / CRN...
OK
Successfully stored your Service Instance ID / CRN.
OK
Details about bucket vpct-images-nrt29b:
Region: us-east
Class: Standard
```
<!-- ev: cos -->

`service-instance-create` asks you to choose a deployment when the plan has more than one, and fails without a terminal. The catalogue lists `premium-global-deployment` and `premium-global-deployment-iam` for the `standard` plan; the command names the second, the IAM one. The `ibmcloud cos` commands read the instance from the plug-in's configuration file, so `config crn` must point at the instance you just made before any `cos` command runs. Bucket names are unique across all of Object Storage, so add a suffix of your own. Chapter 46 uses this instance again.

## Step 2: Authorize the image service

Check for an existing authorization first, because the account may already have one:

```sh
ibmcloud iam authorization-policies --output json | jq -c '.[] | select(.subjects[0].attributes[]?.value=="image") | {id, source: [.subjects[0].attributes[] | "\(.name)=\(.value)"], target: [.resources[0].attributes[] | "\(.name)=\(.value)"], roles: [.roles[].display_name]}'
```

```text
{"id":"00000077-0000-4000-8000-000000000077","source":["accountId=<other-account>","serviceName=is","resourceType=image"],"target":["accountId=<redacted>","serviceName=cloud-object-storage"],"roles":["Reader"]}
{"id":"00000078-0000-4000-8000-000000000078","source":["accountId=<redacted>","serviceName=is","resourceType=image"],"target":["accountId=<redacted>","serviceName=cloud-object-storage"],"roles":["Reader","Writer"]}
```
<!-- ev: auth-list -->

Then create one for this instance only. Reader lets the service import. Writer lets it export:

```sh
ibmcloud iam authorization-policy-create is cloud-object-storage Reader,Writer --source-resource-type image --target-service-instance-id $COS_GUID
```

```text
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 00000079-0000-4000-8000-000000000079 was created.

ID:                        00000079-0000-4000-8000-000000000079
Source service name:       is
Source service instance:   All instances
Source resource type:      image
Target service name:       cloud-object-storage
Target service instance:   00000075-0000-4000-8000-000000000075
Roles:                     Reader, Writer
```
<!-- ev: auth-create -->

## Step 3: Stop the server

```sh
ibmcloud is instance-stop vpct-prod-web-z1-01 -f
until ibmcloud is instance vpct-prod-web-z1-01 | grep -q '^Status *stopped'; do sleep 5; done
ibmcloud is instance vpct-prod-web-z1-01 | grep -E '^Status'
```

```text
Creating action stop for instance vpct-prod-web-z1-01 under account <redacted> as user <redacted>...

Type      stop
Created   2026-10-29T21:55:51+00:00
Status                                stopped
```
<!-- ev: stop-c -->

## Step 4: Create an image from the boot volume

```sh
ibmcloud is image-create vpct-prod-web-image-v1 --source-volume vpct-prod-web-z1-01-boot-vol --resource-group-name vpct-lab
```

```text
Creating image vpct-prod-web-image-v1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                              r014-0000007a-0000-4000-8000-00000000007a
Name                            vpct-prod-web-image-v1
CRN                             crn:v1:bluemix:public:is:us-east:a/<redacted>::image:r014-0000007a-0000-4000-8000-00000000007a
Status                          pending
Status reason                   Code                   Message                                                                               More info
                                image_request_queued   The image request is accepted and waiting for system resources to become available.   -

Operating system                Name                 Architecture   Vendor      Version                                      Dedicated host only   Allow User Image Creation   User Data Format
                                ubuntu-26-04-amd64   amd64          Canonical   26.04 LTS Resolute Raccoon Minimal Install   false                 true                        cloud_init

Source volume                   ID                                          Name
                                r014-0000007b-0000-4000-8000-00000000007b   vpct-prod-web-z1-01-boot-vol

Created                         2026-10-29T21:56:11+00:00
Visibility                      private
Minimum provisioned size(GB)    -
File size(GB)                   -
Encryption                      none
Resource group                  0123456789abcdef0123456789abcdef
Resource type                   image
Catalog Offering Managed        false
User Data Format                cloud_init
Allowed Use API Version         2024-11-28
Allowed Use Bare Metal Server   true
Allowed Use Instance            true
Zones                           Name   Href
```
<!-- ev: image-create -->

The status goes from `pending` to `partially_available` and then `available`. Wait until it is `available`:

```sh
ibmcloud is image vpct-prod-web-image-v1 | grep -E '^(Status|Operating system)'
```

```text
elapsed  status
6s pending
141s pending
275s pending
410s pending
545s available
```
<!-- ev: image-wait -->

Start the server again:

```sh
ibmcloud is instance-start vpct-prod-web-z1-01
```

## Step 5: Export the image

```sh
ibmcloud is image-export-job-create vpct-prod-web-image-v1 --bucket vpct-images-<unique-suffix> --name vpct-prod-web-image-v1-export --format qcow2
ibmcloud is image-export-jobs vpct-prod-web-image-v1
ibmcloud cos objects --bucket vpct-images-<unique-suffix> --region us-east
```

```text
Creating export job vpct-prod-web-image-v1-export for image vpct-prod-web-image-v1 under account <redacted> as user <redacted>...

ID                   r014-0000007c-0000-4000-8000-00000000007c
Name                 vpct-prod-web-image-v1-export
Created              2026-10-29T22:05:17+00:00
Encrypted Data Key   -
Format               qcow2
Status               queued
Storage href         cos://us-east/vpct-images-nrt29b/vpct-prod-web-image-v1-vpct-prod-web-image-v1-export.qcow2
Storage Bucket       vpct-images-nrt29b
Storage Object       vpct-prod-web-image-v1-vpct-prod-web-image-v1-export.qcow2

(a few seconds later)
Listing export jobs for image vpct-prod-web-image-v1 under account <redacted> as user <redacted>...
ID                                          Name                            Status      Created                     Started At                  Completed at                Format   Encrypted Data Key   Storage Bucket
r014-0000007c-0000-4000-8000-00000000007c   vpct-prod-web-image-v1-export   succeeded   2026-10-29T22:05:17+00:00   2026-10-29T22:05:23+00:00   2026-10-29T22:05:38+00:00   qcow2    -                    vpct-images-nrt29b

OK
Found 1 object in bucket 'vpct-images-nrt29b':

Name                                                         Last Modified (UTC)        Object Size   
vpct-prod-web-image-v1-vpct-prod-web-image-v1-export.qcow2   Oct 29, 2026 at 22:05:37   2.61 GiB   
```
<!-- ev: export-all -->

## Step 6: Import the file as a new image

Read the operating system name from the first image, then import:

```sh
OS=$(ibmcloud is image vpct-prod-web-image-v1 --output json | jq -r .operating_system.name)
ibmcloud is image-create vpct-prod-web-image-v2 --file cos://us-east/vpct-images-<unique-suffix>/<object-name> --os-name $OS --resource-group-name vpct-lab
ibmcloud is image vpct-prod-web-image-v2 | grep -E '^(Status|Source|Operating system)'
```

```text
Creating image vpct-prod-web-image-v2 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                              r014-0000007d-0000-4000-8000-00000000007d
Name                            vpct-prod-web-image-v2
CRN                             crn:v1:bluemix:public:is:us-east:a/<redacted>::image:r014-0000007d-0000-4000-8000-00000000007d
Status                          pending
Status reason                   Code                        Message                             More info
                                image_request_in_progress   The image request is in progress.   -

Operating system                Name                 Architecture   Vendor      Version                                      Dedicated host only   Allow User Image Creation   User Data Format
                                ubuntu-26-04-amd64   amd64          Canonical   26.04 LTS Resolute Raccoon Minimal Install   false                 true                        cloud_init

Created                         2026-10-29T22:05:56+00:00
Visibility                      private
Minimum provisioned size(GB)    -
File size(GB)                   -
Encryption                      none
Resource group                  0123456789abcdef0123456789abcdef
Resource type                   image
Catalog Offering Managed        false
User Data Format                cloud_init
Allowed Use API Version         2026-10-22
Allowed Use Bare Metal Server   true
Allowed Use Instance            true

461s available
```
<!-- ev: import-all -->

## Step 7: Tag and use the images

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:32"
for i in vpct-prod-web-image-v1 vpct-prod-web-image-v2; do
  CRN=$(ibmcloud is image $i --output json | jq -r .crn)
  ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
done
ibmcloud is images --visibility private | grep vpct-
```

```text
The tags were attached
The tags were attached
Listing images in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
r014-0000007a-0000-4000-8000-00000000007a   vpct-prod-web-image-v1   available   private      vpct-lab         cloud_init
r014-0000007d-0000-4000-8000-00000000007d   vpct-prod-web-image-v2   available   private      vpct-lab         cloud_init
```
<!-- ev: tags -->

Chapter 36 builds the web tier's instance template from `vpct-prod-web-image-v2`.

## Next steps

To remove what this chapter built, delete both images, the exported object and the bucket. Images are billed while they exist. The Object Storage instance and the authorization stay for chapter 46.

```sh
ibmcloud is image-delete vpct-prod-web-image-v1 -f
ibmcloud is image-delete vpct-prod-web-image-v2 -f
ibmcloud cos object-delete --bucket vpct-images-<unique-suffix> --key <object-name> --region us-east --force
ibmcloud cos bucket-delete --bucket vpct-images-<unique-suffix> --region us-east --force
```

```text
Deleting image vpct-prod-web-image-v1 under account <redacted> as user <redacted>...
OK
Deletion request for image vpct-prod-web-image-v1 has been accepted.
Deleting image vpct-prod-web-image-v2 under account <redacted> as user <redacted>...
OK
Deletion request for image vpct-prod-web-image-v2 has been accepted.
OK
Delete 'vpct-prod-web-image-v1-vpct-prod-web-image-v1-export.qcow2' from bucket 'vpct-images-nrt29b' ran successfully.
OK
Successfully deleted bucket 'vpct-images-nrt29b'. The bucket name 'vpct-images-nrt29b' will be available for reuse after 15 minutes.
```
<!-- ev: teardown -->

Next is chapter 33, placement groups.

## Where these come from

- [Getting started with custom images](https://cloud.ibm.com/docs/vpc?topic=vpc-planning-custom-images): requirements, lifecycle states, billing of deprecated images.
- [Creating an image from a volume](https://cloud.ibm.com/docs/vpc?topic=vpc-create-ifv): stopped server, `image-create --source-volume`, duration.
- [Granting access to Object Storage to import and export images](https://cloud.ibm.com/docs/vpc?topic=vpc-object-storage-prereq): the authorization and its roles.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `image-create`, `image-export-job-create`, `image-export-jobs`.
