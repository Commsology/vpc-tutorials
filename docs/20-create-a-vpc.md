# Create a VPC in IBM Cloud with manual address prefixes

<!-- evidence: executed -->
<!-- style: v1 -->

Create the vpct-prod VPC in IBM Cloud in us-east and resource group vpct-lab with manual address prefixes, then rename, tag and check its default resources.

Chapter 20 of the series.

By the end of this chapter you will have:

- created the prod VPC, `vpct-prod`, in `us-east` and the `vpct-lab` resource group;
- renamed the default security group, network ACL and route table that IBM creates with it;
- tagged the VPC and its defaults with the four estate tags;
- read the rules and routes each default starts with.

This chapter does not create address prefixes or subnets. Chapter 21 does.

![Resource group vpct-lab and region us-east holding the new VPC vpct-prod and its three default resources: the ACL vpct-prod-default-acl, the security group vpct-prod-default-sg and the route table vpct-prod-default-rt. Lines from the VPC to each of the three show that they are created with it. The numbers 1 to 4 match the list below.](images/20/create-a-vpc.drawio.svg)

[Download the diagram](images/20/create-a-vpc.drawio.svg) to open and edit it in draw.io.

Bold labels are created in this chapter.

1. The VPC vpct-prod, created with manual address prefixes.
2. The default ACL, renamed.
3. The default security group, renamed.
4. The default route table, renamed.

## Before you begin

- Chapter 11 is done: the `vpct-lab` resource group and its access group exist.
- Chapter 10 is done: the IBM Cloud CLI is logged in with an API key, with the VPC infrastructure plug-in installed, and targets `us-east` and `vpct-lab`.
- `jq` is installed. The commands use it to read fields from JSON output. IBM's own pages use it and say that some operating systems do not include it by default.
- Run steps 3 to 5 in one shell session. They store values in shell variables that later commands read.

## Terms used in this tutorial

- **VPC (Virtual Private Cloud):** a private network that IBM Cloud deploys to one region and that can span all the zones of that region.
- **Address prefix:** an IP range, in CIDR form, that a VPC owns in one zone. A subnet's IP range must be within one address prefix of its zone.
- **Address prefix management:** the VPC setting that decides whether IBM creates a default address prefix in each zone (`auto`) or creates none (`manual`).
- **Default security group:** the security group IBM creates with a VPC. A server created without a security group is attached to it.
- **Default network ACL:** the network access control list (ACL) IBM creates with a VPC. A subnet created without an ACL is attached to it.
- **Default route table:** the routing table IBM creates with a VPC. A subnet created without a routing table uses it.
- **Stateful and stateless:** a stateful rule also allows the reply traffic. A stateless rule does not, so the reverse direction needs its own rule.
- **User tag:** a label you attach to a resource, for example `chapter:20`. Tags are visible account-wide.
- **CRN (Cloud Resource Name):** the unique identifier that `ibmcloud resource tag-attach` uses to find a resource.
- **DNS resolver type:** the VPC setting that names where the VPC gets its DNS servers. IBM lists three types: `system`, `delegated` and `manual`.

## Why this VPC uses manual address prefixes

A VPC creates in one of two modes. With `auto`, IBM creates a default address prefix in every zone of the region. With `manual`, IBM creates none, and you add the prefixes yourself.

The prod VPC uses `manual` because later chapters join it to a Transit Gateway with other VPCs. IBM's addressing guide says:

> When you create VPC instances that you intend to interconnect by using IBM Cloud Transit Gateway, avoid selecting **Default address prefixes**. Create your VPC instances with nonoverlapping prefixes for successful connectivity.

The estate gives each VPC its own range. `vpct-prod` owns `10.20.0.0/16`. Chapter 21 creates one address prefix in each zone from that range.

### Other options

The table compares the two address prefix management settings of `ibmcloud is vpc-create`. The chapter builds the manual row.

