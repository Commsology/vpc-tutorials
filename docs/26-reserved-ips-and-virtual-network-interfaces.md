# Adding reserved IPs and a second interface to a VPC server
<!-- evidence: executed -->
<!-- style: v1 -->

Read the first server's reserved IP and interface, add a secondary private address and a second interface, and learn what the IP spoofing check drops.

This is chapter 26 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 2, Your first VPC. It starts where chapter 25 ends: `vpct-prod-web-z1-01` runs in `vpct-prod-web-z1` with a virtual network interface and a floating IP.

By the end you can do five things:

- Read a server's network attachment, virtual network interface and reserved IP.
- Reserve a private address and bind it to the interface as a secondary address.
- Add a second interface on another subnet in the same zone.
- Make the guest operating system use the new address and interface.
- Say what an IP spoofing check drops, and who may turn it off.

![In zone us-east-1, the server vpct-prod-web-z1-01 has its primary interface in the web subnet, now with a secondary address, and a new second interface in the app subnet.](images/26/reserved-ips-and-interfaces.drawio.svg)

[Download the diagram](images/26/reserved-ips-and-interfaces.drawio.svg) to open and edit it in draw.io.

Bold labels are created in this chapter. Grey labels were built in chapter 25.

1. The secondary private address vpct-prod-web-z1-01-ip-sec, bound to the first interface.
2. The second virtual network interface vpct-prod-web-z1-01-vni1, with its reserved IP vpct-prod-web-z1-01-ip1.

## Terms used in this tutorial

- **Network attachment**: the link between a virtual server and a virtual network interface. A server has one primary attachment and may have more.
- **Virtual network interface (VNI)**: a network interface that is its own resource, with a primary address, security groups and an optional floating IP. It can outlive the server.
- **Reserved IP**: a private address in a subnet that is a resource of its own, with a name. It can be bound to a VNI or other target.
- **Primary IP / secondary IP**: a VNI has one primary address. It can also hold secondary addresses from the same subnet.
- **Auto-delete**: a setting that deletes an object when the thing it is bound to goes away.
- **IP spoofing check**: a check that drops an outbound packet whose source address is not the interface's own.

## Before you begin

- Chapter 25 done, with `vpct-prod-web-z1-01` running and its floating IP kept.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | Subnet |
|---|---|---|
| Secondary private address on the first interface | `vpct-prod-web-z1-01-ip-sec` | `vpct-prod-web-z1` |
| Second virtual network interface | `vpct-prod-web-z1-01-vni1` | `vpct-prod-app-z1` |
| Its network attachment | `vpct-prod-web-z1-01-nic1` | |
| Its reserved IP | `vpct-prod-web-z1-01-ip1` | |

Each interface of a server is on a different subnet in the same zone. The second interface uses the app subnet because it is the other subnet in us-east-1.

## Other options

Where a server's addresses come from:

| Option | When to pick it | Notes |
|---|---|---|
| IBM picks the address and names the reserved IP (chapter 25) | Most servers | The reserved IP is created for the server and deleted with it |
| You reserve an address first (this chapter) | The address must be known before the server exists, or must outlive it | Set auto-delete to false to keep it |
| Older instance network interface | A script that predates VNIs | IBM says it stays supported. It cannot be changed into a VNI |

## Step 1: Read the first interface

```sh
ibmcloud is instance-network-attachments vpct-prod-web-z1-01
ibmcloud is virtual-network-interface vpct-prod-web-z1-01-vni0
ibmcloud is subnet-reserved-ips vpct-prod-web-z1 --vpc vpct-prod
```

