# Finding who changed a resource with Activity Tracker events
<!-- evidence: executed -->
<!-- style: v1 -->

Route VPC audit events to an Object Storage bucket with Activity Tracker Event Routing, make one change, and find the event that shows who made it.

This is chapter 63 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 6, Private access and security. It starts after chapter 62. The change is a security group that you create and delete. The events that record it go to a regional bucket.

By the end you can do five things:

- Create a regional bucket for audit events.
- Authorize Activity Tracker Event Routing to write to the Object Storage instance.
- Create a target and a route for the events of us-east.
- Make a change and find its event in the bucket.
- Say which Activity Tracker products IBM has retired.

![Activity Tracker Event Routing in the account-wide services row. The route vpct-audit-route sends the audit events of us-east to the target vpct-audit-target, which writes to a bucket in vpct-cos. A security group that is created and deleted in the VPC vpct-prod produces the events.](images/63/audit-events.drawio.svg)

[Download the diagram](images/63/audit-events.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The bucket `vpct-audit-<unique-suffix>` is created in us-east, in `vpct-cos`.
2. An authorization lets Activity Tracker write to `vpct-cos` with the role Object Writer.
3. The target `vpct-audit-target` points at the bucket.
4. The route `vpct-audit-route` sends the events of the location us-east to the target.
5. The security group `vpct-prod-audit-test-sg` is created and deleted in `vpct-prod`. Each action is an audit event.

## Terms used in this tutorial

- **Activity Tracker Event Routing**: IBM Cloud's router for audit events. It sends them to a target.
- **Target**: where events are collected. IBM lists Object Storage, IBM Cloud Logs and Event Streams.
- **Route**: a set of rules that says which events go to which targets. A rule matches an event by its location.
- **Location**: where an event happened. A location such as `us-east` also matches its zones. The location `global` holds global events.
- **Audit event**: a record that a user or service did something to a resource.

## Before you begin

- Chapter 46 done: the instance `vpct-cos`.
- The Activity Tracker Event Routing plug-in: `ibmcloud plugin install atracker`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Bucket | `vpct-audit-<unique-suffix>` in us-east |
| Authorization | Activity Tracker to `vpct-cos`, Object Writer |
| Target | `vpct-audit-target` |
| Route | `vpct-audit-route`, location `us-east` |
| Test change | security group `vpct-prod-audit-test-sg` |

## What IBM says about routes

- A route is global to the account, and is processed in every region where the service runs.
- An account can have up to 10 routes. By default it has none.
- A route can have 30 rules, a rule 8 locations and 3 targets.
- Routes are processed independently. An event that matches rules in two routes goes to both targets.
- An event that matches no rule, with no default target, is dropped.
- A route can take up to 1 hour to take effect.
- A rule matches an event only by its location. IBM's pages describe no filter by resource group or tag.

**The lab account is shared.** A route for `us-east` sends the audit events of every team's resources in us-east to the bucket, not only ours. The route here uses `us-east` and not `global`, so that events about users and access policies stay out of it.

## Other options

Where audit events can go:

| Option | When to pick it | Notes |
|---|---|---|
| Object Storage target (this chapter) | Keep events as files | Read with a download and a filter |
| IBM Cloud Logs target | Search events in a log service | Chapter 65 |
| Event Streams target | Feed events to another system | Not used here |

IBM has replaced the older products with Activity Tracker Event Routing and IBM Cloud Logs. Pages that still say "Activity tracking events for" a service describe events that Event Routing now delivers.

## Step 1: Create the bucket

```sh
COS_GUID=$(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].guid')
COS_CRN=$(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].crn')
ibmcloud cos bucket-create --bucket vpct-audit-<unique-suffix> --region us-east --class standard --ibm-service-instance-id $COS_GUID
```

```text
$ ibmcloud cos bucket-create --bucket vpct-audit-nrt29b --region us-east --class standard --ibm-service-instance-id $COS_GUID
OK
Details about bucket vpct-audit-nrt29b:
Region: us-east
Class: Standard
```
<!-- ev: bucket -->

## Step 2: Authorize Activity Tracker

IBM's command, with the instance CRN. The command accepts a CRN and stores the instance ID. List the existing authorizations first, because other teams in this account may already have one:

```sh
ibmcloud iam authorization-policies --output json | jq -c '.[] | select(.subjects[0].attributes[]?.value=="atracker") | {id, roles: [.roles[].display_name], target: ([.resources[0].attributes[]?|{(.name):.value}]|add|del(.accountId))}'
ibmcloud iam authorization-policy-create atracker cloud-object-storage "Object Writer" --target-service-instance-id $COS_CRN
```

```text
$ ibmcloud iam authorization-policies --output json | jq -c ...   (source service atracker)
{"id":"00000157-0000-4000-8000-000000000157","roles":["Sender"],"target":{"serviceName":"logs"}}
$ ibmcloud iam authorization-policy-create atracker cloud-object-storage "Object Writer" --target-service-instance-id $COS_CRN
Creating authorization policy
OK
Authorization policy 00000158-0000-4000-8000-000000000158 was created.

ID:                        00000158-0000-4000-8000-000000000158
Source service name:       atracker
Source service instance:   All instances
Target service name:       cloud-object-storage
Target service instance:   0000014e-0000-4000-8000-00000000014e
Roles:                     Object Writer
```
<!-- ev: auth -->

## Step 3: Create the target

```sh
ibmcloud atracker target create --name vpct-audit-target --type cloud_object_storage \
  --endpoint s3.us-east.cloud-object-storage.appdomain.cloud --bucket vpct-audit-<unique-suffix> \
  --target-crn $COS_CRN --service-to-service-enabled true
ibmcloud atracker target validate --target vpct-audit-target
```

```text
$ ibmcloud atracker target create --name vpct-audit-target --type cloud_object_storage --endpoint s3.us-east.cloud-object-storage.appdomain.cloud --bucket vpct-audit-nrt29b --target-crn $COS_CRN --service-to-service-enabled true
OK
Target                                                                                                                                                      
Name:                         vpct-audit-target
ID:                           00000159-0000-4000-8000-000000000159
CRN:                          crn:v1:bluemix:public:atracker:us-east:a/<redacted>::target:00000159-0000-4000-8000-000000000159
Region:                       us-east
Type:                         cloud_object_storage
COS Endpoint:                 s3.us-east.cloud-object-storage.appdomain.cloud
COS Target CRN:               crn:v1:bluemix:public:cloud-object-storage:global:a/<redacted>:0000014e-0000-4000-8000-00000000014e::
Service to Service Enabled:   true
COS Bucket:                   vpct-audit-nrt29b
Write Status:                 success
CreatedAt:                    2026-10-30T22:32:32.572Z
UpdatedAt:                    2026-10-30T22:32:32.572Z
Managed by:                   -
$ ibmcloud atracker target validate --target vpct-audit-target
OK
Target                                                                                                                                                      
Name:                         vpct-audit-target
ID:                           00000159-0000-4000-8000-000000000159
CRN:                          crn:v1:bluemix:public:atracker:us-east:a/<redacted>::target:00000159-0000-4000-8000-000000000159
Region:                       us-east
Type:                         cloud_object_storage
COS Endpoint:                 s3.us-east.cloud-object-storage.appdomain.cloud
COS Target CRN:               crn:v1:bluemix:public:cloud-object-storage:global:a/<redacted>:0000014e-0000-4000-8000-00000000014e::
Service to Service Enabled:   true
COS Bucket:                   vpct-audit-nrt29b
Write Status:                 success
CreatedAt:                    2026-10-30T22:32:32.572Z
UpdatedAt:                    2026-10-30T22:32:32.572Z
Managed by:                   -
```
<!-- ev: target -->

The write status in the output is `success` when the authorization works.

## Step 4: Create the route

```sh
TARGET_ID=$(ibmcloud atracker target get --target vpct-audit-target --output JSON | jq -r '.id')
ibmcloud atracker route create --name vpct-audit-route --target-ids $TARGET_ID --locations us-east
```

```text
$ TARGET_ID=$(ibmcloud atracker target get --target vpct-audit-target --output JSON | jq -r ".id")
$ ibmcloud atracker route create --name vpct-audit-route --target-ids $TARGET_ID --locations us-east
OK
Route                                                                                                                                 
Name:          vpct-audit-route
ID:            0000015a-0000-4000-8000-00000000015a
CRN:           crn:v1:bluemix:public:atracker:global:a/<redacted>::route:0000015a-0000-4000-8000-00000000015a
Version:       0
Rules:         [[00000159-0000-4000-8000-000000000159],[us-east]]
CreatedAt:     2026-10-30T22:33:10.711Z
UpdatedAt:     2026-10-30T22:33:10.711Z
API version:   2
Managed by:    -
```
<!-- ev: route -->

IBM says a route can take up to 1 hour to take effect. Look at the route again after a few minutes and wait before the next step.

## Step 5: Make a change

Create and delete a security group. Each action is an audit event:

```sh
ibmcloud is security-group-create vpct-prod-audit-test-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-delete vpct-prod-audit-test-sg --vpc vpct-prod -f
```

```text
$ ibmcloud is security-group-create vpct-prod-audit-test-sg vpct-prod --resource-group-name vpct-lab   (22:33:28 UTC, 18 seconds after the route was created)
Creating security group vpct-prod-audit-test-sg in resource group vpct-lab

ID               r014-0000015b-0000-4000-8000-00000000015b
Name             vpct-prod-audit-test-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-0000015b-0000-4000-8000-00000000015b
Created          2026-10-30T22:33:35+00:00
VPC              ID                                          Name
                 r014-0000006d-0000-4000-8000-00000000006d   vpct-prod
$ ibmcloud is security-group-delete vpct-prod-audit-test-sg --vpc vpct-prod -f   (22:33:40 UTC)
OK
Security group vpct-prod-audit-test-sg is deleted.
```
<!-- ev: change -->

## Step 6: Find the event

Events arrive in the bucket after a delay. List the objects, download them and search for the name of the security group:

```sh
ibmcloud cos objects --bucket vpct-audit-<unique-suffix> --region us-east --output json | jq -r '.Contents[].Key'
KEY=<key of the newest object>
ENCODED_KEY=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe="/"))' "$KEY")
TOK=$(ibmcloud iam oauth-tokens --output json | jq -r '.iam_token')
curl -s -H "Authorization: $TOK" "https://s3.us-east.cloud-object-storage.appdomain.cloud/vpct-audit-<unique-suffix>/$ENCODED_KEY" -o events.json
grep -c 'vpct-prod-audit-test-sg' events.json
```

```text
$ ibmcloud cos objects --bucket vpct-audit-nrt29b --region us-east --output json | jq -r ".Contents[].Key"   (3 minutes after the change)
<redacted>/us-east/2026-10-30T22/2026-10-30T22:33+01_0000015c-0000-4000-8000-00000000015c.log
<redacted>/us-east/2026-10-30T22/2026-10-30T22:34+01_0000015c-0000-4000-8000-00000000015c.log
<redacted>/us-east/2026-10-30T22/2026-10-30T22:35+00_0000015c-0000-4000-8000-00000000015c.log
activity-tracker-configuration-2026-10-30T22:32:43.868Z.log
activity-tracker-configuration-2026-10-30T22:32:48.992Z.log
(the object holding the test events is the 22:33 one; its content is JSON, not compressed; each line is {app, line, timestamp}, and line is an event as a JSON string)
$ jq -c ".line | fromjson | select(.target.name == \"vpct-prod-audit-test-sg\") | {action, outcome, initiator: .initiator.name, eventTime}" events.json
{"action":"is.security-group.security-group.create","outcome":"success","initiator":"<your-email>","eventTime":"2026-10-30T22:33:35.95+0000"}
{"action":"is.security-group.security-group.read","outcome":"success","initiator":"ServiceId-<id>","eventTime":"2026-10-30T22:33:39.93+0000"}
{"action":"is.security-group.security-group.delete","outcome":"success","initiator":"<your-email>","eventTime":"2026-10-30T22:33:44.84+0000"}
```
<!-- ev: find -->

The objects are not compressed. Each line is `{app, line, timestamp}`, and `line` is the event as a JSON string. Read the objects with `curl` and the IAM token, because the Object Storage plug-in's `object-get` crashes on some keys (chapter 62). Do not read events that are not yours.

The create and the delete each name your user as the initiator, with the action `is.security-group.security-group.create` or `.delete` and the outcome `success`. A `read` event also appears, with a service ID as the initiator: the platform read the group between your two commands.

The events were in the bucket about three minutes after the change, 3 minutes 30 seconds after the route was created. IBM says a route can take up to an hour. The object that held them also held 47 events from other teams.

## What can go wrong

- No events arrive. The route may not be active yet, the authorization may be missing, or the target's write status may be an error. Run `ibmcloud atracker target validate` again.
- The bucket holds other teams' events. That is expected in this account. Keep the bucket private, read only your own event, and delete the route, the target and the bucket in this session.
- A route with `global` also holds IAM events. This chapter leaves it out.

## Next steps

Do this in the same session, so other teams' events stay in the bucket for as short a time as possible. Delete the route, then the target, the objects, the bucket and the authorization. A target in use by a route cannot be deleted, per IBM:

```sh
ibmcloud atracker route rm --route vpct-audit-route --force
ibmcloud atracker target rm --target vpct-audit-target --force
ibmcloud cos object-delete --bucket vpct-audit-<unique-suffix> --region us-east --key <key> --force
ibmcloud cos bucket-delete --bucket vpct-audit-<unique-suffix> --region us-east --force
ibmcloud iam authorization-policy-delete <policy-id> -f
```

```text
$ ibmcloud atracker route rm --route vpct-audit-route --force
OK
Route with route name vpct-audit-route was successfully removed.
$ ibmcloud atracker target rm --target vpct-audit-target --force
OK
Target with target ID 00000159-0000-4000-8000-000000000159 was successfully removed.
$ ibmcloud cos object-delete --bucket vpct-audit-nrt29b --region us-east --key "$KEY" --force   (6 objects)
$ ibmcloud cos bucket-delete --bucket vpct-audit-nrt29b --region us-east --force
The specified bucket is not empty. Delete all the files in the bucket, then try again.
(events were still arriving after the route was removed; empty the bucket again, wait a minute, then delete it)
OK
Successfully deleted bucket 'vpct-audit-nrt29b'.

$ ibmcloud iam authorization-policy-delete 00000158-0000-4000-8000-000000000158 -f
OK
Authorization policy 00000158-0000-4000-8000-000000000158 is deleted successfully
$ ibmcloud atracker route ls   (afterwards)
OK
Name
example-team-route-us
example-team-route-eu-de
```
<!-- ev: teardown -->

Events kept arriving after the route was removed, so the bucket was not empty. Empty it again, wait a minute, then delete it.

Chapter 64 adds monitoring.

## Where these come from

- [Managing routes](https://cloud.ibm.com/docs/atracker?topic=atracker-route_v2): the limits, how rules match, the commands.
- [Managing COS targets](https://cloud.ibm.com/docs/atracker?topic=atracker-target_v2_cos): the authorization and the target commands.
- [About Activity Tracker Event Routing](https://cloud.ibm.com/docs/atracker?topic=atracker-about): the target types and the older products.
