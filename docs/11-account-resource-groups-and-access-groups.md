# Creating a resource group and access group in IBM Cloud
<!-- evidence: executed -->
<!-- style: v1 -->

Create the `vpct-lab` resource group and the `vpct-lab-admins` access group in IBM Cloud, and give the group the access the rest of the series needs.

This is chapter 11 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 1, Foundations. It starts where chapter 10 ends: the CLI is installed and logged in with your API key.

By the end you can do four things:

- Create a resource group with the IBM Cloud CLI.
- Create an access group and give it policies that apply only to that resource group.
- Check which policies an access group holds.
- Explain how users are added to the group, without adding any in the lab.

![The IBM Cloud account with a new resource group, vpct-lab, and a new access group, vpct-lab-admins, which holds the policies on the resource group. Users join the group in Step 7.](images/11/resource-group-and-access-group.drawio.svg)

[Download the diagram](images/11/resource-group-and-access-group.drawio.svg) to open and edit it in draw.io.

Bold labels are created in this chapter.

1. The access group vpct-lab-admins.
2. The resource group vpct-lab.
3. The policies: Viewer on the resource group, and roles on its services.

## Terms used in this tutorial

- **Resource group**: a named container for account resources. Every IAM-enabled resource belongs to one resource group, and the choice is made when the resource is created and cannot be changed afterwards.
- **IAM**: Identity and Access Management. The IBM Cloud service that decides who can do what to which resource.
- **Access group**: a set of users, service IDs and trusted profiles that all receive the same IAM policies.
- **IAM policy**: a rule that gives a subject (a user or an access group) a role on a target (a service, a resource group, or the whole account).
- **Platform role**: a role such as Viewer, Editor or Administrator that covers managing a resource, for example creating and deleting it.
- **Service role**: a role such as Reader, Writer or Manager that covers using the service itself. The actions mapped to these roles are defined by each service.
- **IAM-enabled service**: a catalogue service that uses IAM for access control. VPC Infrastructure Services (`is`) is one.
- **User tag**: a label that any authorised user attaches to a resource, for search and cost reports.
- **Access management tag**: a label that an account administrator creates in advance and that IAM policies can match.
- **Service ID**: an identity for a service or application, in the way a user ID identifies a user.
- **Trusted profile**: an identity that federated users or compute resources apply to receive access without a stored credential.

## Before you begin

You need:

- An IBM Cloud Pay-As-You-Go or Subscription account. A Lite account or 30-day trial cannot create additional resource groups.
- A login that is the account owner, or that holds the Administrator role on **All Account Management services**. That access creates resource groups. Creating access groups needs the Administrator or Editor role on the IAM Access Groups service, which the same access also gives.
- The IBM Cloud CLI, logged in, from chapter 10.

Log in without a resource group, because `vpct-lab` does not exist yet.

```sh
ibmcloud login -r us-east
```

The lab account is shared with other teams. Every command in this chapter names `vpct-lab` or `vpct-lab-admins`, and none of them list, change or delete anything else.

## Other options

IBM Cloud has more than one way to give an identity access. This chapter builds an access group with policies scoped to a resource group.

Ways to give an identity access in IBM Cloud:

| Option | Pick it when | Current? |
|---|---|---|
| Access group (built here) | Several people need the same access, and you add or remove people to change it. | Current |
| Policy on a single user | One person needs access that nobody else shares. | Current |
| Service ID with an API key | A script outside IBM Cloud needs access, and a stored key is acceptable. | Current |
| Trusted profile | A federated user, or a server in IBM Cloud, needs access without a stored credential. | Current |

Access groups, service IDs and trusted profiles are covered further in chapter 12. A service ID and a trusted profile can both be members of an access group.

Tags have the same kind of choice. The lab uses user tags, which the later chapters attach to every resource.

Tag types in IBM Cloud:

| Tag type | Who creates it | Used for |
|---|---|---|
| User tag | Any authorised user, at the time of attaching | Organising resources, tracking usage and cost |
| Access management tag | An account administrator, in advance | Managing access to resources |
| Service tag | A service | Recording project and configuration IDs |

