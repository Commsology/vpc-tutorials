# Capturing VPC flow logs and finding a blocked connection
<!-- evidence: executed -->
<!-- style: v1 -->

Send flow logs for vpct-prod to a regional Object Storage bucket, make a connection that a security group blocks, then find it in the logs with a query.

This is chapter 62 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 6, Private access and security. It starts after chapters 25 and 27: the app server `vpct-prod-app-z1-01` and the bastion exist. Chapter 46 made a cross-region bucket. Flow logs cannot use one, so this chapter makes a regional bucket.

By the end you can do six things:

- Create a regional bucket in the same region as the VPC.
- Authorize flow log collectors to write to the Object Storage instance.
- Create a flow log collector for `vpct-prod`.
- Make a connection that a security group blocks.
- Download a flow log object and find the blocked connection with `jq`.
- Say what flow logs do not capture.

![The VPC vpct-prod in region us-east. A new flow log collector, vpct-prod-flow-log, writes to a regional bucket in the Object Storage instance vpct-cos. A connection from a web server to the app server vpct-prod-app-z1-01 on port 9090 is rejected, and one on port 22 is accepted.](images/62/flow-logs.drawio.svg)

[Download the diagram](images/62/flow-logs.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The bucket `vpct-flowlogs-<unique-suffix>` is created in us-east, in the Object Storage instance `vpct-cos`.
2. An authorization lets flow log collectors write to `vpct-cos` with the role Writer.
3. The flow log collector `vpct-prod-flow-log` has the VPC `vpct-prod` as its target.
4. A connection from a server in `vpct-prod-web-sg` to the app server on port 9090 is blocked by a security group. The connection on port 22 is accepted.
5. The collector writes the flow logs to the bucket about every 5 minutes.

## Terms used in this tutorial

- **Flow log collector**: the VPC resource that collects flow logs for a target and writes them to a bucket.
- **Flow log**: a summary of the traffic of one connection between two virtual network interfaces in a time window. It describes accepted traffic or rejected traffic, never both.
- **Target**: what the collector watches: a VPC, a subnet, an instance, a network interface or a virtual network interface.
- **Authorization**: an IAM policy that lets one service use another. Flow log collectors need one for Object Storage.
- **Rejected flow**: a flow whose packets a security group or a network ACL blocked.

## Before you begin

- Chapter 25 done: `vpct-prod-app-z1-01`. A server in `vpct-prod` that is a member of `vpct-prod-web-sg` and that you can log in to. Chapter 46 done: the instance `vpct-cos`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Bucket | `vpct-flowlogs-<unique-suffix>` in us-east |
| Authorization | Flow log collectors to `vpct-cos`, Writer |
| Collector | `vpct-prod-flow-log`, target `vpct-prod` |

## What IBM says about flow logs

- A collector can target a VPC, a subnet, an instance, an interface or an unattached virtual network interface. IBM says the finest granularity wins when several collectors overlap.
- The bucket must be a single-region bucket in the same region as the target.
- Objects are written about every 5 minutes, or sooner when the collector reaches 100 KB of flows.
- Flow logs collect TCP and UDP traffic, not ICMP.
- IBM's planning page for endpoint gateways lists IBM Cloud Flow Logs for VPC as not supported for them. Chapter 60 built two gateways.
- Each object is gzip-compressed JSON. Each flow has an `action` of `accepted` or `rejected`, a `direction` of `I` or `O`, and the addresses and ports of its first packet.
- IBM says to view or analyze flow logs with IBM Analytics Engine, and that Data Engine is deprecated. This chapter reads one object with `jq` instead.

## Other options

Where flow logs can go:

| Option | When to pick it | Notes |
|---|---|---|
| Object Storage bucket (this chapter) | The only place a flow log collector writes | Regional bucket, same region as the target |
| Analytics Engine | Querying many objects | The tool IBM names for analysis ([Viewing flow log objects](https://cloud.ibm.com/docs/vpc?topic=vpc-fl-analyze)). Not used here |
| Cloud Logs | Platform logs and server logs | Flow logs do not go there; chapter 65 covers Cloud Logs |

## Step 1: Create the bucket

```sh
COS_GUID=$(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].guid')
ibmcloud cos bucket-create --bucket vpct-flowlogs-<unique-suffix> --region us-east --class standard --ibm-service-instance-id $COS_GUID
```

```text
$ ibmcloud cos bucket-create --bucket vpct-flowlogs-nrt29b --region us-east --class standard --ibm-service-instance-id $COS_GUID
OK
Details about bucket vpct-flowlogs-nrt29b:
Region: us-east
Class: Standard
$ ibmcloud cos bucket-location-get --bucket vpct-flowlogs-nrt29b
Details about bucket vpct-flowlogs-nrt29b:
Region: us-east
Class: Standard
```
<!-- ev: bucket -->

## Step 2: Authorize flow log collectors

The lab account is shared. Another team may already hold an authorization that lets flow log collectors write to Object Storage. If it exists, a rule of yours proves nothing, because the flow logs work either way. List the existing ones first:

```sh
ibmcloud iam authorization-policies --output json | jq -c '.[] | select(.subjects[0].attributes[]?.value=="flow-log-collector") | {id, roles: [.roles[].display_name], target: ([.resources[0].attributes[]?|{(.name):.value}]|add|del(.accountId))}'
```

```text
$ ibmcloud iam authorization-policies --output json | jq -c ...   (only source resource type flow-log-collector)
{"id":"00000152-0000-4000-8000-000000000152","roles":["Writer"],"target":{"serviceName":"cloud-object-storage","resourceGroupId":"0123456789abcdef0123456789abcdef"}}
{"id":"00000153-0000-4000-8000-000000000153","roles":["Writer"],"target":{"resource":"example-workload-bucket-0abc1234","serviceName":"cloud-object-storage","resourceType":"bucket"}}
{"id":"00000154-0000-4000-8000-000000000154","roles":["Writer"],"target":{"resource":"example-management-bucket-0abc1234","serviceName":"cloud-object-storage","resourceType":"bucket"}}
```
<!-- ev: existing -->

Create the authorization for this instance:

```sh
ibmcloud iam authorization-policy-create is cloud-object-storage Writer --source-resource-type flow-log-collector --target-service-instance-id $COS_GUID
```

```text
$ ibmcloud iam authorization-policy-create is cloud-object-storage Writer --source-resource-type flow-log-collector --target-service-instance-id $COS_GUID
Creating authorization policy
OK
Authorization policy 00000155-0000-4000-8000-000000000155 was created.

ID:                        00000155-0000-4000-8000-000000000155
Source service name:       is
Source service instance:   All instances
Source resource type:      flow-log-collector
Target service name:       cloud-object-storage
Target service instance:   0000014e-0000-4000-8000-00000000014e
Roles:                     Writer
```
<!-- ev: auth -->

IBM's page shows a second command, for source resource type `image` with the role `Reader`. That one lets images be imported from Object Storage, as in chapter 32. The collector does not need it.

## Step 3: Create the collector

```sh
ibmcloud is flow-log-create --bucket vpct-flowlogs-<unique-suffix> --target vpct-prod --target-type vpc --name vpct-prod-flow-log --active true --resource-group-name vpct-lab
FL_CRN=$(ibmcloud is flow-log vpct-prod-flow-log --output json | jq -r '.crn')
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:62" --resource-id "$FL_CRN"
```

```text
$ ibmcloud is flow-log-create --bucket vpct-flowlogs-nrt29b --target vpct-prod --target-type vpc --name vpct-prod-flow-log --active true --resource-group-name vpct-lab
Creating flow log vpct-prod-flow-log in resource group vpct-lab

ID                r014-00000156-0000-4000-8000-000000000156
Name              vpct-prod-flow-log
CRN               crn:v1:bluemix:public:is:us-east:a/<redacted>::flow-log-collector:r014-00000156-0000-4000-8000-000000000156
Storage Bucket    vpct-flowlogs-nrt29b
Resource type     vpc
Target Resource   r014-0000006d-0000-4000-8000-00000000006d
Lifecycle State   pending
Created           2026-10-30T18:52:52+00:00
Active            true
Auto delete       true
VPC               ID                                          Name
                  r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Resource group    vpct-lab
$ ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:62" --resource-id "$FL_CRN"
The tags were attached
$ ibmcloud is flow-log vpct-prod-flow-log | grep -E "Lifecycle|Active"
Lifecycle State   stable
Active            true
```
<!-- ev: coll2 -->

The command has no option for tags, so they go on with the CRN.

## Step 4: Make a connection that is blocked

The app server's security group allows ports 22 and 8080 from the web servers. Port 9090 is not among them. From a server that is a member of `vpct-prod-web-sg`, try 9090, and try a port that is open for comparison:

```sh
APP1=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
ssh ubuntu@<web-server-address> "nc -zv -w 3 $APP1 9090; nc -zv -w 3 $APP1 22"
```

```text
$ nc -zv -w 3 $APP1 9090; nc -zv -w 3 $APP1 22   (on vpct-prod-client-z1-01; $APP1 is the app server)
nc: connect to 10.20.1.28 port 9090 (tcp) timed out: Operation now in progress
nc: connect to 10.20.1.28 port 9090 (tcp) timed out: Operation now in progress
nc: connect to 10.20.1.28 port 9090 (tcp) timed out: Operation now in progress
Connection to 10.20.1.28 22 port [tcp/ssh] succeeded!
2026-10-30T18:53:42Z
```
<!-- ev: connect -->

The connection to port 9090 fails. The one to port 22 succeeds.

## Step 5: Find the blocked connection

Wait about five minutes. IBM says objects are written about every 5 minutes. List the objects in the bucket and download one:

```sh
ibmcloud cos objects --bucket vpct-flowlogs-<unique-suffix> --region us-east --output json | jq -r '.Contents[].Key'
KEY=<key of an ingress object for the app server's interface>
ENCODED_KEY=$(python3 -c 'import sys,urllib.parse;print(urllib.parse.quote(sys.argv[1],safe="/"))' "$KEY")
TOK=$(ibmcloud iam oauth-tokens --output json | jq -r '.iam_token')
curl -s -o flow.gz -H "Authorization: $TOK" "https://s3.us-east.cloud-object-storage.appdomain.cloud/vpct-flowlogs-<unique-suffix>/$ENCODED_KEY"
```

```text
$ ibmcloud cos objects --bucket vpct-flowlogs-nrt29b --region us-east --output json | jq -r ".Contents[] | .Key"   (one key, ids shortened)
ibm_vpc_flowlogs_v1/account=<redacted>/region=us-east/vpc-id=crn%3Av1%3Abluemix%3Apublic%3Ais%3Aus-east%3Aa%2F<redacted>%3A%3Avpc%3A<vpc-id>/subnet-id=crn%3Av1%3Abluemix%3Apublic%3Ais%3Aus-east-1%3Aa%2F<redacted>%3A%3Asubnet%3A<subnet-id>/endpoint-type=vnics/instance-id=crn%3Av1%3Abluemix%3Apublic%3Ais%3Aus-east-1%3Aa%2F<redacted>%3A%3Ainstance%3A<instance-id>/vnic-id=<vnic-id>/record-type=egress/year=2026/month=10/day=30/hour=18/stream-id=20261030T185436Z/00000000.gz
$ ibmcloud cos object-get --bucket vpct-flowlogs-nrt29b --region us-east --key "$KEY" flow.gz
panic: runtime error: invalid memory address or nil pointer dereference   (plug-in 1.11.2, for these keys)
$ curl -s -o flow.gz -H "Authorization: $TOK" "https://s3.us-east.cloud-object-storage.appdomain.cloud/vpct-flowlogs-nrt29b/$ENCODED_KEY"   (HTTP 200)
```
<!-- ev: list -->

`cos objects` needs `--region us-east` for a regional bucket, or it says the bucket was not found. `cos object-get` stopped with a nil pointer panic (plug-in 1.11.2) on these keys, which hold encoded CRNs, so the page reads the object over the Object Storage API. The path of each object holds the VPC, the subnet, the instance, the network interface and the direction. Pick the object for the interface of `vpct-prod-app-z1-01`. Then query it:

```sh
gunzip -c flow.gz | jq -c '.flow_logs[] | select(.action=="rejected") | {start_time, direction, initiator_ip, target_ip, target_port, transport_protocol}'
```

```text
$ gunzip -c flow.gz | jq -c "{state, number_of_flow_logs}"   (the app server's ingress object)
{"state":"ok","number_of_flow_logs":5}
$ gunzip -c flow.gz | jq -c ".flow_logs[] | {start_time, action, direction, initiator_ip, target_ip, target_port, transport_protocol}"
{"start_time":"2026-10-30T18:53:40Z","action":"accepted","direction":"I","initiator_ip":"10.20.0.25","target_ip":"10.20.1.28","target_port":22,"transport_protocol":6}
{"start_time":"2026-10-30T16:33:45Z","action":"rejected","direction":"I","initiator_ip":"10.20.0.25","target_ip":"10.20.1.28","target_port":9090,"transport_protocol":6}
{"start_time":"2026-10-30T18:53:01Z","action":"accepted","direction":"I","initiator_ip":"10.20.1.1","target_ip":"255.255.255.255","target_port":68,"transport_protocol":17}
{"start_time":"2026-10-30T16:33:42Z","action":"rejected","direction":"I","initiator_ip":"10.20.0.25","target_ip":"10.20.1.28","target_port":9090,"transport_protocol":6}
{"start_time":"2026-10-30T16:33:48Z","action":"rejected","direction":"I","initiator_ip":"10.20.0.25","target_ip":"10.20.1.28","target_port":9090,"transport_protocol":6}
```
<!-- ev: query -->

The result holds a flow with `action` `rejected`, `direction` `I`, the bastion's address as `initiator_ip`, the app server's address as `target_ip` and `target_port` 9090. The connection to port 22 appears in the same object with `action` `accepted`.

IBM says a security group or a network ACL can cause a rejection, and the flow log does not say which. To find out which, compare the rules of `vpct-prod-app-sg` and of the app subnet's network ACL with port 9090.

## What flow logs do not show

- ICMP traffic. IBM says flow logs collect only TCP and UDP.
- VPE gateways: IBM's planning page lists flow logs as not supported for them.
- Which control rejected a flow.

## What can go wrong

- A collector that was created but writes nothing. Check the authorization from Step 2, and whether a context-based restriction on `vpct-cos` is enforced. A rule that allows only the VPC stops the collector writing: no objects appeared while chapter 61's rule was enforced, and writing resumed within about five minutes of deleting it. To keep the rule and the collector, add a zone for the VPC Infrastructure Services (`is`) as a second context of the rule. IBM's page on context-based restrictions for VPC lists that service reference for flow logs writing to Object Storage.

```text
$ ibmcloud cbr rule-create --description "vpct-cos-vpc-only" --service-name cloud-object-storage --service-instance $COS_GUID --zone-id $ZONE     (19:05:25 UTC, enforced)
$ ibmcloud cbr rule-delete $RULE     (19:13:20 UTC)
$ ibmcloud cos objects ... | jq -r '.Contents[] | (.LastModified) + " " + (record type and interface) + " " + (.Size)' | sort | tail -6     (19:20 UTC)
2026-10-30T19:04:36.878Z 0757-02ba3a88 3966
2026-10-30T19:04:36.883Z 0757-02ba3a88 1130
2026-10-30T19:18:14.192Z 0757-831b0467 809
2026-10-30T19:18:14.238Z 0757-831b0467 745
2026-10-30T19:19:36.738Z 0757-02ba3a88 988
2026-10-30T19:19:36.876Z 0757-02ba3a88 4078
```
```sh
ibmcloud cbr zone-create --name vpct-is-zone --description "VPC Infrastructure Services, for flow logs" --service-ref service_name=is
IS=$(ibmcloud cbr zones --output json | jq -r '(.zones // .)[] | select(.name == "vpct-is-zone") | .id')
ibmcloud cbr rule-update $RULE --description vpct-cos-vpc-only --service-name cloud-object-storage --service-instance $COS_GUID --context-attributes networkZoneId=$ZONE --context-attributes networkZoneId=$IS --enforcement-mode enabled
```

Two contexts mean a request is allowed if it matches either. With the rule enforced and only the VPC zone, the count of objects in the bucket stayed flat; after the second context it grew again, and your laptop is still denied.

- A bucket that is cross-region. IBM says the bucket must be single-region. A collector on a cross-region bucket is accepted and shows `stable` and active, and writes nothing.

## Next steps

Pause or delete the collector, so it stops writing:

```sh
ibmcloud is flow-log-delete vpct-prod-flow-log -f
ibmcloud cos object-delete --bucket vpct-flowlogs-<unique-suffix> --key "$KEY" --force
ibmcloud cos bucket-delete --bucket vpct-flowlogs-<unique-suffix> --force
ibmcloud iam authorization-policy-delete <policy-id> -f
```

```text
$ ibmcloud is flow-log-delete vpct-prod-flow-log -f
OK
Flow Log vpct-prod-flow-log is deleted.
$ ibmcloud cos object-delete --bucket vpct-flowlogs-nrt29b --region us-east --key "$KEY" --force   (16 objects)
$ ibmcloud cos bucket-delete --bucket vpct-flowlogs-nrt29b --region us-east --force
OK
Successfully deleted bucket 'vpct-flowlogs-nrt29b'. The bucket name 'vpct-flowlogs-nrt29b' will be available for reuse after 15 minutes.
$ ibmcloud iam authorization-policy-delete 00000155-0000-4000-8000-000000000155 -f
OK
Authorization policy 00000155-0000-4000-8000-000000000155 is deleted successfully
```
<!-- ev: teardown -->

Chapter 63 finds who changed what in Activity Tracker events.

## Where these come from

- [Creating a flow log collector](https://cloud.ibm.com/docs/vpc?topic=vpc-ordering-flow-log-collector): the bucket rule, the authorization, the command.
- [Viewing flow log objects](https://cloud.ibm.com/docs/vpc?topic=vpc-fl-analyze): the object path, the fields, the five-minute interval, rejected flows.
- [Planning for virtual private endpoint gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-planning-considerations): flow logs are not supported for a VPE.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `flow-log-create` and its options.
