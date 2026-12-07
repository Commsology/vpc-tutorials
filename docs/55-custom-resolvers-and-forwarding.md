# Forwarding on-premises names with a custom resolver
<!-- evidence: executed -->
<!-- style: v1 -->

Create a custom resolver in the shared-services VPC, add a forwarding rule for the on-premises zone, and check that servers in the VPC now use the resolver.

This is chapter 55 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 5, Load balancing and DNS. It starts where chapter 54 ends. The on-premises network is a VPC built in series 7, so the forwarding rule points at an address that answers nothing yet. This chapter proves the resolver and the rule exist and that the VPC uses the resolver. Series 7 proves the forwarding.

By the end you can do five things:

- Create a second subnet so the resolver has two locations.
- Create a custom resolver with two locations in a named resource group.
- Add a forwarding rule for a zone.
- Enable the resolver for the VPC.
- Say what a custom resolver changes for the servers in the VPC.

![In the VPC vpct-shared, a custom resolver, vpct-shared-resolver, has two locations in two subnets and a rule that forwards onprem.vpct.internal to 192.168.0.10. The test server vpct-shared-svc-z1-01 uses the resolver.](images/55/custom-resolver.drawio.svg)

[Download the diagram](images/55/custom-resolver.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-shared` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The subnet `vpct-shared-services-z2` (10.40.64.0/24) is created in us-east-2, so the resolver can have two locations.
2. The custom resolver `vpct-shared-resolver` is created with one location in each subnet and a forwarding rule for the zone `onprem.vpct.internal` to 192.168.0.10. Nothing answers at that address until series 7.
3. The resolver is enabled for the VPC, and the test server `vpct-shared-svc-z1-01` uses the resolver's addresses.

## Terms used in this tutorial

- **Custom resolver**: a DNS resolver you create in DNS Services. It resolves names from the VPC and forwards chosen zones to other resolvers, such as ones on premises.
- **Location**: one virtual appliance of the resolver, placed in a subnet you name. A resolver is highly available with two or more locations.
- **Forwarding rule**: a rule that sends queries for a zone to the upstream resolvers you list.
- **View**: an expression on a forwarding rule that restricts it to some client addresses, for split DNS.
- **Profile**: the size of a custom resolver: Essential, Advanced or Premier. Each sets limits on rules and zones.

## Before you begin

- Chapter 54 done: `vpct-shared`, `vpct-shared-services-z1`, and the DNS Services instance `vpct-dns`.
- The test server `vpct-shared-svc-z1-01` from chapter 54, Step 2. The "Next steps" in chapter 54 delete it. If you ran those commands, create the server again with the Step 2 commands before Step 4.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
ibmcloud dns instance-target vpct-dns
```

## What this chapter builds

| What | Name |
|---|---|
| Second subnet | `vpct-shared-services-z2`, 10.40.64.0/24 |
| Custom resolver | `vpct-shared-resolver` |
| Forwarding rule | zone `onprem.vpct.internal`, to 192.168.0.10 |

## What a custom resolver does

IBM says a custom resolver lets on-premises resolvers resolve VPC names and lets the VPC resolve on-premises names. IBM says the resolver is highly available by default, and gives a way to create one without high availability.

Reading IBM's profile table:

| Profile | Secondary zones | Forwarding rules | Views per rule |
|---|---|---|---|
| Essential | 10 | 10 | 1 |
| Advanced | 50 | 50 | 3 |
| Premier | 100 | 100 | 5 |

After the resolver is created and its rules are set, it can be enabled for a VPC. Enabling it changes the DHCP option the VPC's servers receive to the resolver's addresses.

A new resolver starts in the state `Critical`, because its locations are not provisioned. It becomes `Healthy` when all locations are `Up`. With two locations, it is `Degraded` when one is down and `Critical` when both are.

## Other options

How a VPC resolves on-premises names:

| Option | When to pick it | Notes |
|---|---|---|
| Custom resolver with a forwarding rule (this chapter) | Names live on an on-premises resolver | Needs a network path to that resolver |
| Records in a private zone (chapter 54) | The names are yours and few | You keep the records in DNS Services |
| Resolver in each VPC | Each VPC has its own rules | More resolvers to run |

Chapter 57 compares the options.

## Step 1: Add a second subnet

A resolver with two locations needs two subnets in different zones:

```sh
ibmcloud is vpc-address-prefix-create vpct-shared-prefix-z2 vpct-shared us-east-2 10.40.64.0/18
ibmcloud is subnet-create vpct-shared-services-z2 vpct-shared --ipv4-cidr-block 10.40.64.0/24 --resource-group-name vpct-lab
```

```text
Creating address prefix vpct-shared-prefix-z2 of vpc vpct-shared under account <redacted> as user <redacted>...

ID            r014-0000011f-0000-4000-8000-00000000011f
Name          vpct-shared-prefix-z2
CIDR block    10.40.64.0/18
Zone          us-east-2
Has subnets   false
Is default    false
Created       2026-10-30T16:00:47+00:00
Creating subnet vpct-shared-services-z2 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                  0767-00000120-0000-4000-8000-000000000120
Name                vpct-shared-services-z2
CRN                 crn:v1:bluemix:public:is:us-east-2:a/<redacted>::subnet:0767-00000120-0000-4000-8000-000000000120
Status              pending
IPv4 CIDR           10.40.64.0/24
Address available   251
Address total       256
Zone                us-east-2
Created             2026-10-30T16:00:53+00:00
ACL                 ID                                          Name
                    r014-0000010a-0000-4000-8000-00000000010a   vpct-shared-default-acl

Routing table       ID                                          Name
                    r014-0000010c-0000-4000-8000-00000000010c   vpct-shared-default-rt

Public Gateway      -
VPC                 ID                                          Name
                    r014-00000109-0000-4000-8000-000000000109   vpct-shared

Resource group      ID                                 Name
                    0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: subnet -->

Tag the new subnet:

```sh
CRN=$(ibmcloud is subnet vpct-shared-services-z2 --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:55" --resource-id "$CRN"
```

IBM says the subnets of the locations must each have at least one free address when a profile changes. Each location takes a reserved IP in its subnet, owned by DNS Services. Leave the setting that releases the address with the resolver switched on (auto-release).

## Step 2: Create the resolver

```sh
Z1=$(ibmcloud is subnet vpct-shared-services-z1 --vpc vpct-shared --output json | jq -r .crn)
Z2=$(ibmcloud is subnet vpct-shared-services-z2 --vpc vpct-shared --output json | jq -r .crn)
ibmcloud dns custom-resolver-create --name vpct-shared-resolver --location $Z1 --location $Z2 --profile essential
RES=$(ibmcloud dns custom-resolvers --output json | jq -r '.[] | select(.name == "vpct-shared-resolver") | .id')
ibmcloud dns custom-resolver $RES
```

```text
Creating Custom Resolver for service instance 'vpct-dns' ...
OK
                                                                                                                                                     
ID                         00000121-0000-4000-8000-000000000121
Name                       vpct-shared-resolver
Description
Enabled                    false
Health                     CRITICAL
Profile                    essential
Allow disruptive updates   false
Lifecycle
    State                  stable
    Reasons
Locations
    ID                     00000122-0000-4000-8000-000000000122
    Subnet CRN             crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000112-0000-4000-8000-000000000112
    Enabled                true
    Healthy                false
    DNS Server IP

    ID                     00000123-0000-4000-8000-000000000123
    Subnet CRN             crn:v1:bluemix:public:is:us-east-2:a/<redacted>::subnet:0767-00000120-0000-4000-8000-000000000120
    Enabled                true
    Healthy                false
    DNS Server IP

Created On                 2026-10-30T16:27:34.000Z
Modified On                2026-10-30T16:27:34.000Z
Getting Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
                                                                                                                                                     
ID                         00000121-0000-4000-8000-000000000121
Name                       vpct-shared-resolver
Description
Enabled                    false
Health                     CRITICAL
Profile                    essential
Allow disruptive updates   false
Lifecycle
    State                  stable
    Reasons
Locations
    ID                     00000122-0000-4000-8000-000000000122
    Subnet CRN             crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000112-0000-4000-8000-000000000112
    Enabled                true
    Healthy                false
    DNS Server IP

    ID                     00000123-0000-4000-8000-000000000123
    Subnet CRN             crn:v1:bluemix:public:is:us-east-2:a/<redacted>::subnet:0767-00000120-0000-4000-8000-000000000120
    Enabled                true
    Healthy                false
    DNS Server IP

Created On                 2026-10-30T16:27:34.000Z
Modified On                2026-10-30T16:27:34.000Z
RES=00000121-0000-4000-8000-000000000121
$ ibmcloud dns custom-resolver $RES   (after it is healthy)
Getting Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
                                                                                                                                                     
ID                         00000121-0000-4000-8000-000000000121
Name                       vpct-shared-resolver
Description
Enabled                    false
Health                     HEALTHY
Profile                    essential
Allow disruptive updates   false
Lifecycle
    State                  stable
    Reasons
Locations
    ID                     00000122-0000-4000-8000-000000000122
    Subnet CRN             crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000112-0000-4000-8000-000000000112
    Enabled                true
    Healthy                true
    DNS Server IP          10.40.0.5

    ID                     00000123-0000-4000-8000-000000000123
    Subnet CRN             crn:v1:bluemix:public:is:us-east-2:a/<redacted>::subnet:0767-00000120-0000-4000-8000-000000000120
    Enabled                true
    Healthy                true
    DNS Server IP          10.40.64.4

Created On                 2026-10-30T16:27:34.000Z
Modified On                2026-10-30T16:29:17.000Z
14s CRITICAL
31s CRITICAL
47s CRITICAL
65s CRITICAL
82s CRITICAL
99s CRITICAL
115s HEALTHY
```
<!-- ev: resolver -->

Read the two location addresses. They are the resolver's addresses. The resolver also has a default forwarding rule for every other name, which sends it to `161.26.0.7` and `161.26.0.8`.

## Step 3: Add the forwarding rule

The upstream resolver is the on-premises DNS server in the address plan's on-premises range:

```sh
ibmcloud dns custom-resolver-forwarding-rule-create $RES --type zone --match onprem.vpct.internal --dns-svcs 192.168.0.10 --description "on-premises names"
ibmcloud dns custom-resolver-forwarding-rules $RES
```

```text
Creating forwarding rule in Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
                                                     
ID            00000124-0000-4000-8000-000000000124
Description   on-premises names
Type          zone
Match         onprem.vpct.internal
Forward To    192.168.0.10
Views
Created On    2026-10-30T16:29:24.000Z
Modified On   2026-10-30T16:29:24.000Z
Listing forwarding rule in Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
                   
Count        2
TotalCount   2
Page         1
Per_Page     200

ID                                     Description               Type      Match                  Forward To               
00000124-0000-4000-8000-000000000124   on-premises names         zone      onprem.vpct.internal   192.168.0.10
00000125-0000-4000-8000-000000000125   default forwarding rule   default   *                      161.26.0.7, 161.26.0.8
```
<!-- ev: rule -->

## Step 4: Enable the resolver and check a server

```sh
ibmcloud dns custom-resolver-update $RES --enabled true
ibmcloud dns custom-resolver $RES | grep -i -E 'enabled|health'
```

```text
Updating Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
                                                                                                                                                     
ID                         00000121-0000-4000-8000-000000000121
Name                       vpct-shared-resolver
Description
Enabled                    true
Health                     HEALTHY
Profile                    essential
Allow disruptive updates   false
Lifecycle
    State                  stable
    Reasons
Locations
    ID                     00000122-0000-4000-8000-000000000122
    Subnet CRN             crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000112-0000-4000-8000-000000000112
    Enabled                true
    Healthy                true
    DNS Server IP          10.40.0.5

    ID                     00000123-0000-4000-8000-000000000123
    Subnet CRN             crn:v1:bluemix:public:is:us-east-2:a/<redacted>::subnet:0767-00000120-0000-4000-8000-000000000120
    Enabled                true
    Healthy                true
    DNS Server IP          10.40.64.4

Created On                 2026-10-30T16:27:34.000Z
Modified On                2026-10-30T16:29:29.000Z
OK
Enabled                    true
Health                     HEALTHY
    Enabled                true
    Healthy                true
    Enabled                true
    Healthy                true
```
<!-- ev: enable -->

The server's security group from chapter 54 allows DNS out only to the addresses in `161.26.0.0/24`. Add the two subnets that hold the resolver's addresses, or every lookup from the server times out:

```sh
for p in udp tcp; do
  ibmcloud is security-group-rule-add vpct-shared-svc-sg outbound $p --port-min 53 --port-max 53 --remote 10.40.0.0/24 --name svc-dns-$p-out-z1 --vpc vpct-shared
  ibmcloud is security-group-rule-add vpct-shared-svc-sg outbound $p --port-min 53 --port-max 53 --remote 10.40.64.0/24 --name svc-dns-$p-out-z2 --vpc vpct-shared
done
```

On `vpct-shared-svc-z1-01`, renew the lease and read the resolver the server uses:

```sh
sudo dhclient -r && sudo dhclient
resolvectl status | grep -E 'DNS Servers|Current DNS'
dig +short app.vpct.internal
```

```text
$ for p in udp tcp; do ibmcloud is security-group-rule-add ... done   (four rules; output trimmed to the rule names)

$ resolvectl status | grep -E "DNS Servers|Current DNS"   (before)
       DNS Servers: 10.40.0.5 10.40.64.4
--- after sudo dhclient -r && sudo dhclient
Killed old client process
Setting LLMNR support level "yes" for "2", but the global support level is "no".
Current DNS Server: 10.40.0.5
       DNS Servers: 10.40.0.5 10.40.64.4
--- dig app.vpct.internal
;; communications error to 127.0.0.53#53: timed out
;; communications error to 127.0.0.53#53: timed out
;; communications error to 127.0.0.53#53: timed out
;; no servers could be reached
--- dig x.onprem.vpct.internal
;; communications error to 127.0.0.53#53: timed out
10.20.1.19
--- onprem
;; communications error to 127.0.0.53#53: timed out
;; no servers could be reached
```
<!-- ev: server -->

The server uses the resolver's addresses instead of `161.26.0.7` and `161.26.0.8`. A name in a permitted private zone still resolves. A name under `onprem.vpct.internal` goes to `192.168.0.10`, where nothing answers yet.

## Next steps

Keep the resolver for series 7, where an on-premises VPC answers the forwarded queries. To remove it, disable it first, then delete the rule and the resolver.

```sh
ibmcloud dns custom-resolver-update $RES --enabled false
ibmcloud dns custom-resolver-forwarding-rule-delete $RES <rule-id> --force
ibmcloud dns custom-resolver-delete $RES
```

```text
Updating Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
                                                                                                                                                     
ID                         00000121-0000-4000-8000-000000000121
Name                       vpct-shared-resolver
Description
Enabled                    false
Health                     HEALTHY
rule=00000124-0000-4000-8000-000000000124
Deleting forwarding rule '00000124-0000-4000-8000-000000000124' in Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
Deleting Custom Resolver '00000121-0000-4000-8000-000000000121' for service instance 'vpct-dns' ...
OK
OK
No Custom Resolver was created in the instance.
0757-00000126-0000-4000-8000-000000000126   ibm-dns-address             10.40.0.2     false         provider   -                                           -
0757-00000127-0000-4000-8000-000000000127   ibm-reserved-address        10.40.0.3     false         provider   -                                           -
0757-00000128-0000-4000-8000-000000000128   vpct-shared-svc-z1-01-ip0   10.40.0.4     true          user       0757-00000117-0000-4000-8000-000000000117   virtual_network_interface
0757-00000129-0000-4000-8000-000000000129   ibm-broadcast-address       10.40.0.255   false         provider   -                                           -
```
<!-- ev: teardown -->

Next is chapter 56, Private Path services.

## Where these come from

- [Working with custom resolvers](https://cloud.ibm.com/docs/dns-svcs?topic=dns-svcs-custom-resolver): purpose, high availability, profiles, status, reserved IPs, enabling for a VPC.
- [Getting started with IBM Cloud DNS Services](https://cloud.ibm.com/docs/dns-svcs?topic=dns-svcs-getting-started): the resolver addresses a VPC uses before a custom resolver.