Chapter 16 covers tags in full. The series attaches four user tags to every resource that accepts them: `project:vpc-tutorials`, `owner:<your-user-name>`, `series:1` and `chapter:11`. Replace `<your-user-name>` with a short handle of your own, using only letters, digits, hyphens and underscores. IBM states that tags are visible account-wide, and advises against tags that hold personal information. The resource group accepts these tags. The access group does not.

## Step 1: Check that the names are free

Resource group names and access group names must be unique in the account. List the resource groups.

```sh
ibmcloud resource groups
```

```text
Retrieving all resource groups under account <redacted> as <redacted>...
OK
Name                              ID                                 Default Group   State
<redacted: other groups in the account, none named vpct-lab>
```

<!-- ev: names-free -->

In a shared account the command lists every team's groups. Look only for `vpct-lab` in the `Name` column. If one exists, another run of this series has already created it. Do not create a second one.

List the access groups.

```sh
ibmcloud iam access-groups
```

```text
Retrieving all access groups under account <redacted> as <redacted>...
OK
Name                       ID                                                   Description
<redacted: other access groups in the account, none named vpct-lab-admins>
```

<!-- ev: names-free -->

Look only for `vpct-lab-admins` in the `Name` column.

## Step 2: Create the resource group

Create the resource group. The command takes only a name.

```sh
ibmcloud resource group-create vpct-lab
```

```text
Creating resource group vpct-lab under account <redacted> as <redacted>...
OK
Resource group vpct-lab was created.
Resource Group ID: <resource-group-id>
```

<!-- ev: rg-create -->

Show the group.

```sh
ibmcloud resource group vpct-lab
```

```text
Retrieving resource group vpct-lab under account <redacted> as <redacted>...
OK


Name:                     vpct-lab
Account ID:               <redacted>
ID:                       <resource-group-id>
Default Resource Group:   false
State:                    ACTIVE
```

<!-- ev: rg-show -->

From here on, every create command in the series passes `vpct-lab` explicitly, even when the CLI is targeted at it. Many commands use the targeted group, or the Default group, when you give none. IBM's VPC pages say: "When you create a VPC or other resources, make sure that you specify the resource group in which to create the resource. If you don't specify a resource group, the resource is created in the Default resource group."

## Step 3: Tag the resource group

The resource group accepts user tags. `ibmcloud resource tag-attach` takes the resource's CRN. Find the CRN of the group.

```sh
ibmcloud resource search "name:vpct-lab"
```

```text
Name:                vpct-lab
Location:
Family:              resource_controller
Resource Type:       resource-group
Resource Group ID:   <resource-group-id>
CRN:                 crn:v1:bluemix:public:resource-controller::a/<account-id>::resource-group:<resource-group-id>
Tags:
Service Tags:
Access Tags:
```
<!-- ev: search-before-tags -->

If the command prints `No resources found`, wait 30 seconds and run it again. Search can take a few seconds to list a new resource group.

Copy the value on the `CRN` line. Attach the four tags to it. Replace `<your-user-name>` with your handle and `<CRN>` with the value you copied.

```sh
ibmcloud resource tag-attach \
  --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:1,chapter:11" \
  --resource-id "<CRN>"
```

```text
The tags were attached
```

<!-- ev: rg-tag -->

Check the tags.

```sh
ibmcloud resource search "name:vpct-lab" | grep -E "Name|Tags"
```

```text
Name:                vpct-lab
Tags:                chapter:11,owner:<your-user-name>,project:vpc-tutorials,series:1
Service Tags:
Access Tags:
```

<!-- ev: rg-tag-check -->

The access group does not accept tags. `ibmcloud resource tag-attach` with the access group's ID fails with "The resourceType field must be valued for Classic Infrastructure resources." The same command with the access group's CRN fails with "The specified resource type is not supported: project".

## Step 4: Create the access group

Create the access group with a description.

```sh
ibmcloud iam access-group-create vpct-lab-admins -d "Administrators of the vpct-lab resource group"
```

```text
Creating access group vpct-lab-admins under account <redacted> as <redacted>...
OK


Name:          vpct-lab-admins
ID:            AccessGroupId-<access-group-uuid>
Description:   Administrators of the vpct-lab resource group
```