```text
Listing network attachments of instance vpct-prod-web-z1-01 under account <redacted> as user <redacted>...
ID                                          Name                       Lifecycle State   Type      Reserved IP   Virtual Network Interface                   Subnet
0757-0000004b-0000-4000-8000-00000000004b   vpct-prod-web-z1-01-nic0   stable            primary   10.20.0.4     0757-0000004c-0000-4000-8000-00000000004c   0757-0000000c-0000-4000-8000-00000000000c
Getting virtual network interface vpct-prod-web-z1-01-vni0 under account <redacted> as user <redacted>...

ID                              0757-0000004c-0000-4000-8000-00000000004c
Name                            vpct-prod-web-z1-01-vni0
Created At                      2026-10-29T15:45:31+00:00
Lifecycle state                 stable
CRN                             crn:v1:bluemix:public:is:us-east-1:a/<redacted>::virtual-network-interface:0757-0000004c-0000-4000-8000-00000000004c
Zone                            us-east-1
Allow source IP spoofing        false
Auto Delete                     true
Enable Infrastructure NAT       true
Reserved IP                     ID                                          Name                      Address
                                0757-00000054-0000-4000-8000-000000000054   vpct-prod-web-z1-01-ip0   10.20.0.4

Protocol State Filtering Mode   auto
Security Groups                 ID                                          Name
                                r014-00000037-0000-4000-8000-000000000037   vpct-prod-web-sg

Subnet                          ID                                          Name
                                0757-0000000c-0000-4000-8000-00000000000c   vpct-prod-web-z1

IP's                            ID                                          Name                      Address
                                0757-00000054-0000-4000-8000-000000000054   vpct-prod-web-z1-01-ip0   10.20.0.4

Target                          ID                                          Name                       Resource type
                                0757-0000004b-0000-4000-8000-00000000004b   vpct-prod-web-z1-01-nic0   instance_network_attachment

Mac Address                     02:00:01:F5:52:1B
VPC                             ID                                          Name
                                r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Resource group                  ID                                 Name
                                0123456789abcdef0123456789abcdef   vpct-lab

Resource Type                   virtual_network_interface
Listing reserved IPs of subnet vpct-prod-web-z1 under account <redacted> as user <redacted>...
ID                                          Name                      Address       Auto delete   Owner      Target                                      Target type
0757-00000055-0000-4000-8000-000000000055   ibm-network-address       10.20.0.0     false         provider   -                                           -
0757-00000056-0000-4000-8000-000000000056   ibm-default-gateway       10.20.0.1     false         provider   -                                           -
0757-00000057-0000-4000-8000-000000000057   ibm-dns-address           10.20.0.2     false         provider   -                                           -
0757-00000058-0000-4000-8000-000000000058   ibm-reserved-address      10.20.0.3     false         provider   -                                           -
0757-00000054-0000-4000-8000-000000000054   vpct-prod-web-z1-01-ip0   10.20.0.4     true          user       0757-0000004c-0000-4000-8000-00000000004c   virtual_network_interface
0757-00000059-0000-4000-8000-000000000059   ibm-broadcast-address     10.20.0.255   false         provider   -                                           -
```
<!-- ev: read -->

The attachment names the VNI. The VNI shows its primary reserved IP, the security group `vpct-prod-web-sg` and its target, the attachment. The `virtual-network-interface` output does not show the floating IP; `ibmcloud is floating-ip vpct-prod-web-z1-01-fip` does. The reserved IP list shows `vpct-prod-web-z1-01-ip0` bound to the VNI.

## Step 2: Reserve a secondary address

```sh
ibmcloud is subnet-reserved-ip-create vpct-prod-web-z1 --vpc vpct-prod --name vpct-prod-web-z1-01-ip-sec --address 10.20.0.50 --auto-delete false
```

```text
Creating reserved IP in subnet vpct-prod-web-z1 under account <redacted> as user <redacted>...

ID                0757-0000005a-0000-4000-8000-00000000005a
Name              vpct-prod-web-z1-01-ip-sec
Address           10.20.0.50
Auto delete       false
Owner             user
Created           2026-10-29T15:48:53+00:00
Lifecycle state   pending
Target            -
```
<!-- ev: ip-create -->