| Option | What IBM creates | When it fits | Status |
|---|---|---|---|
| `--address-prefix-management manual` | No address prefixes | A VPC that joins a Transit Gateway with other VPCs | Current. Built in this chapter. |
| `--address-prefix-management auto` | One default address prefix in each zone | A VPC that does not interconnect with other networks | Current. The default when the flag is left out. |

Caption: Address prefix management settings for a new VPC.

## Step 1: Confirm the target

Every create command in this series names the resource group. Confirm the target first.

```sh
ibmcloud target
```

```text
API endpoint:     https://cloud.ibm.com
Region:           us-east
User:             <redacted>
Account:          <redacted> (<redacted>) <-> <redacted>
Resource group:   vpct-lab
```
<!-- ev: target -->

The output shows the region `us-east` and the resource group `vpct-lab`. If either differs, run `ibmcloud target -r us-east -g vpct-lab`.

## Step 2: Create the VPC

Create the VPC with manual address prefix management, in the `vpct-lab` resource group.

```sh
ibmcloud is vpc-create vpct-prod \
  --address-prefix-management manual \
  --resource-group-name vpct-lab
```

```text
Creating vpc vpct-prod in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                             r014-00000001-0000-4000-8000-000000000001
Name                                           vpct-prod
CRN                                            crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000001-0000-4000-8000-000000000001
Status                                         available
Classic access                                 false
Created                                        2026-10-28T16:38:52+00:00
Resource group                                 ID                                 Name
                                               fedcba9876543210fedcba9876543210   vpct-lab

Default network ACL                            ID                                          Name
                                               r014-00000002-0000-4000-8000-000000000002   tremble-admit-study-angelic

Default security group                         ID                                          Name
                                               r014-00000003-0000-4000-8000-000000000003   afterparty-existing-barterer-crunchy

Default routing table                          ID                                          Name
                                               r014-00000004-0000-4000-8000-000000000004   surely-distincted-imminent-glancing


Cloud Service Endpoint source IP addresses:    Zone        Address
                                               us-east-1   10.22.43.213
                                               us-east-2   10.12.104.120
                                               us-east-3   10.22.56.83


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
```
<!-- ev: vpc-create -->

The output shows `Status available` and prints the ID and the generated name of the default network ACL, the default security group and the default routing table. The generated names are random words.

The command does not pass `--classic-access`. IBM marks that flag as deprecated and says to use Transit Gateway to connect VPCs to the classic network instead.

IBM's page [Creating VPC resources with CLI and API](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-vpc-resources-with-cli-and-api) runs `ibmcloud is vpc-create my-vpc` with no resource group and no address prefix setting. This chapter passes both.

## Step 3: Find the IDs of the default resources

The `vpc-create` output already shows the three IDs. These commands read them into shell variables so that the later commands can use them. The VPC CLI has a command that shows the default security group and one that shows the default route table. It has no command for the default network ACL, so the ACL ID comes from the VPC's JSON output.

```sh
DEFAULT_SG_ID=$(ibmcloud is vpc-default-security-group vpct-prod --output JSON | jq -r ".id")
```

```sh
DEFAULT_RT_ID=$(ibmcloud is vpc-default-routing-table vpct-prod --output JSON | jq -r ".id")
```

```sh
DEFAULT_ACL_ID=$(ibmcloud is vpc vpct-prod --output JSON | jq -r ".default_network_acl.id")
```

Print the three values and check that none is empty.

```sh
echo "$DEFAULT_SG_ID" "$DEFAULT_RT_ID" "$DEFAULT_ACL_ID"
```

```text
r014-00000003-0000-4000-8000-000000000003 r014-00000004-0000-4000-8000-000000000004 r014-00000002-0000-4000-8000-000000000002
```
<!-- ev: default-ids -->

The three IDs match the IDs in the `vpc-create` output.

## Step 4: Rename the default resources

`vpc-create` has no option to name the defaults. Rename each one straight away so that every resource in the VPC has a name you chose.

```sh
ibmcloud is security-group-update "$DEFAULT_SG_ID" --name vpct-prod-default-sg
```

