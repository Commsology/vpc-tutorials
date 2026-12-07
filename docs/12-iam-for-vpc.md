# Authorizing VPC services and a service ID in IBM Cloud IAM
<!-- evidence: executed -->
<!-- style: v1 -->

Let block storage use Key Protect keys and flow logs write to Object Storage, then add a service ID to the lab's access group for automation.

This is chapter 12 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 1, Foundations. It starts where chapter 11 ends: the `vpct-lab` resource group and the `vpct-lab-admins` access group exist, and the group has no members.

By the end you can do three things:

- Create a service-to-service authorization that covers only one resource group.
- Create a service ID, tag it, and add it to an access group.
- Log in as the service ID with its own API key and check what it can see.

![The IBM Cloud account with the resource group vpct-lab and the access group vpct-lab-admins. A new service ID, vpct-lab-tester, is in the access group. Two new authorizations let block storage read Key Protect and flow logs write to Object Storage, for instances in vpct-lab.](images/12/authorizations-and-service-id.drawio.svg)

[Download the diagram](images/12/authorizations-and-service-id.drawio.svg) to open and edit it in draw.io.

The diagram shows the account at the end of this chapter. Grey labels were built in earlier chapters or are built in later ones; bold labels are created here.

1. The service ID `vpct-lab-tester` is created, tagged and added to the access group `vpct-lab-admins`. It gets its own API key.
2. An authorization lets block storage (`server-protect`) read keys in Key Protect (`kms`) with the Reader role. It covers Key Protect instances in `vpct-lab` only.
3. An authorization lets flow log collectors (`flow-log-collector`) write to Object Storage (`cloud-object-storage`) with the Writer role. It covers Object Storage instances in `vpct-lab` only.
4. The service ID holds the access group's policies, so it sees the resource group `vpct-lab` and nothing else.

## Terms used in this tutorial

- **Service-to-service authorization**: an IAM policy that gives one service (the source) a role on another service (the target). IBM's pages also call it an authorization policy.
- **Source service**: the service that is granted access. In this chapter, block storage and flow logs.
- **Target service**: the service that is accessed. In this chapter, Key Protect and Object Storage.
- **Service ID**: an identity for an application, in the way a user ID identifies a person. It is not tied to a user, so it stays when a user leaves the account.
- **Service ID API key**: the credential an application uses to log in as a service ID. It gets the access the service ID has.

## Before you begin

You need:

- The `vpct-lab` resource group and the `vpct-lab-admins` access group with its policies, from chapter 11.
- The IBM Cloud CLI logged in as yourself, from chapter 10, with the region and resource group targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

To create an authorization you need access to the target service, and you can grant only the level of access you hold on it. The account owner, or a user with the Administrator role on the Key Protect and Object Storage services, has enough.

## Other options

Later chapters need two authorizations: block storage to read root keys in Key Protect (chapter 42), and flow logs to write to an Object Storage bucket (chapter 62). Neither service instance exists yet, so this chapter scopes each authorization to the `vpct-lab` resource group. Any Key Protect or Object Storage instance created in that group later is covered.

How wide to make an authorization:

| Scope of the target | When to pick it | Notes |
|---|---|---|
| A resource group (this chapter) | The instances do not exist yet, or you want every instance in one group covered | Covers only instances in that group |
| One service instance | The instance exists and you want the narrowest grant | IBM's flow log steps use this, with `--target-service-instance-id` |
| All instances in the account | You own the whole account | IBM's block storage CLI example has no scope, so it covers every Key Protect instance in the account |

IBM's encryption planning page says not to filter the source service by resource group for VPC services. The commands in this chapter leave the source at all instances, as IBM says, and scope the target only.

Which identity automation runs as:

| Identity | When to pick it | Stored credential |
|---|---|---|
| Your own user API key (chapter 10) | You run commands yourself | Yes, your key |
| Service ID and API key (this chapter) | Automation outside IBM Cloud, such as Terraform on your computer or a test run | Yes, the service ID's key |
| Trusted profile with a compute resource identity | Code that runs on a virtual server in the VPC | No; the server logs in with its own identity |

## Step 1: Find the resource group ID

The authorization commands take the resource group's ID, not its name. Save it in a variable.

```sh
RG_ID=$(ibmcloud resource group vpct-lab --id)
echo "$RG_ID"
```

The command prints one 32-character ID.

## Step 2: Let block storage use keys in Key Protect

