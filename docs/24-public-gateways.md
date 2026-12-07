# Giving a subnet outbound access with a public gateway
<!-- evidence: executed -->
<!-- style: v1 -->

Create a public gateway in us-east-1, attach it to one app subnet of vpct-prod, and check which subnet uses it and what it costs.

This is chapter 24 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 2, Your first VPC. It starts where chapter 23 ends: `vpct-prod` has subnets, ACLs and security groups, and no subnet can reach the internet.

By the end you can do four things:

- Create a public gateway in one zone, in a named resource group.
- Attach it to a subnet.
- Say which direction of internet traffic a public gateway allows and which it does not.
- Find the public address the gateway uses.

![The VPC vpct-prod in region us-east with three zones and nine subnets. A public gateway in zone us-east-1 is attached to the app subnet vpct-prod-app-z1 and sends its traffic out to the internet.](images/24/public-gateway.drawio.svg)

[Download the diagram](images/24/public-gateway.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Labels in grey were built in chapters 20 to 23; bold labels are created here.

1. The public gateway `vpct-prod-pgw-z1` is created in zone us-east-1.
2. The app subnet `vpct-prod-app-z1` is attached to the gateway. The other eight subnets have no gateway.
3. Servers in the app subnet start connections to the internet through the gateway. A connection that starts on the internet cannot reach them.

## Terms used in this tutorial

- **Public gateway**: a VPC resource, one per zone, that lets every server in the subnets attached to it start connections to the internet. It accepts no connections that start on the internet.
- **Source NAT**: network address translation of the source address. The gateway replaces a server's private address with the gateway's public address on outbound packets.
- **Floating IP**: a public address that maps to one server's interface, for traffic in both directions. Chapter 25 covers it.

## Before you begin

- Chapter 23 done: `vpct-prod` has its ACLs and security groups.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What a public gateway does

By default, subnets cannot reach the public internet. After a subnet is attached to a public gateway, all servers in that subnet can connect to it. A VPC can have one public gateway per zone, and that gateway can serve many subnets in the zone. All traffic through the gateway leaves from one public address, the floating IP that the gateway holds.

A public gateway gives outbound connectivity only. A floating IP gives both directions. If a server has both, the floating IP takes precedence. If the floating IP is removed, the server uses the gateway again.

This chapter attaches the gateway to one subnet, `vpct-prod-app-z1`, so the app tier can fetch updates without a public address. The ACL and security group of that subnet still apply: the app ACL from chapter 22 allows outbound TCP on ports 80 and 443 and the replies to them.

## Other options

How a private server reaches the internet:

| Option | When to pick it | Notes |
|---|---|---|
| Public gateway (this chapter) | Many servers need outbound access and none needs to be reached | One gateway serves a zone. It incurs a monthly charge |
| Floating IP on each server | One server must be reached from the internet | Both directions. Costs one address per server |
| Public address range with a firewall | All internet traffic must pass a firewall | Used by the hub in series 8. A public gateway carries outbound traffic only, so it cannot bring internet traffic to a firewall; the firewall needs a floating IP or a public address range |

## Step 1: Create the public gateway

```sh
ibmcloud is public-gateway-create vpct-prod-pgw-z1 vpct-prod us-east-1 --resource-group-name vpct-lab
```

```text
Creating public gateway vpct-prod-pgw-z1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000040-0000-4000-8000-000000000040
Name             vpct-prod-pgw-z1
CRN              crn:v1:bluemix:public:is:us-east-1:a/<redacted>::public-gateway:r014-00000040-0000-4000-8000-000000000040
Status           available
Zone             us-east-1
Created          2026-10-29T15:44:34+00:00
Floating IP      ID                                          Name               Address
                 r014-00000041-0000-4000-8000-000000000041   vpct-prod-pgw-z1   198.51.100.94

VPC              ID                                          Name
                 r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: pgw-create -->

## Step 2: Attach it to the subnet

```sh
ibmcloud is subnet-update vpct-prod-app-z1 --pgw vpct-prod-pgw-z1 --vpc vpct-prod
```

```text
Updating subnet vpct-prod-app-z1 under account <redacted> as user <redacted>...

ID                  0757-00000042-0000-4000-8000-000000000042
Name                vpct-prod-app-z1
CRN                 crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000042-0000-4000-8000-000000000042
Status              pending
IPv4 CIDR           10.20.1.0/24
Address available   251
Address total       256
Zone                us-east-1
Created             2026-10-29T15:39:22+00:00
ACL                 ID                                          Name
                    r014-00000043-0000-4000-8000-000000000043   vpct-prod-app-acl

Routing table       ID                                          Name
                    r014-0000000e-0000-4000-8000-00000000000e   vpct-prod-default-rt

Public Gateway      ID                                          Name
                    r014-00000040-0000-4000-8000-000000000040   vpct-prod-pgw-z1

VPC                 ID                                          Name
                    r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Resource group      ID                                 Name
                    0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: subnet-update -->

## Step 3: Check the attachment

```sh
ibmcloud is public-gateways
ibmcloud is subnet vpct-prod-app-z1 --output json | jq -r '.public_gateway.name'
```

```text
Listing public gateways in resource group vpct-lab and region us-east under account <redacted> as user <redacted>...
ID                                          Name               Status      Floating IP      VPC         Zone        Resource group
r014-00000040-0000-4000-8000-000000000040   vpct-prod-pgw-z1   available   198.51.100.94   vpct-prod   us-east-1   vpct-lab
vpct-prod-pgw-z1
```
<!-- ev: pgws -->

Look at the row for `vpct-prod-pgw-z1`. It shows `vpct-prod`, `us-east-1`, and a floating IP. The second command prints `vpct-prod-pgw-z1`.

## Step 4: Tag the gateway and its address

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:2,chapter:24"
CRN=$(ibmcloud is public-gateway vpct-prod-pgw-z1 --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
```

```text
The tags were attached
```
<!-- ev: tag-pgw -->

The gateway's floating IP is a separate resource. Find it and tag it as well:

```sh
FIP=$(ibmcloud is public-gateway vpct-prod-pgw-z1 --output json | jq -r .floating_ip.name)
ibmcloud is floating-ip $FIP --output json | jq '{name, address, resource_group: .resource_group.name}'
```

```text
{
  "name": "vpct-prod-pgw-z1",
  "address": "198.51.100.94",
  "resource_group": "vpct-lab"
}
```
<!-- ev: fip -->

IBM names this address after the gateway, so it already starts with `vpct-` and is in the `vpct-lab` resource group. Tag it:

```sh
CRN=$(ibmcloud is floating-ip $FIP --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
```

The outbound test needs a server in the subnet. Chapter 25 creates one in `vpct-prod-web-z1` and chapter 27 one in the app tier.

## Next steps

To remove what this chapter built, detach the gateway from the subnet, then delete it. The gateway's floating IP was removed when the gateway was deleted. A public gateway incurs a monthly charge while it exists.

```sh
ibmcloud is subnet-public-gateway-detach vpct-prod-app-z1 --vpc vpct-prod -f
ibmcloud is public-gateway-delete vpct-prod-pgw-z1 --vpc vpct-prod -f
```

```text
Detaching public gateway from subnet vpct-prod-app-z1 under account <redacted> as user <redacted>...
OK
Public gateway is detached.
Deleting public gateway vpct-prod-pgw-z1 under account <redacted> as user <redacted>...
OK
Public gateway vpct-prod-pgw-z1 is deleted.
No floating IPs named vpct- remain.
```
<!-- ev: teardown -->

Next is chapter 25, your first virtual server, reached over SSH through a floating IP.

## Where these come from

- [About public gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-about-public-gateways): one per zone, many subnets, outbound only, the floating IP, the charge.
- [Creating public gateways](https://cloud.ibm.com/docs/vpc?topic=vpc-create-public-gateways): the commands.
- [About VPC networking](https://cloud.ibm.com/docs/vpc?topic=vpc-about-networking-for-vpc): source NAT, and how public gateways and floating IPs compare.
