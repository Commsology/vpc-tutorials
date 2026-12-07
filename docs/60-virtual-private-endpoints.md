# Reaching Object Storage and Key Protect with VPE gateways
<!-- evidence: executed -->
<!-- style: v1 -->

Create virtual private endpoint gateways for Object Storage and Key Protect in vpct-prod, and show that a server resolves both services to private addresses.

This is chapter 60 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the first chapter of series 6, Private access and security. It starts after chapters 42 and 46. The two services exist: the Key Protect instance `vpct-key-protect` and the Object Storage instance `vpct-cos` with its bucket. This chapter gives `vpct-prod` a private address for each.

By the end you can do five things:

- Create a security group for endpoint gateways.
- Create an endpoint gateway for Object Storage and one for Key Protect, each with one reserved IP in every zone.
- Tag the gateways.
- Show that a server resolves the service names to addresses in its own VPC.
- Say which parts of IBM's pages disagree with the CLI reference.

![The VPC vpct-prod in region us-east with three zones. Each app subnet holds one reserved IP for the Object Storage endpoint gateway vpct-prod-cos-vpe and one for the Key Protect endpoint gateway vpct-prod-kp-vpe. A server in vpct-prod-app-sg resolves both services to these addresses. Object Storage and Key Protect sit in the account-wide services row above the VPC. Zones 2 and 3 repeat zone 1. Numbered 1 to 4: the security group, the two gateways and the server's name resolution.](images/60/endpoint-gateways.drawio.svg)

[Download the diagram](images/60/endpoint-gateways.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The security group `vpct-prod-vpe-sg` allows HTTPS in from `vpct-prod-app-sg`.
2. The endpoint gateway `vpct-prod-cos-vpe` for Object Storage has one reserved IP in each app subnet: `vpct-prod-cos-vpe-z1` (10.20.1.24), `vpct-prod-cos-vpe-z2` (10.20.65.7) and `vpct-prod-cos-vpe-z3` (10.20.129.4).
3. The endpoint gateway `vpct-prod-kp-vpe` for Key Protect has one reserved IP in each app subnet: `vpct-prod-kp-vpe-z1` (10.20.1.25), `vpct-prod-kp-vpe-z2` (10.20.65.8) and `vpct-prod-kp-vpe-z3` (10.20.129.5).
4. A server that is a member of `vpct-prod-app-sg` resolves both service names to these addresses and connects on port 443.

## Terms used in this tutorial

- **Endpoint gateway (VPE gateway)**: a gateway in your VPC that gives an IBM Cloud service a private address there. IBM describes it as horizontally scaled, redundant and spanning all zones of the VPC.
- **VPE**: virtual private endpoint. The reserved IP addresses bound to an endpoint gateway.
- **Reserved IP**: an address in a subnet that you keep for one purpose. An endpoint gateway takes at most one per zone.
- **Service endpoint**: a private network address that an IBM Cloud service offers, reached over the IBM Cloud private network. A VPE gateway is not a service endpoint.
- **Target**: the service or service instance an endpoint gateway connects to. A Cloud service is named by its CRN.

## Before you begin

- Chapters 42 and 46 done: `vpct-key-protect` and `vpct-cos` exist. If you deleted them, create them with the commands in those chapters.
- Chapter 21 done: the subnets `vpct-prod-app-z1`, `-z2` and `-z3`. Chapter 25 done: a server in `vpct-prod` that you can log in to and that is a member of `vpct-prod-app-sg`. The server needs `dig` and `nc`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | VPC |
|---|---|---|
| Security group | `vpct-prod-vpe-sg` | `vpct-prod` |
| Endpoint gateway for Object Storage | `vpct-prod-cos-vpe` | `vpct-prod` |
| Endpoint gateway for Key Protect | `vpct-prod-kp-vpe` | `vpct-prod` |
| Reserved IPs | `vpct-prod-cos-vpe-z1` to `-z3`, `vpct-prod-kp-vpe-z1` to `-z3` | the three app subnets |

## What IBM says about VPE gateways

IBM lists these limits:

- One VPE gateway per service in a VPC.
- One bound IP address per zone for a gateway.
- A bound IP can receive traffic from other zones of the VPC if the network ACL allows it.
- Up to five security groups. If you attach none, the default security group of the VPC is used.
- Services in regions that are not multi-zone regions are not supported.
- IBM Cloud Flow Logs for VPC are not supported for a VPE. Chapter 62 comes back to this.

IBM says a service cannot be reached through a service endpoint and a VPE at the same time from one virtual server. IBM says that to enforce VPE use, you can block the service endpoint addresses with network ACLs. It does not say which addresses.

## Other options

How a server reaches a service in the same region:

| Option | When to pick it | Notes |
|---|---|---|
| VPE gateway (this chapter) | A private address inside your VPC | Security groups and network ACLs apply. No public egress charge, per IBM |
| Service endpoint (private) | A service that offers one, with no address in your VPC | Needs VRF and service endpoints enabled on the account. Permanent, per IBM |
| Public endpoint | No private route is needed | Traffic leaves through a public gateway or a floating IP |

## Step 1: Make a security group for the gateways

IBM says an endpoint gateway without a security group takes the default group of the VPC. Make a group that allows only HTTPS from the app servers. Skip the first command if chapter 56 left the group in place:

```sh
ibmcloud is security-group-create vpct-prod-vpe-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-prod-vpe-sg inbound tcp --port-min 443 --port-max 443 --remote vpct-prod-app-sg --name vpe-https-in --vpc vpct-prod
```

```text
$ ibmcloud is security-group-create vpct-prod-vpe-sg vpct-prod --resource-group-name vpct-lab
Creating security group vpct-prod-vpe-sg in resource group vpct-lab
Name             vpct-prod-vpe-sg
$ ibmcloud is security-group-rule-add vpct-prod-vpe-sg inbound tcp --port-min 443 --port-max 443 --remote vpct-prod-app-sg --name vpe-https-in --vpc vpct-prod
Creating rule for security group vpct-prod-vpe-sg

ID                     r014-0000013b-0000-4000-8000-00000000013b
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   443
Max destination port   443
Local                  0.0.0.0/0
Name                   vpe-https-in
Remote                 vpct-prod-app-sg
```
<!-- ev: step1 -->

## Step 2: Find the targets

List the services that can be targets, and find the Object Storage endpoint and your Key Protect instance:

```sh
ibmcloud is endpoint-gateway-targets --output json > targets.json
jq -r '.. | strings' targets.json | grep -i 'cloud-object-storage' | head
```

```text
$ ibmcloud is endpoint-gateway-targets --output json > targets.json
$ jq -r ".. | strings" targets.json | grep -i "cloud-object-storage" | grep "crn:.*us\."
crn:v1:bluemix:public:cloud-object-storage:global:::endpoint:s3.direct.us.cloud-object-storage.appdomain.cloud
cloud-object-storage-s3-direct-us-us-east
cloud-object-storage-s3-direct-us-sjc-us-east
cloud-object-storage-s3-direct-us-south-us-east
$ jq "type, (.[0] | keys)" targets.json
"array"
["crn","location","name","resource_type"]
$ KP_CRN=$(ibmcloud resource service-instance vpct-key-protect --output json | jq -r ".[0].crn"); echo $KP_CRN
crn:v1:bluemix:public:kms:us-east:a/<redacted>:0000013c-0000-4000-8000-00000000013c::
Details about bucket vpct-backups-nrt29b:
Region: us
Class: Standard
```
<!-- ev: step2 -->

IBM's Terraform example for Object Storage uses a target of the form `crn:v1:bluemix:public:cloud-object-storage:global:::endpoint:s3.direct.<location>.cloud-object-storage.appdomain.cloud`. Set `COS_TARGET` to the entry that matches the location of the bucket from chapter 46. A bucket in `us-geo` matches the `us` entry:

```sh
COS_TARGET=crn:v1:bluemix:public:cloud-object-storage:global:::endpoint:s3.direct.us.cloud-object-storage.appdomain.cloud
```

Key Protect is in the same list. Its target is an endpoint entry, not your instance's CRN. With the instance CRN, `endpoint-gateway-create` fails with `Could not find service`:

```sh
KP_TARGET=crn:v1:bluemix:public:kms:us-east:::endpoint:private.us-east.kms.cloud.ibm.com
```

## Step 3: Create the Object Storage gateway

One reserved IP in each of the three app subnets, deleted with the gateway:

```sh
ibmcloud is endpoint-gateway-create --vpc vpct-prod --name vpct-prod-cos-vpe \
  --target $COS_TARGET --target-type provider_cloud_service --sg vpct-prod-vpe-sg \
  --new-reserved-ip '{"subnet":{"name":"vpct-prod-app-z1"},"name":"vpct-prod-cos-vpe-z1","auto_delete":true}' \
  --new-reserved-ip '{"subnet":{"name":"vpct-prod-app-z2"},"name":"vpct-prod-cos-vpe-z2","auto_delete":true}' \
  --new-reserved-ip '{"subnet":{"name":"vpct-prod-app-z3"},"name":"vpct-prod-cos-vpe-z3","auto_delete":true}' \
  --resource-group-name vpct-lab
ibmcloud is endpoint-gateway vpct-prod-cos-vpe --vpc vpct-prod
```

```text
$ ibmcloud is endpoint-gateway-create --vpc vpct-prod --name vpct-prod-cos-vpe --target $COS_TARGET ... (three --new-reserved-ip)
Creating endpoint gateway vpct-prod-cos-vpe in resource group vpct-lab

ID                            r014-0000013d-0000-4000-8000-00000000013d
Name                          vpct-prod-cos-vpe
CRN                           crn:v1:bluemix:public:is:us-east:a/<redacted>::endpoint-gateway:r014-0000013d-0000-4000-8000-00000000013d
Target                        CRN
                              crn:v1:bluemix:public:cloud-object-storage:global:::endpoint:s3.direct.us.cloud-object-storage.appdomain.cloud

DNS resolution binding mode   primary
Target Type                   provider_cloud_service
Target Remote                 ID                        Name   Resource type
                              No target remote found.

VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Private IPs                   ID                                          Name                   Address   Subnet ID
                              0767-0000013e-0000-4000-8000-00000000013e   vpct-prod-cos-vpe-z2   0.0.0.0   0767-0000013f-0000-4000-8000-00000000013f
                              0777-00000140-0000-4000-8000-000000000140   vpct-prod-cos-vpe-z3   0.0.0.0   0777-00000141-0000-4000-8000-000000000141
                              0757-00000142-0000-4000-8000-000000000142   vpct-prod-cos-vpe-z1   0.0.0.0   0757-00000081-0000-4000-8000-000000000081

Service Endpoints             s3.direct.us.cloud-object-storage.appdomain.cloud, *.s3.direct.us.cloud-object-storage.appdomain.cloud
Lifecycle State               pending
Health State                  ok
Security groups               ID                                          Name
                              r014-00000143-0000-4000-8000-000000000143   vpct-prod-vpe-sg

Created                       2026-10-30T18:12:40+00:00
Resource Group                vpct-lab
$ ibmcloud is endpoint-gateway vpct-prod-cos-vpe --vpc vpct-prod   (after it is stable)
Private IPs                   ID                                          Name                   Address       Subnet ID
                              0767-0000013e-0000-4000-8000-00000000013e   vpct-prod-cos-vpe-z2   10.20.65.7    0767-0000013f-0000-4000-8000-00000000013f
                              0777-00000140-0000-4000-8000-000000000140   vpct-prod-cos-vpe-z3   10.20.129.4   0777-00000141-0000-4000-8000-000000000141
                              0757-00000142-0000-4000-8000-000000000142   vpct-prod-cos-vpe-z1   10.20.1.24    0757-00000081-0000-4000-8000-000000000081

Service Endpoints             s3.direct.us.cloud-object-storage.appdomain.cloud, *.s3.direct.us.cloud-object-storage.appdomain.cloud
Lifecycle State               stable
Health State                  ok
$ ibmcloud is endpoint-gateway vpct-prod-kp-vpe --vpc vpct-prod   (after it is stable)
Private IPs                   ID                                          Name                  Address       Subnet ID
                              0777-00000144-0000-4000-8000-000000000144   vpct-prod-kp-vpe-z3   10.20.129.5   0777-00000141-0000-4000-8000-000000000141
                              0767-00000145-0000-4000-8000-000000000145   vpct-prod-kp-vpe-z2   10.20.65.8    0767-0000013f-0000-4000-8000-00000000013f
                              0757-00000146-0000-4000-8000-000000000146   vpct-prod-kp-vpe-z1   10.20.1.25    0757-00000081-0000-4000-8000-000000000081

Service Endpoints             private.us-east.kms.cloud.ibm.com
Lifecycle State               stable
Health State                  ok
```
<!-- ev: step3all -->

The state moves from `updating` to `stable`. The `endpoint-gateway-create` command has no option for tags, so attach them with the gateway's CRN:

```sh
COS_VPE_CRN=$(ibmcloud is endpoint-gateway vpct-prod-cos-vpe --vpc vpct-prod --output json | jq -r '.crn')
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:60" --resource-id "$COS_VPE_CRN"
```

```text
$ ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:60" --resource-id "$CRN"   (vpct-prod-cos-vpe)
The tags were attached
$ ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:60" --resource-id "$CRN"   (vpct-prod-kp-vpe)
The tags were attached
```
<!-- ev: tag4 -->

## Step 4: Create the Key Protect gateway

```sh
ibmcloud is endpoint-gateway-create --vpc vpct-prod --name vpct-prod-kp-vpe \
  --target $KP_TARGET --target-type provider_cloud_service --sg vpct-prod-vpe-sg \
  --new-reserved-ip '{"subnet":{"name":"vpct-prod-app-z1"},"name":"vpct-prod-kp-vpe-z1","auto_delete":true}' \
  --new-reserved-ip '{"subnet":{"name":"vpct-prod-app-z2"},"name":"vpct-prod-kp-vpe-z2","auto_delete":true}' \
  --new-reserved-ip '{"subnet":{"name":"vpct-prod-app-z3"},"name":"vpct-prod-kp-vpe-z3","auto_delete":true}' \
  --resource-group-name vpct-lab
KP_VPE_CRN=$(ibmcloud is endpoint-gateway vpct-prod-kp-vpe --vpc vpct-prod --output json | jq -r '.crn')
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:60" --resource-id "$KP_VPE_CRN"
```

```text
$ ibmcloud is endpoint-gateway-create --vpc vpct-prod --name vpct-prod-kp-vpe --target $KP_TARGET ... (three --new-reserved-ip)
Creating endpoint gateway vpct-prod-kp-vpe in resource group vpct-lab

ID                            r014-00000147-0000-4000-8000-000000000147
Name                          vpct-prod-kp-vpe
CRN                           crn:v1:bluemix:public:is:us-east:a/<redacted>::endpoint-gateway:r014-00000147-0000-4000-8000-000000000147
Target                        CRN
                              crn:v1:bluemix:public:kms:us-east:::endpoint:private.us-east.kms.cloud.ibm.com

DNS resolution binding mode   primary
Target Type                   provider_cloud_service
Target Remote                 ID                        Name   Resource type
                              No target remote found.

VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Private IPs                   ID                                          Name                  Address   Subnet ID
                              0757-00000146-0000-4000-8000-000000000146   vpct-prod-kp-vpe-z1   0.0.0.0   0757-00000081-0000-4000-8000-000000000081
                              0767-00000145-0000-4000-8000-000000000145   vpct-prod-kp-vpe-z2   0.0.0.0   0767-0000013f-0000-4000-8000-00000000013f
                              0777-00000144-0000-4000-8000-000000000144   vpct-prod-kp-vpe-z3   0.0.0.0   0777-00000141-0000-4000-8000-000000000141

Service Endpoints             private.us-east.kms.cloud.ibm.com
Lifecycle State               pending
Health State                  ok
Security groups               ID                                          Name
                              r014-00000143-0000-4000-8000-000000000143   vpct-prod-vpe-sg

Created                       2026-10-30T18:13:13+00:00
Resource Group                vpct-lab
```
<!-- ev: step4 -->

IBM's Key Protect page on VPEs describes a route to `166.9.0.0/16` and the address `https://private.<region>.kms.cloud.ibm.com`, and needs VRF and service endpoints on the account. Those steps use a private service endpoint, not a gateway in your VPC. This chapter uses IBM's VPC pages.

## Step 5: Resolve the names from a server

IBM says the VPE service upgrades virtual servers to the private DNS as the default resolver when a gateway is created. On a server in `vpct-prod` that is a member of `vpct-prod-app-sg`, look up the service endpoint names the gateways show:

```sh
ibmcloud is endpoint-gateway vpct-prod-cos-vpe --vpc vpct-prod | grep -i 'service endpoints'
ibmcloud is endpoint-gateway vpct-prod-kp-vpe --vpc vpct-prod | grep -i 'service endpoints'
dig +short s3.direct.us.cloud-object-storage.appdomain.cloud
dig +short private.us-east.kms.cloud.ibm.com
```

```text
$ ibmcloud is endpoint-gateway vpct-prod-cos-vpe --vpc vpct-prod | grep -i "service endpoints"
Service Endpoints             s3.direct.us.cloud-object-storage.appdomain.cloud, *.s3.direct.us.cloud-object-storage.appdomain.cloud
$ ibmcloud is endpoint-gateway vpct-prod-kp-vpe --vpc vpct-prod | grep -i "service endpoints"
Service Endpoints             private.us-east.kms.cloud.ibm.com
$ dig +short s3.direct.us.cloud-object-storage.appdomain.cloud   (on a vpct-prod server)
10.20.1.24
$ dig +short private.us-east.kms.cloud.ibm.com
10.20.1.25
```
<!-- ev: s5a -->

Each name resolves to the reserved IPs that Step 3 and Step 4 bound. A server that resolved the same name to a public address would reach the service over the public endpoint instead.

Check that a connection to port 443 succeeds and that the security group is what allows it. Run the `nc` commands on the same server as the `dig` commands, and add the rule back with the command from Step 1 afterwards:

```sh
nc -zv -w 5 s3.direct.us.cloud-object-storage.appdomain.cloud 443
ibmcloud is security-group-rule-delete vpct-prod-vpe-sg <rule-id> --vpc vpct-prod -f
nc -zv -w 5 s3.direct.us.cloud-object-storage.appdomain.cloud 443
```

```text
$ nc -zv -w 5 s3.direct.us.cloud-object-storage.appdomain.cloud 443
Connection to s3.direct.us.cloud-object-storage.appdomain.cloud (10.20.1.24) 443 port [tcp/https] succeeded!
$ ibmcloud is security-group-rule-delete vpct-prod-vpe-sg <rule-id> -f
Deleting rule r014-0000013b-0000-4000-8000-00000000013b from security group  vpct-prod-vpe-sg
OK
Rule r014-0000013b-0000-4000-8000-00000000013b is deleted.
$ nc -zv -w 5 s3.direct.us.cloud-object-storage.appdomain.cloud 443   (rule deleted)
nc exit 1
nc: connect to s3.direct.us.cloud-object-storage.appdomain.cloud (10.20.1.24) port 443 (tcp) timed out: Operation now in progress
$ ibmcloud is security-group-rule-add vpct-prod-vpe-sg inbound tcp --port-min 443 --port-max 443 --remote vpct-prod-app-sg --name vpe-https-in --vpc vpct-prod   (restored)
Creating rule for security group vpct-prod-vpe-sg

ID                     r014-00000148-0000-4000-8000-000000000148
Direction              inbound
$ nc -zv -w 5 s3.direct.us.cloud-object-storage.appdomain.cloud 443   (rule restored)
Connection to s3.direct.us.cloud-object-storage.appdomain.cloud (10.20.1.24) 443 port [tcp/https] succeeded!
```
<!-- ev: s5b -->

## Where IBM's pages disagree

| IBM page | What the page shows | What the CLI reference says |
|---|---|---|
| [Creating an endpoint gateway](https://cloud.ibm.com/docs/vpc?topic=vpc-ordering-endpoint-gateway) | `--allow-dns-resolution-binding`, with the values `false` or `true` | `--dns-resolution-binding-mode`, with the values `disabled`, `primary` or `per_resource_binding` |
| [Using virtual private endpoints (Key Protect)](https://cloud.ibm.com/docs/key-protect?topic=key-protect-private-endpoints) | A route to `166.9.0.0/16` and a private service endpoint address | A VPE gateway has reserved IPs in your own subnets |

The chapter does not use either DNS option, so the gateways keep the default.

## Next steps

Chapter 61 puts a context-based restriction on both services, so that they refuse requests from outside the VPCs. Chapter 62 turns on flow logs.

To remove what this chapter made, delete the gateways, then the group:

```sh
ibmcloud is endpoint-gateway-delete vpct-prod-cos-vpe --vpc vpct-prod -f
ibmcloud is endpoint-gateway-delete vpct-prod-kp-vpe --vpc vpct-prod -f
ibmcloud is endpoint-gateways --vpc vpct-prod
ibmcloud is subnet-reserved-ips vpct-prod-app-z1
ibmcloud is security-group-delete vpct-prod-vpe-sg --vpc vpct-prod -f
```

```text
$ ibmcloud is endpoint-gateway-delete vpct-prod-cos-vpe --vpc vpct-prod -f
Deleting endpoint gateway vpct-prod-cos-vpe
OK
Endpoint gateway vpct-prod-cos-vpe is deleted.
$ ibmcloud is endpoint-gateway-delete vpct-prod-kp-vpe --vpc vpct-prod -f
Deleting endpoint gateway vpct-prod-kp-vpe
OK
Endpoint gateway vpct-prod-kp-vpe is deleted.
$ ibmcloud is endpoint-gateways --vpc vpct-prod
Listing endpoint gateways in resource group vpct-lab and region us-east
No endpoint gateway is found
$ ibmcloud is subnet-reserved-ips vpct-prod-app-z1
Listing reserved IPs of subnet vpct-prod-app-z1
ID                                          Name                    Address       Auto delete   Owner      Target   Target type
0757-00000149-0000-4000-8000-000000000149   ibm-network-address     10.20.1.0     false         provider   -        -
0757-0000014a-0000-4000-8000-00000000014a   ibm-default-gateway     10.20.1.1     false         provider   -        -
0757-0000014b-0000-4000-8000-00000000014b   ibm-dns-address         10.20.1.2     false         provider   -        -
0757-0000014c-0000-4000-8000-00000000014c   ibm-reserved-address    10.20.1.3     false         provider   -        -
0757-0000014d-0000-4000-8000-00000000014d   ibm-broadcast-address   10.20.1.255   false         provider   -        -
$ ibmcloud is security-group-delete vpct-prod-vpe-sg --vpc vpct-prod -f
Deleting security group vpct-prod-vpe-sg
OK
Security group vpct-prod-vpe-sg is deleted.
```
<!-- ev: teardown -->

## Where these come from

- [About virtual private endpoint gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-about-vpe): what a gateway is, how DNS changes.
- [Planning for virtual private endpoint gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-planning-considerations): the limits, security groups, unsupported features.
- [Creating an endpoint gateway](https://cloud.ibm.com/docs/vpc?topic=vpc-ordering-endpoint-gateway): the console, CLI and Terraform steps.
- [Using virtual private endpoints (Key Protect)](https://cloud.ibm.com/docs/key-protect?topic=key-protect-private-endpoints): the page whose steps use a service endpoint.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `endpoint-gateway-create` and its options.