Block storage is the source service `server-protect`. Key Protect is the target service `kms`. IBM states the role is `Reader`.

```sh
ibmcloud iam authorization-policy-create server-protect kms Reader \
  --target-resource-group-id "$RG_ID"
```

```text
Creating authorization policy under account <redacted> as <redacted>
OK
Authorization policy <authorization-id> was created.

ID:                         <authorization-id>
Source service name:        server-protect
Source service instance:    All instances
Target service name:        kms
Target service instance:    All instances
Target resource group ID:   <resource-group-id>
Roles:                      Reader
```

<!-- ev: auth-block-kms -->

`Target resource group ID` shows the ID from Step 1, so the authorization covers Key Protect instances in `vpct-lab` only.

## Step 3: Let flow logs write to Object Storage

Flow log collectors are the source resource type `flow-log-collector` of the service `is`. Object Storage is the target service `cloud-object-storage`. IBM states the role is `Writer`.

```sh
ibmcloud iam authorization-policy-create is cloud-object-storage Writer \
  --source-resource-type flow-log-collector \
  --target-resource-group-id "$RG_ID"
```

```text
Creating authorization policy under account <redacted> as <redacted>
OK
Authorization policy <authorization-id> was created.

ID:                         <authorization-id>
Source service name:        is
Source service instance:    All instances
Source resource type:       flow-log-collector
Target service name:        cloud-object-storage
Target service instance:    All instances
Target resource group ID:   <resource-group-id>
Roles:                      Writer
```

<!-- ev: auth-flowlogs-cos -->

## Step 4: Check the authorizations

The account may hold other teams' authorizations. List only the ones scoped to `vpct-lab`.

```sh
ibmcloud iam authorization-policies | grep -B6 -A1 "$RG_ID"
```

```text
ID:                         <authorization-id>
Source service name:        is
Source service instance:    All instances
Source resource type:       flow-log-collector
Target service name:        cloud-object-storage
Target service instance:    All instances
Target resource group ID:   <resource-group-id>
Roles:                      Writer
--

ID:                         <authorization-id>
Source service name:        server-protect
Source service instance:    All instances
Target service name:        kms
Target service instance:    All instances
Target resource group ID:   <resource-group-id>
Roles:                      Reader
```

<!-- ev: auth-list -->

Authorizations take no name and no tags. Keep the two IDs in your notes so that you can delete them at the end of the series.

## Step 5: Create the service ID and tag it

```sh
ibmcloud iam service-id-create vpct-lab-tester \
  -d "Runs the VPC tutorials; member of vpct-lab-admins"
```

```text
Creating service ID vpct-lab-tester bound to current account as <redacted>...
OK
Service ID vpct-lab-tester is created successfully

ID            ServiceId-<service-id-uuid>
Name          vpct-lab-tester
Description   Runs the VPC tutorials; member of vpct-lab-admins
CRN           <service-id-crn>
Version       <version>
Locked        false
```

<!-- ev: sid-create -->

A service ID accepts user tags. Tag it like every other resource in the series. Directly after the service ID is created, the command can print `The resource is not found`. Wait one minute and run it again.

```sh
ibmcloud resource tag-attach --resource-name vpct-lab-tester \
  --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:1,chapter:12"
```

```text
The tags were attached
```

<!-- ev: sid-tag -->

## Step 6: Add the service ID to the access group

`access-group-service-id-add` takes the service ID's UUID, not its name. With the name, the command fails with `Service ID 'vpct-lab-tester' was not found.`

```sh
SID=$(ibmcloud iam service-id vpct-lab-tester --uuid)
ibmcloud iam access-group-service-id-add vpct-lab-admins "$SID"
ibmcloud iam access-group-service-ids vpct-lab-admins
```

```text
Adding ServiceId-<service-id-uuid> to access group vpct-lab-admins as <redacted>
OK
ServiceId-<service-id-uuid> added successfully
Retrieving all service IDs of access group vpct-lab-admins as <redacted>
OK
ID                                               IAM ID                                               NAME
ServiceId-<service-id-uuid>   iam-ServiceId-<service-id-uuid>   vpct-lab-tester
```

<!-- ev: sid-group -->

The service ID now holds the access group's policies from chapter 11.

## Step 7: Create an API key for the service ID

Write the key to a file that only you can read. Do not print it.