<!-- ev: ag-create -->

## Step 5: Give the group access to the resource group and its services

A member of the group needs at least the Viewer role on the resource group itself to create resources in it. Create that policy first. The resource group's ID comes from the `--id` option.

```sh
ibmcloud iam access-group-policy-create vpct-lab-admins \
  --roles Viewer \
  --resource-type resource-group \
  --resource "$(ibmcloud resource group vpct-lab --id)"
```

```text
Creating policy for access group vpct-lab-admins under account <redacted> as <redacted>...
OK
Policy <viewer-policy-id> for access group vpct-lab-admins was successfully created

Policy ID:   <viewer-policy-id>
Version:     <version>
Subject:     AccessGroupId-<access-group-uuid>
Roles:       Viewer
Resources:
             Resource Group ID     <resource-group-id>
             Resource Group Name   vpct-lab
             Memo                  Policy applies to the resource group
```

<!-- ev: policy-viewer -->

Create a second policy. With no service named, `--resource-group-name` applies the policy to all IAM-enabled services in `vpct-lab`. The roles are Administrator (platform) and Manager (service), which IBM names as the pair that gives full access to IAM-enabled services.

```sh
ibmcloud iam access-group-policy-create vpct-lab-admins \
  --roles Administrator,Manager \
  --resource-group-name vpct-lab
```

```text
Creating policy for access group vpct-lab-admins under account <redacted> as <redacted>...
OK
Policy <admin-policy-id> for access group vpct-lab-admins was successfully created

Policy ID:   <admin-policy-id>
Version:     <version>
Subject:     AccessGroupId-<access-group-uuid>
Roles:       Administrator, Manager
Resources:
             Resource Group ID     <resource-group-id>
             Resource Group Name   vpct-lab
             Memo                  Policy applies to the resource(s) within the resource group
```

<!-- ev: policy-admin -->

The policy names no service. It names only the resource group `vpct-lab`, so it gives no access to other resource groups.

**IBM's VPC page puts two resources in the Default group.** IBM's "Granting user permissions for VPC resources" page says that floating IPs and the boot volume of a server "are created in the Default resource group", and adds policies on Default for them. The series does not use Default. Every create command passes `vpct-lab`, and the policies in this chapter name only `vpct-lab`.

## Step 6: Check the policies

List the policies the group holds.

```sh
ibmcloud iam access-group-policies vpct-lab-admins
```

```text
Retrieving all policies of access group vpct-lab-admins under account <redacted> as <redacted>...
OK

Policy ID:   <admin-policy-id>
Subject:     AccessGroupId-<access-group-uuid>
Roles:       Administrator, Manager
Resources:
             Resource Group ID     <resource-group-id>
             Resource Group Name   vpct-lab
             Memo                  Policy applies to the resource(s) within the resource group




Policy ID:   <viewer-policy-id>
Subject:     AccessGroupId-<access-group-uuid>
Roles:       Viewer
Resources:
             Resource Group ID     <resource-group-id>
             Resource Group Name   vpct-lab
             Memo                  Policy applies to the resource group
```

<!-- ev: policies-list -->

The output lists two policies, in either order. One has the roles `Administrator, Manager` and the memo "Policy applies to the resource(s) within the resource group". The other has the role `Viewer` and the memo "Policy applies to the resource group". Both name the resource group `vpct-lab`.

In the console, go to **Manage** > **Access (IAM)** > **Access groups** and open `vpct-lab-admins`. The **Access** tab shows two rows. "All Identity and Access enabled services" on the `vpct-lab` resource group has the roles Administrator and Manager. "Resource group only" on the `vpct-lab` resource group has the role Viewer.

![The Access tab of the vpct-lab-admins access group, with two policies on the vpct-lab resource group: Administrator and Manager on all Identity and Access enabled services, and Viewer on the resource group only](images/11/access-group-vpct-lab-admins-access-tab.png)

<!-- ev: screenshot-access-tab -->

IBM states that changes to IAM access policies for VPC can take up to 10 minutes to take effect.

## Step 7: Add users to the group

