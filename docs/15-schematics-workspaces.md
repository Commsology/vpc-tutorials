# Running Terraform in an IBM Cloud Schematics workspace
<!-- evidence: executed -->
<!-- style: v1 -->

Run chapter 14's Terraform in an IBM Cloud Schematics workspace in Washington: upload it, plan, apply, destroy, then delete the workspace.

This is chapter 15 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 1, Foundations. The series' checkpoints run in Schematics, so that a reader can skip a series without installing Terraform. This chapter runs the same test VPC as chapter 14, with nothing installed but the CLI.

By the end you can do four things:

- Create a workspace in a chosen location and resource group, with tags and a pinned Terraform version.
- Load Terraform files into it from a tar file.
- Run a plan, an apply and a destroy, and read their logs.
- Delete the workspace after its resources are gone.

![You upload chapter 14's Terraform files to the Schematics workspace vpct-tf-test-ws. The workspace creates the test VPC vpct-tf-test in region us-east, with its default security group, network ACL and route table.](images/15/schematics-test-vpc.drawio.svg)

[Download the diagram](images/15/schematics-test-vpc.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. The workspace `vpct-tf-test-ws` is created in the location `us-east` and the resource group `vpct-lab`, with Terraform version `terraform_v1.14`. You load chapter 14's files into it from a tar file.
2. The workspace's apply creates the VPC `vpct-tf-test`, the same VPC as in chapter 14.
3. The apply also creates the VPC's default security group, network ACL and route table, named and tagged by the Terraform. Step 8 destroys all four resources, and Step 9 deletes the workspace.

## Terms used in this tutorial

- **Schematics**: IBM Cloud's managed Terraform service. It runs Terraform for you and keeps the state.
- **Workspace**: one Terraform configuration in Schematics, with its variables, state and job logs.
- **Location**: where Schematics stores the workspace's data and runs its jobs. It is independent of the region where the resources are created.
- **Activity**: one Schematics job, such as a plan or an apply, with its own ID and log.

## Before you begin

You need:

- The IBM Cloud CLI with the `schematics` plug-in, logged in, from chapter 10.
- The three files from chapter 14, in `terraform/chapter-14/` of the source files of this series or your own copy.
- `jq`, to read IDs from JSON output.

## Other options

Where the workspace gets its Terraform:

| Source | When to pick it | Notes |
|---|---|---|
| A tar file you upload (this chapter) | The files are on your computer, or in a repository Schematics cannot reach | The workspace holds a copy; upload again after a change |
| A GitHub, GitLab or Bitbucket URL | The files are in a repository | IBM's main path. A private repository needs a personal access token |

Where the workspace lives:

| Location | When to pick it |
|---|---|
| `us-east`, Washington (this chapter) | Data stays in Washington, next to the estate's primary region |
| `us-south`, Dallas | Data stays in Dallas |
| North America | Schematics picks the location by availability |

IBM's Schematics page names Terraform 1.12 as the default version, but its own schedule shows that new workspaces on 1.12 are restricted from 31 July 2026. This chapter sets `terraform_v1.14`.

## Step 1: Target the location and resource group

IBM states that the workspace's location and the Schematics endpoint must point to the same region. Targeting `us-east` matches the `us-east` location in Step 2.

```sh
ibmcloud target -r us-east -g vpct-lab
```

## Step 2: Describe the workspace

Create a folder and a `workspace.json` file in it. The workspace has no repository: the files come from a tar file in Step 4. The `owner` variable is set here, so no prompt is needed later.

```sh
mkdir -p ~/vpct/schematics && cd ~/vpct/schematics
```

```json
{
  "name": "vpct-tf-test-ws",
  "type": ["terraform_v1.14"],
  "location": "us-east",
  "resource_group": "vpct-lab",
  "description": "Chapter 15: the chapter 14 test VPC, run by Schematics",
  "tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:1", "chapter:15"],
  "template_data": [
    {
      "folder": ".",
      "type": "terraform_v1.14",
      "variablestore": [
        { "name": "owner", "value": "<your-user-name>", "type": "string" }
      ]
    }
  ]
}
```

The configuration carries no API key. Schematics runs each job with your login: the first line of the job log names you as the owner.

## Step 3: Create the workspace

```sh
ibmcloud schematics workspace new --file workspace.json
```

```text
Creating workspace...

ID              us-east.workspace.vpct-tf-test-ws.<suffix>
Name            vpct-tf-test-ws
Description     Chapter 15: the chapter 14 test VPC, run by Schematics
Status          DRAFT
Version         terraform v1.14.9
...
Template ID     <template-id>

Variables
Name    Value
owner   <your-user-name>

OK
```

<!-- ev: ws-new -->

Save the workspace ID from the first line:

```sh
WS=us-east.workspace.vpct-tf-test-ws.<suffix>
```

## Step 4: Upload the Terraform files

Pack chapter 14's three files into a tar file, read the template ID, and upload.

```sh
cp <path-to>/terraform/chapter-14/*.tf .
tar -cf tf-test.tar versions.tf variables.tf main.tf
TID=$(ibmcloud schematics workspace get --id "$WS" --output json | jq -r '.template_data[0].id')
ibmcloud schematics workspace upload --id "$WS" --template "$TID" --file tf-test.tar
```

```text
Uploading tar file to workspace...

ID              <template-id>
File Name       tf-test.tar
Upload Status   true

OK
```

<!-- ev: ws-upload -->

Schematics scans the files. Wait until the status is `INACTIVE` before Step 5:

```sh
ibmcloud schematics workspace get --id "$WS" --output json | jq -r .status
```

```text
INACTIVE
```

<!-- ev: ws-inactive -->

## Step 5: Plan

```sh
ibmcloud schematics plan --id "$WS"
```

```text
Initiating plan...

Activity ID   <activity-id>

OK
```

<!-- ev: ws-plan -->

The plan runs as a job. Check its status until it is `COMPLETED`, then read the log:

```sh
ACT=<activity-id>
ibmcloud schematics workspace action --id "$WS" --act-id "$ACT" --output json | jq -r .status
ibmcloud schematics logs --id "$WS" --act-id "$ACT" | grep -E 'Installed|Plan:'
```

```text
COMPLETED
 <date> <time> Terraform init | - Installed ibm-cloud/ibm v2.8.1 (self-signed, key ID AAD3B791C49CC253)
 <date> <time> Terraform plan | Plan: 4 to add, 0 to change, 0 to destroy.
```

<!-- ev: ws-plan -->

## Step 6: Apply

```sh
ibmcloud schematics apply --id "$WS" --force
```

`--force` skips the confirmation prompt. The output gives a new activity ID. Wait for `COMPLETED` as in Step 5, then read the log:

```sh
ACT=<activity-id>
ibmcloud schematics logs --id "$WS" --act-id "$ACT" | grep -E 'complete'
```

```text
 <date> <time> Terraform apply | data.ibm_resource_group.lab: Read complete after 1s [id=<resource-group-id>]
 <date> <time> Terraform apply | ibm_is_vpc.test: Creation complete after 52s [id=<vpc-id>]
 <date> <time> Terraform apply | ibm_resource_tag.defaults["routing_table"]: Creation complete after 5s [id=<crn>]
 <date> <time> Terraform apply | ibm_resource_tag.defaults["security_group"]: Creation complete after 9s [id=<crn>]
 <date> <time> Terraform apply | ibm_resource_tag.defaults["network_acl"]: Creation complete after 12s [id=<crn>]
 <date> <time> Terraform apply | Apply complete! Resources: 4 added, 0 changed, 0 destroyed.
 <date> <time> Terraform refresh | data.ibm_resource_group.lab: Read complete after 0s [id=<resource-group-id>]
```

<!-- ev: ws-apply -->

The status of the workspace is now `ACTIVE`.

## Step 7: Check the tags

```sh
ibmcloud resource search "name:vpct-tf-test" | grep '^Tags:'
ibmcloud resource search "name:vpct-tf-test-ws" | grep '^Tags:'
```

```text
Tags:                chapter:14,owner:<your-user-name>,project:vpc-tutorials,schematics:us-east.workspace.vpct-tf-test-ws.<suffix>,series:1
Tags:                chapter:15,owner:<your-user-name>,project:vpc-tutorials,schematics:us-east.workspace.vpct-tf-test-ws.<suffix>,series:1
```

<!-- ev: ws-tags -->

Schematics adds a `schematics:<workspace-id>` user tag to the VPC and to the workspace. The VPC keeps `chapter:14`, because the Terraform is chapter 14's. The three defaults carry only the four tags from `main.tf`.

Schematics also attaches a service tag of the same name to the `vpct-lab` resource group, which the Terraform only reads. That tag stays after the workspace is deleted, and IBM states that no user can detach a service tag.

<!-- ev: ws-service-tag -->

## Step 8: Destroy the resources

Destroy before you delete the workspace. IBM states that deleting a workspace does not remove the resources it manages.

```sh
ibmcloud schematics destroy --id "$WS" --force
```

Wait for `COMPLETED` on the new activity ID, then read the log:

```sh
ACT=<activity-id>
ibmcloud schematics logs --id "$WS" --act-id "$ACT" | grep -E 'Destroy complete'
```

```text
 <date> <time> Terraform destroy | Destroy complete! Resources: 4 destroyed.
```

<!-- ev: ws-destroy -->

## Step 9: Delete the workspace

```sh
ibmcloud schematics workspace delete --id "$WS" --force
ibmcloud schematics workspace list | grep -c vpct-tf-test-ws
ibmcloud is vpcs | grep -c vpct-tf-test
```

```text
Successfully deleted the workspace.
OK
0
0
```

<!-- ev: ws-delete -->

## If it fails

- `statuscode: 409` and `The workspace was temporarily locked` on `plan`: the upload scan is still running. Wait until the status is `INACTIVE`, then run the plan again.
- `'workspace upload' is not a registered command` when you add `-h`: help for Schematics subcommands works as `ibmcloud schematics workspace help upload`.

## Next steps

Remove the local folder:

```sh
cd ~ && rm -rf ~/vpct/schematics
```

Next is chapter 16, tags, cost and teardown.

## Where these come from

- [Creating workspaces and importing your Terraform](https://cloud.ibm.com/docs/schematics?topic=schematics-sch-create-wks): the workspace JSON, tar upload, private repositories, location and endpoint, Draft and Inactive.
- [Terraform version support and deprecation lifecycle](https://cloud.ibm.com/docs/schematics?topic=schematics-deprecate-tf-version): supported versions, the default version and the schedule.
- [Securing your data with encryption](https://cloud.ibm.com/docs/schematics?topic=schematics-secure-data): the Schematics locations and where data is stored.
- [Deploying resources in a specific region or across multiple regions](https://cloud.ibm.com/docs/schematics?topic=schematics-multi-region-deployment): the workspace location is independent of the resources' region.
- [Deleting a workspace](https://cloud.ibm.com/docs/schematics?topic=schematics-sch-delete-wks): deleting a workspace leaves its resources.
- [Managing user and access management tags for resources](https://cloud.ibm.com/docs/account?topic=account-tag): no user can detach a service tag.