```sh
ibmcloud is network-acl-update "$DEFAULT_ACL_ID" --name vpct-prod-default-acl
```

```sh
ibmcloud is vpc-routing-table-update vpct-prod "$DEFAULT_RT_ID" --name vpct-prod-default-rt
```

```text
Updating security group r014-00000003-0000-4000-8000-000000000003 under account <redacted> as user <redacted>...

ID               r014-00000003-0000-4000-8000-000000000003
Name             vpct-prod-default-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-00000003-0000-4000-8000-000000000003
Created          2026-10-28T16:38:53+00:00
VPC              ID                                          Name
                 r014-00000001-0000-4000-8000-000000000001   vpct-prod

Resource group   ID                                 Name
                 fedcba9876543210fedcba9876543210   vpct-lab


Rules
ID                                          Direction   IP version   Remote                 Protocol       Local       Name
r014-00000005-0000-4000-8000-000000000005   outbound    ipv4         0.0.0.0/0              icmp_tcp_udp   0.0.0.0/0   outbound-icmp-tcp-udp
r014-00000006-0000-4000-8000-000000000006   inbound     ipv4         vpct-prod-default-sg   icmp_tcp_udp   0.0.0.0/0   inbound-icmp-tcp-udp-from-this-security-group
```

<!-- ev: renames -->

```text
Updating network ACL r014-00000002-0000-4000-8000-000000000002 under account <redacted> as user <redacted>...

ID               r014-00000002-0000-4000-8000-000000000002
Name             vpct-prod-default-acl
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::network-acl:r014-00000002-0000-4000-8000-000000000002
Created          2026-10-28T16:38:58+00:00
VPC              ID                                          Name
                 r014-00000001-0000-4000-8000-000000000001   vpct-prod

Resource group   ID                                 Name
                 fedcba9876543210fedcba9876543210   vpct-lab


Rules

inbound
ID                                          Name            Action   IP version   Protocol       Source      Destination   Created
r014-00000007-0000-4000-8000-000000000007   allow-inbound   allow    ipv4         icmp_tcp_udp   0.0.0.0/0   0.0.0.0/0     2026-10-28T16:38:53+00:00

outbound
ID                                          Name             Action   IP version   Protocol       Source      Destination   Created
r014-00000008-0000-4000-8000-000000000008   allow-outbound   allow    ipv4         icmp_tcp_udp   0.0.0.0/0   0.0.0.0/0     2026-10-28T16:38:53+00:00
```

<!-- ev: renames -->

```text
Update routing table r014-00000004-0000-4000-8000-000000000004 of vpc vpct-prod under account <redacted> as user <redacted>...

ID                                         r014-00000004-0000-4000-8000-000000000004
Name                                       vpct-prod-default-rt
CRN                                        crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc-routing-table:r014-00000001-0000-4000-8000-000000000001/r014-00000004-0000-4000-8000-000000000004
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

Created                                    2026-10-28T16:38:58+00:00
Resource group                             ID                                 Name
                                           fedcba9876543210fedcba9876543210   vpct-lab
```
<!-- ev: renames -->

Each output shows the new name. The route table output shows `Status pending` at that moment. Step 8 shows the final names.

## Step 5: Tag the VPC and its defaults

The VPC create command has no tag option. Attach the four estate tags with `ibmcloud resource tag-attach`, which finds a resource by its CRN. Replace `YOUR_USER_NAME` with your own user name, so other teams in a shared account know who to ask. IBM says tags are visible account-wide and advises against personal information such as your name, so use a user name and not a full name. IBM also converts uppercase characters in tags to lowercase.

```sh
TAGS="project:vpc-tutorials,owner:YOUR_USER_NAME,series:2,chapter:20"
```

Tag the VPC.

```sh
VPC_CRN=$(ibmcloud is vpc vpct-prod --output JSON | jq -r ".crn")
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$VPC_CRN"
```

Tag the default security group.