The address `10.20.0.50` is inside `vpct-prod-web-z1` (10.20.0.0/24) and is not one of the five reserved addresses. The reserved IP has no target yet.

Bind it to the first VNI:

```sh
ibmcloud is virtual-network-interface-reserved-ip-bind vpct-prod-web-z1-01-vni0 vpct-prod-web-z1-01-ip-sec
```

```text
Binding reserved IP vpct-prod-web-z1-01-ip-sec to virtual network interface vpct-prod-web-z1-01-vni0 under account <redacted> as user <redacted>...

ID              0757-0000005a-0000-4000-8000-00000000005a
Address         10.20.0.50
Name            vpct-prod-web-z1-01-ip-sec
Resource Type   subnet_reserved_ip
```
<!-- ev: bind -->

## Step 3: Add a second interface

```sh
ibmcloud is instance-network-attachment-create vpct-prod-web-z1-01 \
  --name vpct-prod-web-z1-01-nic1 \
  --vni-subnet vpct-prod-app-z1 --vpc vpct-prod \
  --vni-name vpct-prod-web-z1-01-vni1 \
  --vni-ais false \
  --vni-ein true \
  --vni-auto-delete true \
  --vni-rip-name vpct-prod-web-z1-01-ip1 \
  --vni-rip-auto-delete true \
  --vni-sgs vpct-prod-app-sg
```

```text
Creating network attachment vpct-prod-web-z1-01-nic1 for instance vpct-prod-web-z1-01 under account <redacted> as user <redacted>...

ID                          0757-0000005b-0000-4000-8000-00000000005b
Name                        vpct-prod-web-z1-01-nic1
Lifecycle State             pending
Virtual Network Interface   ID                                          Name                       Protocol State Filtering Mode
                            0757-0000005c-0000-4000-8000-00000000005c   vpct-prod-web-z1-01-vni1   auto

Type                        secondary
Subnet                      ID                                          Name
                            0757-00000042-0000-4000-8000-000000000042   vpct-prod-app-z1

Port Speed                  25000
Reserved IP                 ID                                          Name                      Address
                            0757-0000005d-0000-4000-8000-00000000005d   vpct-prod-web-z1-01-ip1   10.20.1.4

Created                     2026-10-29T15:49:00+00:00
Resource type               instance_network_attachment
```
<!-- ev: attach-create -->

The new interface takes its address from `vpct-prod-app-z1` and its rules from `vpct-prod-app-sg`. The server's own security group, ACL and routes do not change.

