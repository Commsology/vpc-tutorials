# Restricting Object Storage and Key Protect to your VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Create a network zone for vpct-prod and context-based restrictions on one Object Storage and one Key Protect instance, so requests from outside the VPC fail.

This is chapter 61 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 6, Private access and security. It starts where chapter 60 ends: `vpct-prod-cos-vpe` and `vpct-prod-kp-vpe` give the VPC a private address for each service. This chapter makes the services refuse requests that do not come from the VPC.

The lab account is shared with other teams. Every rule here names one service instance, never a whole service.

By the end you can do five things:

- Create a network zone that holds the VPC `vpct-prod`.
- Create rules for the Object Storage instance `vpct-cos` and the Key Protect instance `vpct-key-protect`, first in report-only mode.
- Read what the report-only rules would have blocked.
- Enforce both rules, and show a request from outside the VPC fail and a request from inside succeed.
- Say what a rule on a key service can break.

![Context-based restriction rules in the account-wide services row. The rules vpct-cos-vpc-only and vpct-key-protect-vpc-only limit Object Storage vpct-cos and Key Protect vpct-key-protect to the network zone that holds the VPC vpct-prod. A request from a laptop outside the VPC is denied, and a request from a server in vpct-prod succeeds.](images/61/cbr-rules.drawio.svg)