```sh
ibmcloud iam service-api-key-create vpct-lab-tester-key vpct-lab-tester \
  -d "Key for vpct-lab-tester" \
  --file ~/vpct/vpct-lab-tester.json >/dev/null && echo created
chmod 600 ~/vpct/vpct-lab-tester.json
```

```text
created
```

<!-- ev: sid-key -->

## Step 8: Log in as the service ID and check its access

```sh
ibmcloud login --apikey @$HOME/vpct/vpct-lab-tester.json -r us-east -g vpct-lab
ibmcloud is vpcs
ibmcloud resource groups
```

```text
User:             ServiceId-<service-id-uuid> (vpct-lab-tester)
Account:          <redacted>
Resource group:   vpct-lab

Listing vpcs in resource group vpct-lab and region us-east under account <redacted> as user ServiceId-<service-id-uuid>...
ID                                          Name        Status      Classic access   Default network ACL     Default security group   Resource group   Health state   DNS Hub   DNS Resolver Type
<vpc-id>   vpct-prod   available   false            vpct-prod-default-acl   vpct-prod-default-sg     vpct-lab         ok             false     system

Name       ID                                 Default Group   State
vpct-lab   <resource-group-id>   false           ACTIVE
```

<!-- ev: sid-login -->

The service ID sees the `vpct-lab` resource group and nothing else, which is the access chapter 11 gave the group. The VPC is listed only if you have already built `vpct-prod` in series 2.

Log in as yourself again. With no `--apikey`, the CLI uses `IBMCLOUD_API_KEY` from `~/vpct/.env`, which chapter 10 set.

```sh
ibmcloud login -r us-east -g vpct-lab
```

```text
User:             <your-user-name>
Account:          <redacted>
Resource group:   vpct-lab
```

<!-- ev: sid-login-back -->

## If it fails

- `Service ID 'vpct-lab-tester' was not found.` from `access-group-service-id-add`: pass the UUID from `ibmcloud iam service-id vpct-lab-tester --uuid`, not the name.
- The service ID cannot see `vpct-lab` straight after Step 6: IBM states that policy changes can take up to 10 minutes to take effect. Wait and try again.
- `authorization-policy-create` is refused: your login does not hold enough access on the target service. You can grant only the access you hold.

## Next steps

Keep the service ID, its access group membership and the two authorizations: later chapters use them. Keep the key file in `~/vpct` only while you use it. To delete the key:

```sh
ibmcloud iam service-api-key-delete vpct-lab-tester-key vpct-lab-tester -f
rm ~/vpct/vpct-lab-tester.json
```

```text
Deleting API key vpct-lab-tester-key of service ID vpct-lab-tester under account <redacted> as <redacted>...
OK
Service ID API key vpct-lab-tester-key ApiKey-<api-key-id> is deleted
```

<!-- ev: sid-key-delete -->

When the whole series is done, delete the authorizations by ID with `ibmcloud iam authorization-policy-delete <authorization-id> -f`, then the service ID with `ibmcloud iam service-id-delete vpct-lab-tester -f`. IBM states that deleting a service ID also deletes its API keys and policies.

Next is chapter 13, regions, zones and what a VPC is.

## Where these come from

- [Granting access between services](https://cloud.ibm.com/docs/iam?topic=iam-serviceauth): source and target services, who can create an authorization, scoping the target, and deleting one.
- [Establishing service-to-service authorizations for Block Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-block-s2s-auth): `server-protect`, `kms` and the `Reader` role.
- [Planning data encryption for VPC resources](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-encryption-planning): do not filter VPC source services by resource group.
- [Creating a flow log collector](https://cloud.ibm.com/docs/vpc?topic=vpc-ordering-flow-log-collector): `flow-log-collector`, `cloud-object-storage` and the `Writer` role.
- [Creating and working with service IDs](https://cloud.ibm.com/docs/iam?topic=iam-serviceids): what a service ID is, and what deleting one removes.
- [Managing service ID API keys](https://cloud.ibm.com/docs/iam?topic=iam-serviceidapikeys): a service ID API key gets the service ID's access.
- [Logging in as a Virtual Server Instance Compute Resource Identity](https://cloud.ibm.com/docs/cli?topic=cli-vsi-cri-login): trusted profiles for code on a virtual server.
- [Granting user permissions for VPC resources](https://cloud.ibm.com/docs/vpc?topic=vpc-managing-user-permissions-for-vpc-resources): the 10-minute delay for policy changes.