Tag the new interface:

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:2,chapter:26"
CRN=$(ibmcloud is virtual-network-interface vpct-prod-web-z1-01-vni1 --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
```

```text
The tags were attached
```
<!-- ev: tags -->

## Step 4: Make the guest use the new address and interface

IBM says a new interface on a running server must be configured in the guest operating system. On the Ubuntu image of chapter 25 it was configured already: the second interface came up with its address as soon as the attachment was active. Check from inside:

```sh
ssh -i ~/.ssh/id_ed25519 ubuntu@$FIP
ip -br addr
ip route
```

```text
lo               UNKNOWN        127.0.0.1/8 ::1/128 
ens3             UP             10.20.0.4/24 fe80::1ff:fef5:521b/64 
ens9             UP             10.20.1.4/24 metric 1024 fe80::1ff:fef5:521c/64 
default via 10.20.0.1 dev ens3 
default via 10.20.0.1 dev ens3 proto dhcp src 10.20.0.4 metric 100 
10.20.0.0/24 dev ens3 proto kernel scope link src 10.20.0.4 
10.20.0.1 dev ens3 proto dhcp scope link src 10.20.0.4 metric 100 
10.20.1.0/24 dev ens9 proto kernel scope link src 10.20.1.4 metric 1024 
161.26.0.6 via 10.20.0.1 dev ens3 proto dhcp src 10.20.0.4 metric 100 
161.26.0.10 via 10.20.0.1 dev ens3 proto dhcp src 10.20.0.4 metric 100 
161.26.0.11 via 10.20.0.1 dev ens3 proto dhcp src 10.20.0.4 metric 100 
```
<!-- ev: guest -->

The interfaces are named `ens3` and `ens9`, not `eth0` and `eth1`. `ens3` has `10.20.0.4` and `ens9` has `10.20.1.4`, the address of `vpct-prod-web-z1-01-ip1`. The secondary address `10.20.0.50` is not on any interface: reserving it and binding it to the VNI does not configure it in the guest.

## Step 5: Check the IP spoofing setting

```sh
ibmcloud is virtual-network-interface vpct-prod-web-z1-01-vni1 --output json | jq '{name, allow_ip_spoofing, enable_infrastructure_nat}'
```

```text
{
  "name": "vpct-prod-web-z1-01-vni1",
  "allow_ip_spoofing": false,
  "enable_infrastructure_nat": true
}
```
<!-- ev: spoof -->

`allow_ip_spoofing` is `false`. The check compares the source address of every outbound packet with the address assigned to the interface and drops packets that do not match. A server that forwards traffic for other addresses, such as a firewall used as a next hop, needs it turned on. A later chapter on the hub firewall does that.

Only a user with the IAM role **IP Spoofing Operator** can change the setting. The role is off for all users by default. This chapter leaves the setting off.

MAC address spoofing is always dropped, and the check cannot be turned off.

## Next steps

To remove what this chapter built, delete the second attachment, which deletes its VNI and reserved IP, unbind and release the secondary address, then leave the first server for chapter 27.

```sh
ibmcloud is instance-network-attachment-delete vpct-prod-web-z1-01 vpct-prod-web-z1-01-nic1 -f
ibmcloud is virtual-network-interface-reserved-ip-unbind vpct-prod-web-z1-01-vni0 vpct-prod-web-z1-01-ip-sec -f
ibmcloud is subnet-reserved-ip-delete vpct-prod-web-z1 vpct-prod-web-z1-01-ip-sec --vpc vpct-prod -f
```

```text
Deleting network attachment vpct-prod-web-z1-01-nic1 from instance vpct-prod-web-z1-01 under account <redacted> as user <redacted>...
OK
Network attachment vpct-prod-web-z1-01-nic1 is deleted.
Unbinding reserved IP vpct-prod-web-z1-01-ip-sec from the virtual network interface vpct-prod-web-z1-01-vni0 under account <redacted> as user <redacted>...
OK
Reserved IP vpct-prod-web-z1-01-ip-sec is disassociated with the virtual network interface.
Deleting reserved IP vpct-prod-web-z1-01-ip-sec under account <redacted> as user <redacted>...
OK
Reserved IP vpct-prod-web-z1-01-ip-sec is deleted.
vpct-prod-web-z1-01-vni0
---
vpct-prod-web-z1-01-ip0
```
<!-- ev: teardown -->

Next is chapter 27, a bastion host.

## Where these come from

- [About virtual network interfaces](https://cloud.ibm.com/docs/vpc?topic=vpc-vni-about): what a VNI holds, secondary addresses, auto-delete, a second attachment on an existing server.
- [About reserved IPs](https://cloud.ibm.com/docs/vpc?topic=vpc-about-reserved-ips): creating, binding, deleting and auto-delete.
- [Managing network interfaces](https://cloud.ibm.com/docs/vpc?topic=vpc-using-instance-vnics): one subnet per interface, configuring a running server, the default route.
- [About IP spoofing checks](https://cloud.ibm.com/docs/vpc?topic=vpc-ip-spoofing-about): what the check drops, who can change it.
- [FAQ for virtual network interfaces](https://cloud.ibm.com/docs/vpc?topic=vpc-vni-faq): one interface style per server.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the commands and options used here.