```sh
SG_CRN=$(ibmcloud is security-group "$DEFAULT_SG_ID" --output JSON | jq -r ".crn")
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$SG_CRN"
```

Tag the default network ACL.

```sh
ACL_CRN=$(ibmcloud is network-acl "$DEFAULT_ACL_ID" --output JSON | jq -r ".crn")
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$ACL_CRN"
```

Tag the default route table.

```sh
RT_CRN=$(ibmcloud is vpc-routing-table vpct-prod "$DEFAULT_RT_ID" --output JSON | jq -r ".crn")
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$RT_CRN"
```

Each `tag-attach` command prints one line:

```text
The tags were attached
```
<!-- ev: tags -->

All four resources accept the four user tags.

## Step 6: Read what the defaults allow

Each default starts with rules or routes that IBM sets. Servers and subnets you create later use them unless you name something else.

### Default security group

List the rules.

```sh
ibmcloud is security-group-rules vpct-prod-default-sg
```

```text
Listing rules of security group vpct-prod-default-sg under account <redacted> as user <redacted>...
ID                                          Direction   IP version   Remote                 Protocol       Local       Name
r014-00000005-0000-4000-8000-000000000005   outbound    ipv4         0.0.0.0/0              icmp_tcp_udp   0.0.0.0/0   outbound-icmp-tcp-udp
r014-00000006-0000-4000-8000-000000000006   inbound     ipv4         vpct-prod-default-sg   icmp_tcp_udp   0.0.0.0/0   inbound-icmp-tcp-udp-from-this-security-group
```
<!-- ev: sg-rules -->