Do not add users in the lab account. It is shared with other teams, and the group gives full access to everything in `vpct-lab`. This step shows how it is done in your own account.

A user must be invited to the account before they can join an access group. To invite a new user and add them to the group in one command, run the following. Replace the address with the person's email address.

```sh
ibmcloud account user-invite USER@EXAMPLE.COM --access-groups vpct-lab-admins
```

To add a user who is already in the account, run the following.

```sh
ibmcloud iam access-group-user-add vpct-lab-admins USER@EXAMPLE.COM
```

Each user must accept the invitation. IBM states that the invitation expires after 30 days. In the console, go to **Manage** > **Access (IAM)** > **Users**, click **Invite users**, and click **Add** next to the access group.

List the members of the group. A new group has none.

```sh
ibmcloud iam access-group-users vpct-lab-admins
```

```text
Retrieving all users of access group vpct-lab-admins as <redacted>...
OK
No user found
```

<!-- ev: ag-users -->

Members keep any access they hold individually, and receive the group's policies as well.

## Step 8: Target the resource group

Set the resource group for the CLI session, so commands that read the target use `vpct-lab`.

```sh
ibmcloud target -g vpct-lab
```

```text
Targeted resource group vpct-lab



API endpoint:     https://cloud.ibm.com
Region:           us-east
User:             <redacted>
Account:          <redacted> (<redacted>) <-> <redacted>
Resource group:   vpct-lab
```

<!-- ev: target-rg -->

The output shows `Resource group:` with the value `vpct-lab`. Targeting does not replace the explicit group on create commands.

## If it fails

- A command that creates the resource group is refused: the login lacks the Administrator role on **All Account Management services**.
- A command that creates the access group is refused: the login lacks the Administrator or Editor role on the IAM Access Groups service.
- A member of the group cannot see the resource group straight after Step 5: IBM states that policy changes can take up to 10 minutes to take effect. Wait and try again.
- `ibmcloud resource tag-attach` on the access group fails: the access group does not accept tags. Tag the resource group only.
- `Access group is not empty` from `access-group-delete`: the group still lists a member that was deleted a moment ago. Wait one minute and run the command again.
- `Resource groups with active instances can't be deleted` from `group-delete`: something is still in the group, including VPC resources such as an SSH key. Run `ibmcloud resource service-instances --type all -g vpct-lab`, which names what is left. Delete it, then run the command again.

## Next steps

Clean-up comes at the end of the series, not now, because every later chapter creates its resources in `vpct-lab`. When the whole series is done, and `vpct-lab` holds nothing, remove the access group, then the resource group. IBM states that a resource group can be deleted only if it contains no resources.

```sh
ibmcloud iam access-group-delete vpct-lab-admins -f
ibmcloud resource group-delete vpct-lab -f
```

Next is chapter 12, IAM for VPC: service authorizations and trusted profiles.

## Where these come from

- [Managing IBM Cloud resource groups for your account](https://cloud.ibm.com/docs/account?topic=account-rgs): creating a resource group, who can create one, and deleting one.
- [Streamlined access management with access groups](https://cloud.ibm.com/docs/iam?topic=iam-groups): creating an access group, assigning access and adding members.
- [Giving access to resources in resource groups](https://cloud.ibm.com/docs/account?topic=account-rgs_manage_access): the Viewer role on a resource group.
- [Granting user permissions for VPC resources](https://cloud.ibm.com/docs/vpc?topic=vpc-managing-user-permissions-for-vpc-resources): the team access scenario, the Default group, and the 10-minute delay.
- [Best practices for organizing resources and assigning access](https://cloud.ibm.com/docs/account?topic=account-account_setup): the Administrator and Manager pair, service roles, and access groups against trusted profiles.
- [Managing users in an account](https://cloud.ibm.com/docs/iam?topic=iam-iamuserinv): inviting users and the invitation period.
- [Creating and working with service IDs](https://cloud.ibm.com/docs/iam?topic=iam-serviceids): what a service ID is.
- [Managing user and access management tags for resources](https://cloud.ibm.com/docs/account?topic=account-tag): tag types and tagging rules.