[Download the diagram](images/61/cbr-rules.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The network zone `vpct-prod-vpc-zone` holds the VPC `vpct-prod`.
2. The rule `vpct-cos-vpc-only` limits the Object Storage instance `vpct-cos` to that zone.
3. The rule `vpct-key-protect-vpc-only` limits the Key Protect instance `vpct-key-protect` to that zone.
4. The network zone `vpct-server-protect-zone` holds the service `server-protect`, through which VPC block storage reaches Key Protect. It is a second context of the Key Protect rule.
5. With both rules enforced, a request from a laptop outside the VPC gets 403 and a request from a server in `vpct-prod` gets 200.

## Terms used in this tutorial

- **Context-based restriction (CBR)**: a rule that allows access to a resource only when the request comes from an allowed network location. It applies in addition to IAM.
- **Network zone**: a list of allowed locations: IP addresses, ranges, subnets, VPCs or services.
- **Rule**: ties one or more resources to one or more zones, and has an enforcement mode.
- **Enforcement mode**: `Enable` denies requests that do not match and reports them in Activity Tracker Event Routing. `Report-only` allows everything and logs what a rule would deny. `Disable` does nothing.
- **Service instance attribute**: the part of a rule that limits it to one instance of a service.

## Before you begin

- Chapter 60 done, with the two endpoint gateways stable. Chapters 42 and 46 done: `vpct-key-protect`, `vpct-cos` and its bucket.
- A role of Administrator on the context-based restrictions service, and a policy on each target service. IBM says rule actions need a policy on the target service and zone actions need a policy on the restrictions service.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Network zone | `vpct-prod-vpc-zone` |
| Rule for Object Storage | `vpct-cos-vpc-only` |
| Rule for Key Protect | `vpct-key-protect-vpc-only` |
| Network zone for VPC volume encryption | `vpct-server-protect-zone` |

## Other options

How to limit who can reach a service instance:

| Option | When to pick it | Notes |
|---|---|---|
| Context-based restriction (this chapter) | Limit by where a request comes from, on top of IAM | Zones and rules are account objects |
| IAM policy | Limit by who is asking | Does not look at the network |
| Bucket firewall | The legacy Object Storage setting | IBM's Object Storage tutorial links a page on how it relates to context-based restrictions. This chapter does not use it |

## Step 1: Make the zone

Install the plug-in and make the zone, with the VPC `vpct-prod` as its only address:

```sh
ibmcloud plugin install cbr
VPC=$(ibmcloud is vpc vpct-prod --output json | jq -r .crn)
ibmcloud cbr zone-create --name vpct-prod-vpc-zone --description "requests from vpct-prod" --vpc $VPC
ZONE=$(ibmcloud cbr zones --output json | jq -r '(.zones // .)[] | select(.name == "vpct-prod-vpc-zone") | .id')
```

```text
$ VPC=$(ibmcloud is vpc vpct-prod --output json | jq -r .crn)
$ ibmcloud cbr zone-create --name vpct-prod-vpc-zone --description "requests from vpct-prod" --vpc $VPC
...
OK
                                                                                                                                                                
id                    000000000000e5a00000000000000005
crn                   crn:v1:bluemix:public:context-based-restrictions:global:a/<redacted>::zone:000000000000e5a00000000000000005
address_count         1
excluded_count        0
name                  vpct-prod-vpc-zone
account_id            <redacted>
description           requests from vpct-prod
addresses             1 VPC
excluded              No addresses
href                  https://cbr.cloud.ibm.com/v1/zones/000000000000e5a00000000000000005
created_at            2026-10-30T18:18:09.980Z
created_by_id         <redacted>
last_modified_at      2026-10-30T18:18:09.980Z
last_modified_by_id   <redacted>
```
<!-- ev: zone -->

IBM says that to allow access from a VPC to public endpoints, you add the public gateway addresses to the zone as well. This zone has no public gateway address, so requests that leave the VPC through the public gateway of chapter 24 do not match it.

## Step 2: Make the rules, report-only

A rule has no name field. The description carries the name. Each rule names one service instance:

```sh
COS_GUID=$(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].guid')
KP_ID=$(ibmcloud resource service-instance vpct-key-protect --output json | jq -r '.[0].guid')
ibmcloud cbr rule-create --description "vpct-cos-vpc-only" --service-name cloud-object-storage --service-instance $COS_GUID --zone-id $ZONE --enforcement-mode report
ibmcloud cbr rule-create --description "vpct-key-protect-vpc-only" --service-name kms --service-instance $KP_ID --zone-id $ZONE --enforcement-mode report
```

```text
$ ibmcloud cbr rule-create --description "vpct-cos-vpc-only" --service-name cloud-object-storage --service-instance $COS_GUID --zone-id $ZONE --enforcement-mode report
...
OK
                                                                                                                                                          
id                    000000000000e5a00000000000000006
crn                   crn:v1:bluemix:public:context-based-restrictions:global:a/<redacted>::rule:000000000000e5a00000000000000006
description           vpct-cos-vpc-only
enforcement_mode      report
operations            1 API Type
contexts              1 Context
resources                                                                      
                      serviceInstance   0000014e-0000-4000-8000-00000000014e
                      serviceName       cloud-object-storage
                                                                                            
href                  https://cbr.cloud.ibm.com/v1/rules/000000000000e5a00000000000000006
created_at            2026-10-30T18:18:45.909Z
created_by_id         <redacted>
last_modified_at      2026-10-30T18:18:45.909Z
last_modified_by_id   <redacted>
$ ibmcloud cbr rule-create --description "vpct-key-protect-vpc-only" --service-name kms --service-instance $KP_ID --zone-id $ZONE --enforcement-mode report
...
OK
                                                                                                                                                          
id                    000000000000e5a00000000000000007
crn                   crn:v1:bluemix:public:context-based-restrictions:global:a/<redacted>::rule:000000000000e5a00000000000000007
description           vpct-key-protect-vpc-only
enforcement_mode      report
operations            1 API Type
contexts              1 Context
resources                                                                      
                      serviceInstance   0000013c-0000-4000-8000-00000000013c
                      serviceName       kms
                                                                                            
href                  https://cbr.cloud.ibm.com/v1/rules/000000000000e5a00000000000000007
created_at            2026-10-30T18:18:46.966Z
created_by_id         <redacted>
last_modified_at      2026-10-30T18:18:46.966Z
last_modified_by_id   <redacted>
```
<!-- ev: rules -->

IBM's tutorial suggests a bucket scope as an alternative: give the bucket name as the resource. This chapter scopes to the instance.

## Step 3: See what the rules would block

Request something from your laptop, which is outside the VPC, while the rules are report-only:

```sh
ibmcloud cos buckets --ibm-service-instance-id $COS_GUID
ibmcloud kp keys -i $KP_ID
```

```text
$ ibmcloud cos buckets --ibm-service-instance-id $COS_GUID   (from the laptop, outside the VPC, report-only)
1 bucket found in your account:

Name                  Date Created (UTC)   
vpct-backups-nrt29b   Oct 30, 2026 at 18:03:54   
$ ibmcloud kp keys -i $KP_ID
Targeting endpoint: https://us-east.kms.cloud.ibm.com
Retrieving keys...
The Key Protect instance does not have any associated keys.
```
<!-- ev: orep -->

Both requests succeed. IBM says report-only logs every attempt to access resources in the account, so the events show who would have been denied.

## Step 4: Enforce the rules

Set both rules to `enabled`, then repeat the two requests from your laptop:

```sh
ibmcloud cbr rule-patch <cos-rule-id> --enforcement-mode enabled
ibmcloud cbr rule-patch <kp-rule-id> --enforcement-mode enabled
ibmcloud cos buckets --ibm-service-instance-id $COS_GUID
ibmcloud kp keys -i $KP_ID
```

```text
$ ibmcloud cbr rule-patch $COS_RULE --enforcement-mode enabled
OK
description           vpct-cos-vpc-only
enforcement_mode      enabled
$ ibmcloud cbr rule-patch $KP_RULE --enforcement-mode enabled
OK
description           vpct-key-protect-vpc-only
enforcement_mode      enabled
```
<!-- ev: enable -->

The Object Storage request is denied at once. The Key Protect rule takes about four minutes to apply everywhere: during that time the same request sometimes succeeds and sometimes fails. Wait until it fails every time:

```text
$ ibmcloud cos buckets --ibm-service-instance-id $COS_GUID   (from the laptop, rules enabled)
FAILED
Access to the IBM Cloud account was denied — please verify that the Service Instance ID / CRN is valid, and ensure the correct endpoint URL is being used (check using ‘ibmcloud cos config list’).
$ ibmcloud kp keys -i $KP_ID   (about five minutes after enabling)
FAILED
kp.Error: msg='Unauthorized: Either the user does not have access to the specified resource, the resource does not exist, or the region is incorrectly set'
```
<!-- ev: oen -->

Now send the same requests from a server in `vpct-prod` through the gateways of chapter 60. Send the token on standard input, so it does not appear in the process list:

```sh
TOK=$(ibmcloud iam oauth-tokens --output json | jq -r '.iam_token')
ssh ubuntu@<server-address> "curl -s -o /dev/null -w '%{http_code}\n' -H @- https://s3.direct.us.cloud-object-storage.appdomain.cloud/<bucket>" <<< "Authorization: $TOK"
ssh ubuntu@<server-address> "curl -s -o /dev/null -w '%{http_code}\n' -H @- -H 'Bluemix-Instance: $KP_ID' https://private.us-east.kms.cloud.ibm.com/api/v2/keys" <<< "Authorization: $TOK"
```

```text
$ curl -s -o /dev/null -w "%{http_code}
" -H @- https://s3.direct.us.cloud-object-storage.appdomain.cloud/vpct-backups-nrt29b   (on a vpct-prod server; token on standard input)
200
$ curl -s -o /dev/null -w "%{http_code}
" -H @- -H "Bluemix-Instance: $KP_ID" https://private.us-east.kms.cloud.ibm.com/api/v2/keys
200
$ the same COS request from the laptop, for comparison
403
```
<!-- ev: ins -->

A request from inside the VPC returns 200. The same request from the laptop returns 403.

## Step 5: Check that a key service still works for the services that use it

An enforced rule on a key service can stop other services from using the key. Create a root key from the server inside the VPC, then create an encrypted volume with it:

```sh
ibmcloud is volume-create vpct-cbr-test-vol general-purpose us-east-1 --capacity 10 --encryption-key <root-key-crn> --resource-group-name vpct-lab
```

```text
$ ibmcloud is volume-create vpct-cbr-test-vol general-purpose us-east-1 --capacity 10 --encryption-key $KEY_CRN --resource-group-name vpct-lab   (rules enabled)
Creating volume vpct-cbr-test-vol in resource group vpct-lab
FAILED
Failed to create volume.

FAILED
Error code: volume_encryption_key_not_authorized
Error message: You are not authorized to access the provided volume encryption key.
Trace ID: 0000014f-0000-4000-8000-00000000014f

$ ibmcloud cbr rule-patch $KP_RULE --enforcement-mode report
OK
description           vpct-key-protect-vpc-only
enforcement_mode      report
$ ibmcloud is volume-create ...   (Key Protect rule report-only)
Creating volume vpct-cbr-test-vol in resource group vpct-lab
ID                                     r014-00000150-0000-4000-8000-000000000150
Status                                 pending
```
<!-- ev: vol1 -->

With the rule in report-only mode the same command succeeds, so the rule is what blocks it. VPC block storage reaches Key Protect as the service `server-protect`. Make a zone for that service and add it as a second context of the Key Protect rule:

```sh
ibmcloud cbr zone-create --name vpct-server-protect-zone --description "VPC volume encryption service" --service-ref service_name=server-protect
SP=$(ibmcloud cbr zones --output json | jq -r '(.zones // .)[] | select(.name == "vpct-server-protect-zone") | .id')
ibmcloud cbr rule-update <kp-rule-id> --description vpct-key-protect-vpc-only --service-name kms --service-instance $KP_ID --context-attributes networkZoneId=$ZONE --context-attributes networkZoneId=$SP --enforcement-mode enabled
```

```text
$ ibmcloud cbr zone-create --name vpct-server-protect-zone --description "VPC volume encryption service" --service-ref service_name=server-protect
id                    000000000000e5a00000000000000008
name                  vpct-server-protect-zone
$ ibmcloud cbr rule-update $KP_RULE --description vpct-key-protect-vpc-only --service-name kms --service-instance $KP_ID --context-attributes networkZoneId=$ZONE --context-attributes networkZoneId=$SP --enforcement-mode enabled
OK
contexts              2 Contexts
$ ibmcloud is volume-create vpct-cbr-test-vol general-purpose us-east-1 --capacity 10 --encryption-key $KEY_CRN --resource-group-name vpct-lab
Creating volume vpct-cbr-test-vol in resource group vpct-lab

ID                                     r014-00000151-0000-4000-8000-000000000151
Name                                   vpct-cbr-test-vol
Status                                 pending
Attachment state                       unattached
Capacity                               10
```
<!-- ev: spzone -->

The volume create now succeeds, and a request from the laptop is still denied. Two contexts mean a request is allowed if it matches either. A zone for the service named `is` did not help: the volume create still failed.

## What can go wrong

- A zone that does not hold the address a request comes from. A request through the public gateway has the gateway's address, not the VPC.
- A rule on a whole service instead of one instance. In a shared account that denies other teams.
- A rule on a key service that blocks the service that uses the key. Test an encrypted resource after enforcing, and wait about four minutes before you trust a denial.

## Next steps

Chapter 62 turns on flow logs and sends them to the bucket. Chapter 62 checks whether the enforced bucket rule affects that write.

To remove what this chapter made, delete the rules, then the zones. Delete the rules first, because a zone in use by a rule cannot be deleted. Then delete the test root key:

```sh
ibmcloud cbr rule-delete <rule-id>
ibmcloud cbr zone-delete <zone-id>
ibmcloud kp key delete <root-key-id> -i $KP_ID -f
```

```text
$ ibmcloud cbr rule-delete 000000000000e5a00000000000000006
OK
$ ibmcloud cbr rule-delete 000000000000e5a00000000000000007
OK
$ ibmcloud cbr zone-delete 000000000000e5a00000000000000005
OK
$ ibmcloud cbr zone-delete 000000000000e5a00000000000000009
OK
$ ibmcloud cbr zone-delete 000000000000e5a00000000000000008
OK
$ ibmcloud cbr rules
OK
$ ibmcloud cbr zones
OK
```
<!-- ev: teardown -->

## Where these come from

- [Creating context-based restrictions](https://cloud.ibm.com/docs/iam?topic=iam-context-restrictions-create): zones, rules, enforcement modes, the VPC and public gateway note.
- [Securing data using context-based restrictions](https://cloud.ibm.com/docs/cloud-object-storage?topic=cloud-object-storage-cos-tutorial-cbr): scoping a rule to one Object Storage instance, the 403 check.
- [Monitoring context-based restrictions](https://cloud.ibm.com/docs/iam?topic=iam-cbr-monitor): report-only mode and the events.
- [Planning for virtual private endpoint gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-planning-considerations): cross-account gateways and rules.
