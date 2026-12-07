# Resolving names across VPCs with a DNS Services private zone
<!-- evidence: executed -->
<!-- style: v1 -->

Create the shared-services VPC, a DNS Services instance and a private zone, permit both VPCs to use the zone, and resolve one name from a server in each.

This is chapter 54 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 5, Load balancing and DNS. It starts where chapter 53 ends. The zone `vpct.internal` holds one record, `app.vpct.internal`, which points at the network load balancer of chapter 52. A server in `vpct-prod` and a server in the new `vpct-shared` VPC both resolve it.

By the end you can do six things:

- Create a second VPC, `vpct-shared`, with one subnet and one server.
- Create a DNS Services instance and a private zone.
- Add a record to the zone.
- Permit a VPC to resolve the zone.
- Resolve the record from servers in two VPCs.
- Say what DNS Services does not resolve.

![In us-east, a DNS Services instance, vpct-dns, holds the private zone vpct.internal with a record for app.vpct.internal that points at the network load balancer vpct-prod-app-nlb. Servers in vpct-prod and in the new VPC vpct-shared both resolve the name.](images/54/private-dns-zone.drawio.svg)

[Download the diagram](images/54/private-dns-zone.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` and the new `vpct-shared` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The DNS Services instance `vpct-dns`, the private zone `vpct.internal` and the A record `app` are created.
2. The VPC `vpct-shared` is created with the address prefix `vpct-shared-prefix-z1` (10.40.0.0/18), the subnet `vpct-shared-services-z1` (10.40.0.0/24) and the test server `vpct-shared-svc-z1-01`. The server's security group `vpct-shared-svc-sg` and floating IP `vpct-shared-svc-z1-01-fip` are not drawn.
3. The record `app` holds the private address of the network load balancer `vpct-prod-app-nlb` from chapter 52.
4. Both VPCs are permitted to resolve the zone. A server in each resolves `app.vpct.internal` through the DNS servers 161.26.0.7 and 161.26.0.8.

## Terms used in this tutorial

- **DNS Services**: IBM Cloud's private DNS. Its zones resolve only on IBM Cloud, and only from permitted networks.
- **Private zone**: a DNS zone that only permitted VPCs can resolve.
- **Permitted network**: a VPC that is allowed to resolve a zone.
- **Resource record**: one entry in a zone, such as an A record that maps a name to an address.
- **Resolver**: the DNS server a VPC resolves names with. DNS Services supplies `161.26.0.7` and `161.26.0.8`.

## Before you begin

- Chapters 52 and 27 done: `vpct-prod-app-nlb` with its private address, and the bastion. If the network load balancer is gone, use the private address of `vpct-prod-app-z1-01` for the record.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

- The plug-in: `ibmcloud plugin install dns`.

## What this chapter builds

| What | Name |
|---|---|
| Shared-services VPC | `vpct-shared` |
| Its address prefix | `vpct-shared-prefix-z1`, 10.40.0.0/18 |
| Its subnet | `vpct-shared-services-z1`, 10.40.0.0/24 |
| Test server | `vpct-shared-svc-z1-01` |
| DNS Services instance | `vpct-dns` |
| Private zone | `vpct.internal` |

## Step 1: Create the shared-services VPC

The steps are chapters 20 and 21 for a second VPC:

```sh
ibmcloud is vpc-create vpct-shared --address-prefix-management manual --resource-group-name vpct-lab
V=$(ibmcloud is vpc vpct-shared --output json)
ibmcloud is security-group-update $(echo "$V" | jq -r .default_security_group.id) --name vpct-shared-default-sg
ibmcloud is network-acl-update $(echo "$V" | jq -r .default_network_acl.id) --name vpct-shared-default-acl
ibmcloud is vpc-routing-table-update vpct-shared $(echo "$V" | jq -r .default_routing_table.id) --name vpct-shared-default-rt
ibmcloud is vpc-address-prefix-create vpct-shared-prefix-z1 vpct-shared us-east-1 10.40.0.0/18
ibmcloud is subnet-create vpct-shared-services-z1 vpct-shared --ipv4-cidr-block 10.40.0.0/24 --resource-group-name vpct-lab
```

```text
The tags were attached
The tags were attached
The tags were attached
The tags were attached
The tags were attached
Creating vpc vpct-shared in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                             r014-00000109-0000-4000-8000-000000000109
Name                                           vpct-shared
CRN                                            crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000109-0000-4000-8000-000000000109
Status                                         available
Classic access                                 false
Created                                        2026-10-30T15:47:53+00:00
Resource group                                 ID                                 Name
                                               0123456789abcdef0123456789abcdef   vpct-lab

Default network ACL                            ID                                          Name
                                               r014-0000010a-0000-4000-8000-00000000010a   backspace-batch-landmark-garland

Default security group                         ID                                          Name
                                               r014-0000010b-0000-4000-8000-00000000010b   absently-corrode-suggest-negation

Default routing table                          ID                                          Name
                                               r014-0000010c-0000-4000-8000-00000000010c   spoon-tank-reopen-struggle

Cloud Service Endpoint source IP addresses:    Zone        Address
                                               us-east-1   10.249.88.232
                                               us-east-2   10.249.93.238
                                               us-east-3   10.12.115.179

Public Address Ranges                          ID   Name

Health reason                                  -
Health state                                   ok
DNS Hub                                        false
DNS Resolution Binding Count                   0

DNS Resolver Servers                           Address       Zone
                                               161.26.0.10   -
                                               161.26.0.11   -

DNS Resolver Type                              system
DNS Resolver Configuration                     default
Updating security group r014-0000010b-0000-4000-8000-00000000010b under account <redacted> as user <redacted>...

ID               r014-0000010b-0000-4000-8000-00000000010b
Name             vpct-shared-default-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-0000010b-0000-4000-8000-00000000010b
Created          2026-10-30T15:47:55+00:00
VPC              ID                                          Name
                 r014-00000109-0000-4000-8000-000000000109   vpct-shared

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab

Rules
ID                                          Direction   IP version   Remote                   Protocol       Local       Name
r014-0000010d-0000-4000-8000-00000000010d   outbound    ipv4         0.0.0.0/0                icmp_tcp_udp   0.0.0.0/0   outbound-icmp-tcp-udp
r014-0000010e-0000-4000-8000-00000000010e   inbound     ipv4         vpct-shared-default-sg   icmp_tcp_udp   0.0.0.0/0   inbound-icmp-tcp-udp-from-this-security-group
Updating network ACL r014-0000010a-0000-4000-8000-00000000010a under account <redacted> as user <redacted>...

ID               r014-0000010a-0000-4000-8000-00000000010a
Name             vpct-shared-default-acl
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::network-acl:r014-0000010a-0000-4000-8000-00000000010a
Created          2026-10-30T15:47:56+00:00
VPC              ID                                          Name
                 r014-00000109-0000-4000-8000-000000000109   vpct-shared

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab

Rules

inbound
ID                                          Name            Action   IP version   Protocol       Source      Destination   Created
r014-0000010f-0000-4000-8000-00000000010f   allow-inbound   allow    ipv4         icmp_tcp_udp   0.0.0.0/0   0.0.0.0/0     2026-10-30T15:47:55+00:00

outbound
ID                                          Name             Action   IP version   Protocol       Source      Destination   Created
r014-00000110-0000-4000-8000-000000000110   allow-outbound   allow    ipv4         icmp_tcp_udp   0.0.0.0/0   0.0.0.0/0     2026-10-30T15:47:55+00:00
Update routing table r014-0000010c-0000-4000-8000-00000000010c of vpc vpct-shared under account <redacted> as user <redacted>...

ID                                         r014-0000010c-0000-4000-8000-00000000010c
Name                                       vpct-shared-default-rt
CRN                                        crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc-routing-table:r014-00000109-0000-4000-8000-000000000109/r014-0000010c-0000-4000-8000-00000000010c
Status                                     pending
Accept routes from resource type filters   vpn_gateway, vpn_server
Route Direct Link Ingress                  false
Route Internet Ingress                     false
Route Transit Gateway Ingress              false
Route VPC Zones Ingress                    false
Routes                                     ID                                             Name
                                           No routes were created in the routing table.

Advertise routes to                        -
Subnets                                    ID                          Name
                                           No subnets were attached.

Created                                    2026-10-30T15:47:56+00:00
Resource group                             ID                                 Name
                                           0123456789abcdef0123456789abcdef   vpct-lab

Creating address prefix vpct-shared-prefix-z1 of vpc vpct-shared under account <redacted> as user <redacted>...

ID            r014-00000111-0000-4000-8000-000000000111
Name          vpct-shared-prefix-z1
CIDR block    10.40.0.0/18
Zone          us-east-1
Has subnets   false
Is default    false
Created       2026-10-30T15:48:07+00:00
Creating subnet vpct-shared-services-z1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                  0757-00000112-0000-4000-8000-000000000112
Name                vpct-shared-services-z1
CRN                 crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000112-0000-4000-8000-000000000112
Status              pending
IPv4 CIDR           10.40.0.0/24
Address available   251
Address total       256
Zone                us-east-1
Created             2026-10-30T15:48:11+00:00
ACL                 ID                                          Name
                    r014-0000010a-0000-4000-8000-00000000010a   vpct-shared-default-acl

Routing table       ID                                          Name
                    r014-0000010c-0000-4000-8000-00000000010c   vpct-shared-default-rt

Public Gateway      -
VPC                 ID                                          Name
                    r014-00000109-0000-4000-8000-000000000109   vpct-shared

Resource group      ID                                 Name
                    0123456789abcdef0123456789abcdef   vpct-lab

$ the defaults after the renames:
{"vpc":"vpct-shared","sg":"vpct-shared-default-sg","acl":"vpct-shared-default-acl","rt":"vpct-shared-default-rt"}
```
<!-- ev: vpcall -->

Tag the VPC, its defaults and the subnet as in chapters 20 and 21, with `series:5,chapter:54`.

## Step 2: Create the test server in the shared VPC

The server needs a way in. A security group allows SSH from your address, and a floating IP gives it a public address for this test. A new security group allows nothing outbound, so the group also allows the DNS servers' addresses. Without those two rules every name lookup on the server times out:

```sh
MYIP=$(curl -s https://api.ipify.org)/32
ibmcloud is security-group-create vpct-shared-svc-sg vpct-shared --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-shared-svc-sg inbound tcp --port-min 22 --port-max 22 --remote $MYIP --name svc-ssh-in --vpc vpct-shared
ibmcloud is security-group-rule-add vpct-shared-svc-sg outbound udp --port-min 53 --port-max 53 --remote 161.26.0.0/24 --name svc-dns-udp-out --vpc vpct-shared
ibmcloud is security-group-rule-add vpct-shared-svc-sg outbound tcp --port-min 53 --port-max 53 --remote 161.26.0.0/24 --name svc-dns-tcp-out --vpc vpct-shared
ibmcloud is instance-create vpct-shared-svc-z1-01 vpct-shared us-east-1 bx2-2x8 vpct-shared-services-z1 \
  --image <image-name> --keys vpct-lab-key \
  --boot-volume '{"name": "vpct-shared-svc-z1-01-boot", "volume": {"name": "vpct-shared-svc-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:5", "chapter:54"]}}' \
  --pnac-name vpct-shared-svc-z1-01-nic0 --pnac-vni-name vpct-shared-svc-z1-01-vni0 \
  --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-shared-svc-z1-01-ip0 --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-shared-svc-sg --resource-group-name vpct-lab
ibmcloud is floating-ip-reserve vpct-shared-svc-z1-01-fip --vni vpct-shared-svc-z1-01-vni0 --resource-group-name vpct-lab
```

```text
Creating security group vpct-shared-svc-sg in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000113-0000-4000-8000-000000000113
Name             vpct-shared-svc-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-00000113-0000-4000-8000-000000000113
Created          2026-10-30T15:48:31+00:00
VPC              ID                                          Name
                 r014-00000109-0000-4000-8000-000000000109   vpct-shared

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab

Creating rule for security group vpct-shared-svc-sg under account <redacted> as user <redacted>...

ID                     r014-00000114-0000-4000-8000-000000000114
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   22
Max destination port   22
Local                  0.0.0.0/0
Name                   strewn-audacious-recolor-explained
Remote                 <your-public-ip>/32
Creating instance vpct-shared-svc-z1-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_00000115-0000-4000-8000-000000000115
Name                                  vpct-shared-svc-z1-01
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_00000115-0000-4000-8000-000000000115
Status                                pending
Availability Class                    standard
Availability policy on host failure   restart
Availability policy on preemption     stop
Confidential Compute Mode             disabled
Enable Secure Boot                    false
Startable                             true
Profile                               bx2-2x8
Architecture                          amd64
vCPU Manufacturer                     intel
vCPUs                                 2
vCPU Burst Limit                      -
vCPU Percentage                       100
Memory(GiB)                           8
Bandwidth(Mbps)                       4000
Volume bandwidth(Mbps)                1000
Network bandwidth(Mbps)               3000
Lifecycle Reasons                     Code                   Message
                                      pending_registration   The registration for the instance is in progress.

Lifecycle State                       pending
Metadata service                      Enabled   Protocol   Response hop limit
                                      false     http       1

Image                                 ID                                          Name
                                      r014-00000047-0000-4000-8000-000000000047   ibm-ubuntu-26-04-1-minimal-amd64-2

Numa Count                            -
VPC                                   ID                                          Name
                                      r014-00000109-0000-4000-8000-000000000109   vpct-shared

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-30T15:48:42+00:00
Network Attachments                   Interface   Name                         ID                                          Subnet                    Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-shared-svc-z1-01-nic0   0757-00000116-0000-4000-8000-000000000116   vpct-shared-services-z1   0757-00000112-0000-4000-8000-000000000112   -             0757-00000117-0000-4000-8000-000000000117   10.40.0.4

Boot volume                           ID   Name   Attachment ID                               Attachment name
                                      -    -      0757-00000118-0000-4000-8000-000000000118   vpct-shared-svc-z1-01-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Threads per core                      2
Creating floating IP vpct-shared-svc-z1-01-fip in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000119-0000-4000-8000-000000000119
Address          203.0.113.67
Name             vpct-shared-svc-z1-01-fip
CRN              crn:v1:bluemix:public:is:us-east-1:a/<redacted>::floating-ip:r014-00000119-0000-4000-8000-000000000119
Status           pending
Zone             us-east-1
Created          2026-10-30T15:48:46+00:00
Target           ID                                          Target type                 Name
                 0757-00000117-0000-4000-8000-000000000117   virtual_network_interface   vpct-shared-svc-z1-01-vni0

Resource group   vpct-lab
$ ibmcloud is instance vpct-shared-svc-z1-01 (status)
running
<floating-ip>
```
<!-- ev: server -->

## Step 3: Create the DNS Services instance and the zone

```sh
ibmcloud dns instance-create vpct-dns standard-dns -g vpct-lab
ibmcloud dns instance-target vpct-dns
ibmcloud dns zone-create vpct.internal -d "private zone for the vpct estate"
ZONE=$(ibmcloud dns zones --output json | jq -r '.[0].id')
```

```text
[1m                    [0m[1m                                       [0m
Name                vpct-dns
ID                  0000011a-0000-4000-8000-00000000011a
Service Name        dns-svcs
Service ID          0000011b-0000-4000-8000-00000000011b
Plan ID             0000011c-0000-4000-8000-00000000011c
Resource Group ID   0123456789abcdef0123456789abcdef
Location            global
State               active
Setting context service instance to 'vpct-dns' ...
OK
Context service instance set succeeded.
Creating zone 'vpct.internal' for service instance 'vpct-dns' ...
OK
[1m              [0m[1m                                       [0m
ID            0000011d-0000-4000-8000-00000000011d
Name          vpct.internal
Description   private zone for the vpct estate
Label
State         PENDING_NETWORK_ADD
Created On    2026-10-30T15:49:33.000Z
Modified On   2026-10-30T15:49:33.000Z
ZONE=0000011d-0000-4000-8000-00000000011d
```
<!-- ev: dns -->

Tag the instance:

```sh
CRN=$(ibmcloud resource service-instance vpct-dns --output json | jq -r '.[0].crn')
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:54" --resource-id "$CRN"
```

Tag the security group the same way:

```sh
CRN=$(ibmcloud is security-group vpct-shared-svc-sg --vpc vpct-shared --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:54" --resource-id "$CRN"
```

## Step 4: Add a record

Read the network load balancer's private address and add an A record:

```sh
VIP=$(ibmcloud is load-balancer vpct-prod-app-nlb --vpc vpct-prod --output json | jq -r '.private_ips[0].address')
ibmcloud dns resource-record-create $ZONE --type A --name app --ipv4 $VIP
ibmcloud dns resource-records $ZONE
```

```text
$ VIP=10.20.1.19    (the network load balancer is gone: the address of vpct-prod-app-z1-01, as the page says)
$ ibmcloud dns resource-record-create $ZONE --type A --name app --ipv4 $VIP
Creating resource record in zone '0000011d-0000-4000-8000-00000000011d' for service instance 'vpct-dns' ...
OK
                                                       
ID            A:0000011e-0000-4000-8000-00000000011e
Name          app.vpct.internal
Type          A
Created On    2026-10-30T15:49:58.000Z
Modified On   2026-10-30T15:49:58.000Z
TTL           900
Content
    ip        10.20.1.19
$ ibmcloud dns resource-records $ZONE
Listing resource records in zone '0000011d-0000-4000-8000-00000000011d' for service instance 'vpct-dns' ...
OK
                   
Count        1
TotalCount   1
Page         1
Per_Page     200

ID                                       Name                Type   TTL   Content      
A:0000011e-0000-4000-8000-00000000011e   app.vpct.internal   A      900   10.20.1.19
```
<!-- ev: record -->

## Step 5: Permit the two VPCs

A private zone resolves only from permitted networks:

```sh
for v in vpct-prod vpct-shared; do
  CRN=$(ibmcloud is vpc $v --output json | jq -r .crn)
  ibmcloud dns permitted-network-add $ZONE --vpc-crn $CRN
done
ibmcloud dns permitted-networks $ZONE
```

```text
Adding permitted network for zone '0000011d-0000-4000-8000-00000000011d' ...
OK
                                                                                                                                   
Name          vpct-prod
ID            r014-0000006d-0000-4000-8000-00000000006d
Type          vpc
VPC CRN       crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-0000006d-0000-4000-8000-00000000006d
State         ACTIVE
Created On    2026-10-30T15:50:16.000Z
Modified On   2026-10-30T15:50:16.000Z
Adding permitted network for zone '0000011d-0000-4000-8000-00000000011d' ...
OK
                                                                                                                                   
Name          vpct-shared
ID            r014-00000109-0000-4000-8000-000000000109
Type          vpc
VPC CRN       crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000109-0000-4000-8000-000000000109
State         ACTIVE
Created On    2026-10-30T15:50:21.000Z
Modified On   2026-10-30T15:50:21.000Z
Listing permitted networks for zone '0000011d-0000-4000-8000-00000000011d' ...
OK
Name          ID                                          Type   VPC CRN                                                                                                              State    
vpct-prod     r014-0000006d-0000-4000-8000-00000000006d   vpc    crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-0000006d-0000-4000-8000-00000000006d   ACTIVE
vpct-shared   r014-00000109-0000-4000-8000-000000000109   vpc    crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000109-0000-4000-8000-000000000109   ACTIVE
$ ibmcloud dns permitted-networks $ZONE   (after the networks are active)
Listing permitted networks for zone '0000011d-0000-4000-8000-00000000011d' ...
OK
Name          ID                                          Type   VPC CRN                                                                                                              State    
vpct-prod     r014-0000006d-0000-4000-8000-00000000006d   vpc    crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-0000006d-0000-4000-8000-00000000006d   ACTIVE
vpct-shared   r014-00000109-0000-4000-8000-000000000109   vpc    crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000109-0000-4000-8000-000000000109   ACTIVE
```
<!-- ev: permit -->

IBM says resources in a permitted VPC resolve the zone because the DHCP server returns `161.26.0.7` and `161.26.0.8` as the DNS servers. A server with DHCP disabled needs those addresses set by hand.

## Step 6: Resolve the name from both VPCs

From a server in `vpct-prod`, through the bastion:

```sh
dig +short app.vpct.internal
```

From the shared test server, over SSH to its floating IP:

```sh
dig +short app.vpct.internal
```

```text
$ dig +short app.vpct.internal    (on vpct-prod-app-z1-01, through the bastion)
10.20.1.19
$ dig +short app.vpct.internal    (on vpct-shared-svc-z1-01, over SSH to its floating IP)
10.20.1.19
$ curl -m 4 http://app.vpct.internal:8080/
curl exit code 28
```
<!-- ev: dig -->

Both servers return the address from Step 4, although they are in different VPCs. The shared server cannot reach that address yet: no route joins the two VPCs until series 7. Name resolution and reachability are separate.

IBM says the DNS Services resolvers also resolve public names that are not in a private zone.

## Next steps

To remove the test server and the record, run:

```sh
ibmcloud is instance-delete vpct-shared-svc-z1-01 -f
ibmcloud is floating-ip-release vpct-shared-svc-z1-01-fip -f
ibmcloud dns resource-record-delete $ZONE <record-id>
```

```text
$ ibmcloud is instance-delete vpct-shared-svc-z1-01 -f
Deletion request for instance vpct-shared-svc-z1-01 has been accepted.
$ ibmcloud is floating-ip-release vpct-shared-svc-z1-01-fip -f
Floating IP vpct-shared-svc-z1-01-fip is deleted.
$ ibmcloud dns resource-record-delete $ZONE <record-id> -f
Deleting resource record 'A:0000011e-0000-4000-8000-00000000011e' in zone '0000011d-0000-4000-8000-00000000011d' for service instance 'vpct-dns' ...
OK
```
<!-- ev: teardown -->

Keep the `vpct-shared` VPC, the DNS instance and the zone: chapters 55 to 57 and series 7 use them.

Next is chapter 55, custom resolvers and forwarding.

## Where these come from

- [Getting started with IBM Cloud DNS Services](https://cloud.ibm.com/docs/dns-svcs?topic=dns-svcs-getting-started): private zones, permitted networks, the resolver addresses, the steps.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): VPC, subnet and instance commands.
