# Encrypting VPC volumes with a Key Protect root key
<!-- evidence: executed -->
<!-- style: v1 -->

Create a Key Protect instance and a root key, authorize Block Storage to use it, and attach a volume encrypted with that key to an app server.

This is chapter 42 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 41 ends: `vpct-prod-app-z1-02` has no data volume. This chapter gives it one, encrypted with a key you own.

By the end you can do five things:

- Create a Key Protect instance and a root key in a named resource group.
- Create the service-to-service authorization Block Storage needs.
- Create a volume encrypted with that key.
- Read a volume's encryption type and key.
- Say what customer-managed encryption protects, and what it needs to keep working.

![The Key Protect instance vpct-key-protect holds the root key vpct-volume-root-key. An authorization lets Block Storage use the key. The volume vpct-prod-app-z1-02-data1, encrypted with that key, is attached to the server vpct-prod-app-z1-02 in zone us-east-1 of vpct-prod.](images/42/encrypted-volume.drawio.svg)

[Download the diagram](images/42/encrypted-volume.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` and the account-wide Key Protect service at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The Key Protect instance `vpct-key-protect` and the root key `vpct-volume-root-key` are created in us-east.
2. The authorization from Block Storage (`server-protect`) to Key Protect, with the Reader role, lets Block Storage use the key.
3. The volume `vpct-prod-app-z1-02-data1` is created in us-east-1 with that key. Its `Encryption` line is `user_managed`.
4. The attachment `vpct-prod-app-z1-02-data1-att` joins the volume to `vpct-prod-app-z1-02`.

## Terms used in this tutorial

- **Key Protect**: IBM Cloud's key management service. It stores root keys.
- **Customer root key (CRK)**: a key you own, held in Key Protect. IBM wraps each volume's passphrase with it.
- **Service-to-service authorization**: an IAM rule that lets one service use another. Here it lets Block Storage use Key Protect.
- **IBM-managed encryption**: the default. IBM holds the keys. Boot volumes, data volumes and file shares have it with no setup.
- **Customer-managed encryption**: encryption with a root key you own.

## Before you begin

- Chapters 33 and 41 done: `vpct-prod-app-z1-02` is running with no data volume.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

- The Key Protect plug-in: `ibmcloud plugin install key-protect`.

## What this chapter builds

| What | Name |
|---|---|
| Key Protect instance | `vpct-key-protect` |
| Root key | `vpct-volume-root-key` |
| Encrypted volume | `vpct-prod-app-z1-02-data1` |
| Its attachment | `vpct-prod-app-z1-02-data1-att` |

## Other options

How to encrypt a volume:

| Option | When to pick it | Notes |
|---|---|---|
| IBM-managed encryption (default) | No requirement to own the keys | Nothing to set up |
| Customer-managed, Key Protect Standard (this chapter) | You must own and rotate the key | Multi-tenant service, FIPS 140-2 Level 3 |
| Customer-managed, Key Protect Dedicated | Single-tenant key service | FIPS 140-3 Level 4 |
| Hyper Protect Crypto Services | You already have an instance | Deprecated. Existing instances work until 20 March 2027 |

## Step 1: Check for an existing authorization

The account is shared, and another team may already have the rule you need. A rule you did not create proves nothing about yours, so list first:

```sh
ibmcloud iam authorization-policies --output json | jq '.[] | select(.subjects[0].attributes[]?.value=="server-protect") | {id, roles: [.roles[].display_name], target: [.resources[0].attributes[]? | {name, value}]}'
```

```text
{
  "id": "000000a9-0000-4000-8000-0000000000a9",
  "roles": [
    "Reader"
  ],
  "target": [
    {
      "name": "accountId",
      "value": "<redacted>"
    },
    {
      "name": "serviceName",
      "value": "kms"
    },
    {
      "name": "resourceGroupId",
      "value": "0123456789abcdef0123456789abcdef"
    }
  ]
}
{
  "id": "000000aa-0000-4000-8000-0000000000aa",
  "roles": [
    "Reader"
  ],
  "target": [
    {
      "name": "accountId",
      "value": "<redacted>"
    },
    {
      "name": "serviceName",
      "value": "kms"
    }
  ]
}
{
  "id": "000000ab-0000-4000-8000-0000000000ab",
  "roles": [
    "Reader"
  ],
  "target": [
    {
      "name": "accountId",
      "value": "<redacted>"
    },
    {
      "name": "resourceGroupId",
      "value": "000000000000e5a00000000000000002"
    },
    {
      "name": "serviceName",
      "value": "kms"
    }
  ]
}
{
  "id": "000000ac-0000-4000-8000-0000000000ac",
  "roles": [
    "Reader"
  ],
  "target": [
    {
      "name": "accountId",
      "value": "<redacted>"
    },
    {
      "name": "serviceName",
      "value": "kms"
    }
  ]
}
```
<!-- ev: auth -->

## Step 2: Create the Key Protect instance and the root key

```sh
ibmcloud resource service-instance-create vpct-key-protect kms tiered-pricing us-east -g vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:42"
KP_ID=$(ibmcloud resource service-instance vpct-key-protect --output json | jq -r '.[0].guid')
ibmcloud kp region-set us-east
ibmcloud kp key create vpct-volume-root-key -i $KP_ID
```

```text
Creating service instance vpct-key-protect in resource group vpct-lab of account <redacted> as <redacted>...
OK
Service instance vpct-key-protect was created.

Name:                   vpct-key-protect
ID:                     crn:v1:bluemix:public:kms:us-east:a/<redacted>:000000ad-0000-4000-8000-0000000000ad::
GUID:                   000000ad-0000-4000-8000-0000000000ad
Location:               us-east
State:                  active
Type:                   service_instance
Sub Type:               kms
Allow Cleanup:          false
Locked:                 false
One-time credentials:   false
Created at:             2026-10-30T07:58:01Z
Updated at:             2026-10-30T07:58:04Z
Last Operation:
                        Status    create succeeded
                        Message   Completed create instance operation

OK
Targeting endpoint: https://us-east.kms.cloud.ibm.com
Creating key: 'vpct-volume-root-key', in instance: '000000ad-0000-4000-8000-0000000000ad'...
OK
Key ID                                 Key Name
000000ae-0000-4000-8000-0000000000ae   vpct-volume-root-key
/tmp/vpct/blk42.tmp:5: ==KEYS not found
```
<!-- ev: kp -->

The `ibmcloud kp` commands go to the region stored in the plug-in's own configuration, not to the region you targeted. Without `region-set` the plug-in used the region stored in its configuration, `eu-de` in the lab, and the key create failed with `Unauthorized`.

Read the key's CRN:

```sh
KEY_CRN=$(ibmcloud kp keys -c -i $KP_ID | grep vpct-volume-root-key | awk '{print $NF}')
echo $KEY_CRN
```

```text
crn:v1:bluemix:public:kms:us-east:a/<redacted>:000000ad-0000-4000-8000-0000000000ad:key:000000ae-0000-4000-8000-0000000000ae
```
<!-- ev: keys -->

## Step 3: Authorize Block Storage

Scope the rule to this instance, so that it is yours and no other team's rule makes it work:

```sh
ibmcloud iam authorization-policy-create server-protect kms Reader --target-service-instance-id $KP_ID
```

```text
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 000000af-0000-4000-8000-0000000000af was created.

ID:                        000000af-0000-4000-8000-0000000000af
Source service name:       server-protect
Source service instance:   All instances
Target service name:       kms
Target service instance:   000000ad-0000-4000-8000-0000000000ad
Roles:                     Reader
```
<!-- ev: authp -->

If the account already holds a rule with the same attributes, for example one left by an earlier run, this command fails with `policy_conflict_error` (status 409) and names the existing rule. The existing rule then does the work, and you need no new one.

IBM's own command in its authorization page omits the instance ID, which covers every Key Protect instance in the account. IBM says not to filter VPC source services by resource group.

## Step 4: Create the encrypted volume

```sh
ibmcloud is volume-create vpct-prod-app-z1-02-data1 general-purpose us-east-1 --capacity 10 \
  --encryption-key $KEY_CRN \
  --resource-group-name vpct-lab \
  --tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:42"
ibmcloud is volume vpct-prod-app-z1-02-data1 | grep -E '^(Status|Encryption|Profile|Capacity)'
```

```text
Creating volume vpct-prod-app-z1-02-data1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                     r014-000000b0-0000-4000-8000-0000000000b0
Name                                   vpct-prod-app-z1-02-data1
CRN                                    crn:v1:bluemix:public:is:us-east-1:a/<redacted>::volume:r014-000000b0-0000-4000-8000-0000000000b0
Status                                 pending
Attachment state                       unattached
Capacity                               10
IOPS                                   3000
Bandwidth(Mbps)                        393
Profile                                general-purpose
Encryption key                         crn:v1:bluemix:public:kms:us-east:a/<redacted>:000000ad-0000-4000-8000-0000000000ad:key:000000ae-0000-4000-8000-0000000000ae
Encryption                             user_managed
Resource group                         vpct-lab
Created                                2026-10-30T07:58:39+00:00
Zone                                   us-east-1
Health State                           inapplicable
Volume Attachment Instance Reference   -
Active                                 false
Adjustable IOPS                        false
Adjustable Capacity States             attached
Busy                                   false
Tags                                   chapter:42,owner:<your-user-name>,project:vpc-tutorials,series:4
Storage Generation                     1
Status                                 available
Capacity                               10
Profile                                general-purpose
Encryption key                         crn:v1:bluemix:public:kms:us-east:a/<redacted>:000000ad-0000-4000-8000-0000000000ad:key:000000ae-0000-4000-8000-0000000000ae
Encryption                             user_managed
```
<!-- ev: vol -->

The volume's `Encryption` line is `user_managed`. A volume without a key shows `provider_managed`. List the encrypted volumes of the account:

```sh
ibmcloud is volumes --encryption user_managed --resource-group-name vpct-lab
```

```text
Listing volumes in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name                        Status      Capacity   IOPS   Profile           Attachment state   Attachment type   Zone        Resource group   Catalog Offering Version   Catalog Offering Plan   Storage Generation   Software Attachments
r014-000000b0-0000-4000-8000-0000000000b0   vpct-prod-app-z1-02-data1   available   10         3000   general-purpose   unattached         -                 us-east-1   vpct-lab         -                          -                       1                    -
```
<!-- ev: list -->

## Step 5: Attach the volume

```sh
ibmcloud is instance-volume-attachment-add vpct-prod-app-z1-02-data1-att vpct-prod-app-z1-02 vpct-prod-app-z1-02-data1 --auto-delete true
```

```text
Creating volume attachment vpct-prod-app-z1-02-data1-att for instance vpct-prod-app-z1-02 under account <redacted> as user <redacted>...

ID                0757-000000b1-0000-4000-8000-0000000000b1
Name              vpct-prod-app-z1-02-data1-att
Volume            ID                                          Name
                  r014-000000b0-0000-4000-8000-0000000000b0   vpct-prod-app-z1-02-data1

Status            attaching
Bandwidth(Mbps)   393
Type              data
Device            -
Auto delete       true
Created           2026-10-30T07:58:53+00:00
```
<!-- ev: attach -->

Format and mount it as in chapter 41, Step 4.

## What the key controls

IBM wraps each volume's passphrase with your root key. With the authorization and the key in place, Block Storage can open the volume when it attaches. IBM's planning page lists disabling, enabling, rotating and deleting keys, and making data inaccessible, as things to plan for. Keep the key and the authorization for as long as the volume exists. This chapter does not disable or delete the key.

IBM describes what each action does to a server and its volumes:

- **Disabling the root key.** Running servers keep running and their volumes stay attached. A server that is stopped cannot restart, and a stand-alone encrypted volume cannot be attached. Enabling the key undoes this.
- **Deleting the root key.** Volumes and snapshots that the key protects become `unusable`, and a server that uses them is stopped. IBM allows 30 days to restore a deleted key. After that the data cannot be recovered. A key that Key Protect generated cannot be restored at all; only an imported key can.

## Next steps

Keep the instance, the key, the authorization and the volume: chapters 43 and 44 use them. To remove them later, delete the volume (or the server), then the key, then the Key Protect instance, then the authorization.

When the instance holds no keys, delete it by name:

```sh
ibmcloud resource service-instance-delete vpct-key-protect -g vpct-lab -f
```

```text
Service instance vpct-key-protect with ID crn:v1:bluemix:public:kms:us-east:...: is deleted successfully
```

<!-- ev: cleanup-4nov -->

The instance does not disappear at once. `ibmcloud resource reclamations` lists it with the state `SCHEDULED` and a date seven days after the delete. Key Protect bills while the instance exists and holds no keys.

Next is chapter 43, snapshots, clones and consistency groups.

## Where these come from

- [Planning data encryption for IBM Cloud VPC resources](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-encryption-planning): IBM-managed against customer-managed, Standard against Dedicated, the setup order.
- [Establishing service-to-service authorizations for Block Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-block-s2s-auth): the `server-protect` to `kms` Reader rule.
- [Creating Block Storage volumes with customer-managed encryption](https://cloud.ibm.com/docs/vpc?topic=vpc-block-storage-vpc-encryption): `volume-create --encryption-key`, the key CRN, volume naming.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `volume-create`, `volumes --encryption`.
- [Managing data encryption for IBM Cloud VPC resources](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-encryption-managing): what disabling, enabling and deleting a root key does to servers, volumes and snapshots.