The default security group has two rules. The rule `inbound-icmp-tcp-udp-from-this-security-group` allows inbound ICMP, TCP and UDP traffic from members of the same security group. The `Remote` column shows the group's own name, `vpct-prod-default-sg`. The rule `outbound-icmp-tcp-udp` allows outbound ICMP, TCP and UDP traffic to any destination. No rule allows inbound ping or SSH from outside the group. IBM's page [Updating a VPC's default security group rules](https://cloud.ibm.com/docs/vpc?topic=vpc-updating-the-default-security-group) lists the same two rules.

The rules are stateful. A server created without a security group has its primary network interface attached to the VPC's default security group.

IBM's page [About security groups](https://cloud.ibm.com/docs/vpc?topic=vpc-using-security-groups) says that a new security group starts with all inbound traffic restricted. That describes groups you create, not this default group.

### Default network ACL

List the rules.

```sh
ibmcloud is network-acl-rules vpct-prod-default-acl
```

```text
Listing rules of network ACL vpct-prod-default-acl under account <redacted> as user <redacted>...

inbound
ID                                          Name            Action   IP version   Protocol       Source      Destination   Created
r014-00000007-0000-4000-8000-000000000007   allow-inbound   allow    ipv4         icmp_tcp_udp   0.0.0.0/0   0.0.0.0/0     2026-10-28T16:38:53+00:00

outbound
ID                                          Name             Action   IP version   Protocol       Source      Destination   Created
r014-00000008-0000-4000-8000-000000000008   allow-outbound   allow    ipv4         icmp_tcp_udp   0.0.0.0/0   0.0.0.0/0     2026-10-28T16:38:53+00:00
```
<!-- ev: acl-rules -->

The default network ACL has two rules. The rule `allow-inbound` allows inbound ICMP, TCP and UDP traffic (protocol `icmp_tcp_udp`) from any source. The rule `allow-outbound` allows outbound ICMP, TCP and UDP traffic to any destination. IBM's page [About network ACLs](https://cloud.ibm.com/docs/vpc?topic=vpc-using-acls) lists the same two rule names.

IBM's page also shows an example that lists the default rules as `allow-all-inbound-rule-...` and `allow-all-outbound-rule-...` with protocol `all`. That example differs from the output of `network-acl-rules`.

Network ACL rules apply to whole subnets, not to individual servers. The rules are stateless, so each direction has its own rule. A subnet created without an ACL is attached to the default network ACL. The default network ACL cannot be deleted.

### Default route table

List the routes.

```sh
ibmcloud is vpc-routing-table-routes vpct-prod vpct-prod-default-rt
```

```text
Listing routes for routing table vpct-prod-default-rt of vpc vpct-prod under account <redacted> as user <redacted>...
No route was found.
```
<!-- ev: rt-routes -->

The default route table has no routes. IBM says the same: by default, the routing table is empty. A subnet created without a routing table uses it. Traffic that matches no route in the table is looked up in the VPC's system-implicit routing table, which holds a route to the CIDR of each subnet in the VPC.

## Step 7: Read the DNS resolver setting

The DNS resolver type names where the VPC gets its DNS servers. IBM names `system` as the default type, and this chapter leaves it unchanged.

```sh
ibmcloud is vpc vpct-prod --output JSON | jq '.dns'
```

```text
{
  "enable_hub": false,
  "resolution_binding_count": 0,
  "resolver": {
    "servers": [
      {
        "address": "161.26.0.10"
      },
      {
        "address": "161.26.0.11"
      }
    ],
    "type": "system",
    "configuration": "default"
  }
}
```
<!-- ev: dns -->

The `type` field under `resolver` is `system` and the `configuration` field is `default`. The two servers listed are IBM's DNS servers. A later chapter changes the resolver type for DNS sharing.

## Step 8: Check the result

List the VPC's address prefixes. A VPC created with `manual` has none.

```sh
ibmcloud is vpc-address-prefixes vpct-prod
```

```text
Listing address prefixes of vpc vpct-prod under account <redacted> as user <redacted>...
No address prefixes were found.
```
<!-- ev: no-prefixes -->

Show the VPC.

```sh
ibmcloud is vpc vpct-prod
```

```text
Getting vpc vpct-prod under account <redacted> as user <redacted>...

ID                                             r014-00000001-0000-4000-8000-000000000001
Name                                           vpct-prod
CRN                                            crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000001-0000-4000-8000-000000000001
Status                                         available
Classic access                                 false
Created                                        2026-10-28T16:38:52+00:00
Resource group                                 ID                                 Name
                                               fedcba9876543210fedcba9876543210   vpct-lab

Default network ACL                            ID                                          Name
                                               r014-00000002-0000-4000-8000-000000000002   vpct-prod-default-acl

Default security group                         ID                                          Name
                                               r014-00000003-0000-4000-8000-000000000003   vpct-prod-default-sg

Default routing table                          ID                                          Name
                                               r014-00000004-0000-4000-8000-000000000004   vpct-prod-default-rt


Cloud Service Endpoint source IP addresses:    Zone        Address
                                               us-east-1   10.22.43.213
                                               us-east-2   10.12.104.120
                                               us-east-3   10.22.56.83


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
```
<!-- ev: vpc-details -->

The `Resource group` field shows `vpct-lab`. The three default resources now show the names you gave them.

Search for everything named `vpct-prod` to see the names and tags together.

```sh
ibmcloud resource search 'name:vpct-prod*'
```

```text
Name:                vpct-prod-default-acl
Location:            us-east
Family:              is
Resource Type:       network-acl
Resource Group ID:   No resource group
CRN:                 crn:v1:bluemix:public:is:us-east:a/<redacted>::network-acl:r014-00000002-0000-4000-8000-000000000002
Tags:                chapter:20,owner:<your-user-name>,project:vpc-tutorials,series:2
Service Tags:
Access Tags:

Name:                vpct-prod-default-sg
Location:            us-east
Family:              is
Resource Type:       security-group
Resource Group ID:   No resource group
CRN:                 crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-00000003-0000-4000-8000-000000000003
Tags:                chapter:20,owner:<your-user-name>,project:vpc-tutorials,series:2
Service Tags:
Access Tags:

Name:                vpct-prod-default-rt
Location:            us-east
Family:              is
Resource Type:       vpc-routing-table
Resource Group ID:   No resource group
CRN:                 crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc-routing-table:r014-00000001-0000-4000-8000-000000000001/r014-00000004-0000-4000-8000-000000000004
Tags:                chapter:20,owner:<your-user-name>,project:vpc-tutorials,series:2
Service Tags:
Access Tags:

Name:                vpct-prod
Location:            us-east
Family:              is
Resource Type:       vpc
Resource Group ID:   No resource group
CRN:                 crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000001-0000-4000-8000-000000000001
Tags:                chapter:20,owner:<your-user-name>,project:vpc-tutorials,series:2
Service Tags:
Access Tags:
```
<!-- ev: resource-search -->

The output lists four resources: the VPC, the security group, the network ACL and the route table. Each shows the four tags. Each also shows `Resource Group ID: No resource group`, although all four are in `vpct-lab`. The search output does not show the resource group of these resource types. To see the resource group, use the VPC commands. `ibmcloud is vpc vpct-prod` shows `Resource group` as `vpct-lab`, and so do the `security-group`, `network-acl` and `vpc-routing-table` show commands.

Open the VPC in the console. Go to **Infrastructure > Network > VPCs** and select `vpct-prod`. The VPC list shows every VPC in the account, so look for the name `vpct-prod`.

![Console overview page of vpct-prod: status Available, resource group vpct-lab, location Washington DC (us-east), and the default ACL, security group and routing table named vpct-prod-default-acl, vpct-prod-default-sg and vpct-prod-default-rt. The Address prefixes panel has column headers and a Manage address prefixes link, with no rows.](images/20/course-vpc-overview.png)

<!-- ev: screenshot -->

The overview page shows the resource group `vpct-lab`, the three renamed defaults and an empty Address prefixes panel. The page also shows the VPC CRN, which contains your account ID. Hide it before you share a screenshot.

## VMware comparison

The table is an approximate mapping for orientation. The VPC products work differently from the VMware ones in the details.

| VPC term | Closest VMware term |
|---|---|
| VPC | An NSX tenant network with its own routing, isolated from other tenants (as in chapter 13) |
| Address prefix | The address range your segments must sit inside |
| Security group | Distributed firewall rules applied to virtual machine network interfaces |
| Network ACL | A stateless filter on a whole segment, with no exact equivalent |
| Route table | The routing table of the gateway |

Caption: Approximate mapping from VPC terms to VMware terms.

## Next steps

To delete this VPC, delete everything inside it first. IBM's order is the subnets, then the public gateways, then the VPC. This chapter created no subnets or gateways, so one command deletes the VPC:

```sh
ibmcloud is vpc-delete vpct-prod
```

The series keeps `vpct-prod`. Every later chapter in series 2 builds on it. Do not delete it unless you start the series again.

Next, chapter 21 creates the address prefixes and subnets of `vpct-prod`.

## Where these come from

- [Creating VPC resources with CLI and API](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-vpc-resources-with-cli-and-api)
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference)
- [Designing an addressing plan for a VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-addressing-plan-design)
- [Updating a VPC's default security group rules](https://cloud.ibm.com/docs/vpc?topic=vpc-updating-the-default-security-group)
- [About security groups](https://cloud.ibm.com/docs/vpc?topic=vpc-using-security-groups)
- [About network ACLs](https://cloud.ibm.com/docs/vpc?topic=vpc-using-acls)
- [About routing tables and routes](https://cloud.ibm.com/docs/vpc?topic=vpc-about-custom-routes)
- [Setting the DNS resolver type](https://cloud.ibm.com/docs/vpc?topic=vpc-configure-dns-resolver)
- [Managing tags on IBM Cloud resources and service IDs](https://cloud.ibm.com/docs/account?topic=account-attaching-and-detaching-tags-on-a-resource)
- [Managing user and access management tags for resources](https://cloud.ibm.com/docs/account?topic=account-tag)
- [Deleting a VPC and its associated resources](https://cloud.ibm.com/docs/vpc?topic=vpc-deleting-vpc-resources)
