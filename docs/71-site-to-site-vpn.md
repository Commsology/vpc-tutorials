# Connecting two VPCs with a site-to-site IBM VPN
<!-- evidence: executed -->
<!-- style: v1 -->

Create a route-mode VPN gateway in vpct-prod and one in vpct-onprem, join them with static connections and routes, and reach a server across the tunnel.

This is chapter 71 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It starts after chapter 70. The site `vpct-onprem` has no path to `vpct-prod`. This chapter builds an IPsec tunnel between them.

By the end you can do six things:

- Create a subnet and a route-mode VPN gateway in each VPC.
- Create a connection on each gateway with a preshared key.
- Add a route in each VPC whose next hop is the connection.
- Check that the tunnel is up.
- Reach a server in the other VPC, and look up the on-premises name from `vpct-prod`.
- Say what a route-mode gateway needs that a policy-mode one does not.

![The VPCs vpct-onprem and vpct-prod in region us-east. A route-mode VPN gateway in a new subnet of each VPC ends an IPsec tunnel. A route in each VPC sends traffic for the other side to the connection.](images/71/site-to-site-vpn.drawio.svg)

[Download the diagram](images/71/site-to-site-vpn.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. Two subnets are created: `vpct-prod-vpn-z1` (10.20.3.0/24) and `vpct-onprem-vpn-z1` (192.168.1.0/24).
2. Two route-mode VPN gateways are created: `vpct-prod-vpngw-z1` and `vpct-onprem-vpngw-z1`.
3. Two static connections, `vpct-prod-to-onprem` and `vpct-onprem-to-prod`, form the tunnel.
4. A route in each VPC has the connection as its next hop: to 192.168.0.0/24 in `vpct-prod` and to 10.20.0.0/16 in `vpct-onprem`.

## Terms used in this tutorial

- **VPN gateway**: a VPC service that ends an IPsec tunnel. It has a public IP address.
- **Route mode**: the gateway sends traffic to the tunnel when a VPC route says so. It supports static and dynamic (BGP) connections.
- **Policy mode**: the connection lists local and peer subnets, and no routes are needed. It has no BGP and no custom routes.
- **Connection**: the tunnel configuration on a gateway: the peer address, the preshared key and the policies.
- **Preshared key**: the shared secret both ends use.
- **IKE and IPsec policies**: the settings for the two phases of the tunnel. IBM says the settings on both ends must match exactly.

## Before you begin

- Chapter 70 done: `vpct-onprem` and `vpct-onprem-dns-z1-01` at `192.168.0.10`. A server in `vpct-prod` that is a member of a security group you control, and that you can log in to. This chapter calls it the prod server.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | VPC |
|---|---|---|
| Subnet | `vpct-prod-vpn-z1`, `10.20.3.0/24` | `vpct-prod` |
| Subnet | `vpct-onprem-vpn-z1`, `192.168.1.0/24` | `vpct-onprem` |
| VPN gateways | `vpct-prod-vpngw-z1`, `vpct-onprem-vpngw-z1` | route mode, zonal |
| Connections | `vpct-prod-to-onprem`, `vpct-onprem-to-prod` | static |
| Routes | to `192.168.0.0/24` and to `10.20.0.0/16`, next hop the connection | default route tables |

The prod side uses a gateway in `vpct-prod` because the hub VPC does not exist yet. Series 8 builds the hub with its own subnet for VPN gateways.

## What IBM says about VPN gateways

- A gateway can be policy-mode or route-mode. Route mode has a zonal or a regional availability mode, fixed at creation.
- Regional route-mode gateways were new in IBM's October 2026 release notes. They need two subnets, which can be in different zones.
- Dynamic route-mode connections need a Transit Gateway. Static ones do not.
- A preshared key is 6 to 128 characters, from digits, letters and `- + & ! @ # $ % ^ * ( ) . , :`, and cannot start with `0x` or `0s`.
- To build a route-based VPN, first create the routing table, then a route that uses the VPN connection as the next hop.
- The IKE and IPsec options must match the peer exactly if you do not choose `Auto`.
- IBM's VPN planning page has the rules for the gateway's subnet. The tester reads it and records them.

## Other options

How to join two VPCs:

| Option | When to pick it | Notes |
|---|---|---|
| Route-mode VPN, static (this chapter) | Two networks, few prefixes | You add the routes |
| Route-mode VPN, dynamic | Many prefixes, or a Transit Gateway | Needs BGP and a Transit Gateway |
| Policy-mode VPN | A peer that supports only subnet lists | No BGP, no custom routes |
| Transit Gateway | VPCs in IBM Cloud | Chapter 73; no tunnel |

## Step 1: Create the subnets

```sh
ibmcloud is subnet-create vpct-prod-vpn-z1 vpct-prod --ipv4-cidr-block 10.20.3.0/24 --resource-group-name vpct-lab
ibmcloud is subnet-create vpct-onprem-vpn-z1 vpct-onprem --ipv4-cidr-block 192.168.1.0/24 --resource-group-name vpct-lab
```

```text
$ ibmcloud is subnet-create vpct-prod-vpn-z1 vpct-prod --ipv4-cidr-block 10.20.3.0/24 --resource-group-name vpct-lab
Name                vpct-prod-vpn-z1
Status              pending
IPv4 CIDR           10.20.3.0/24
Zone                us-east-1
$ ibmcloud is subnet-create vpct-onprem-vpn-z1 vpct-onprem --ipv4-cidr-block 192.168.1.0/24 --resource-group-name vpct-lab
Name                vpct-onprem-vpn-z1
Status              pending
IPv4 CIDR           192.168.1.0/24
Zone                us-east-1
```
<!-- ev: c1 -->

## Step 2: Create the gateways

```sh
ibmcloud is vpn-gateway-create vpct-prod-vpngw-z1 vpct-prod-vpn-z1 --mode route --resource-group-name vpct-lab
ibmcloud is vpn-gateway-create vpct-onprem-vpngw-z1 vpct-onprem-vpn-z1 --mode route --resource-group-name vpct-lab
ibmcloud is vpn-gateway vpct-prod-vpngw-z1
ibmcloud is vpn-gateway vpct-onprem-vpngw-z1
```

```text
$ ibmcloud is vpn-gateway-create vpct-prod-vpngw-z1 vpct-prod-vpn-z1 --mode route --resource-group-name vpct-lab
Name                vpct-prod-vpngw-z1
CRN                 crn:v1:bluemix:public:is:us-east:a/<redacted>::vpn:0757-0000016c-0000-4000-8000-00000000016c
Mode                route
Availability Mode   zonal
Subnet              ID                                          Name
                  0757-0000016d-0000-4000-8000-00000000016d   vpct-prod-vpn-z1
--
Members             Public IP   Private IP   Role
                  0.0.0.0     0.0.0.0      active
--
Resource group      vpct-lab
VPN connections     ID   Name
$ ibmcloud is vpn-gateway-create vpct-onprem-vpngw-z1 vpct-onprem-vpn-z1 --mode route --resource-group-name vpct-lab
Name                vpct-onprem-vpngw-z1
Mode                route
$ ibmcloud is vpn-gateway vpct-prod-vpngw-z1 --output json | jq -c ...   (members)
{"name":"vpct-prod-vpngw-z1","mode":"route","availability_mode":"zonal","health_state":"ok","lifecycle_state":"stable","members":[{"public":"203.0.113.28","private":"10.20.3.4","role":"active"},{"public":"198.51.100.203","private":"10.20.3.5","role":"active"}]}
{"name":"vpct-onprem-vpngw-z1","mode":"route","availability_mode":"zonal","health_state":"ok","lifecycle_state":"stable","members":[{"public":"198.51.100.103","private":"192.168.1.4","role":"active"},{"public":"203.0.113.119","private":"192.168.1.5","role":"active"}]}
```
<!-- ev: c2 -->

A zonal route-mode gateway has two members, both `active`, each with its own public address. Use the first member's address as the peer address. Each connection then has two tunnels: one comes up and the other stays down (Step 5).

## Step 3: Create the connections

Make one preshared key, 64 hexadecimal digits, and keep it in a file:

```sh
openssl rand -hex 32 > psk.txt
PSK=$(cat psk.txt)
ibmcloud is vpn-gateway-connection-create vpct-prod-to-onprem vpct-prod-vpngw-z1 <onprem-gateway-public-ip> "$PSK" --establish-mode bidirectional
ibmcloud is vpn-gateway-connection-create vpct-onprem-to-prod vpct-onprem-vpngw-z1 <prod-gateway-public-ip> "$PSK" --establish-mode bidirectional
```

```text
$ openssl rand -hex 32 > psk.txt
$ ibmcloud is vpn-gateway-connection-create vpct-prod-to-onprem vpct-prod-vpngw-z1 <onprem-gateway-public-ip> "$PSK" --establish-mode bidirectional
Name                                      vpct-prod-to-onprem
Status                                    down
Admin state up                            true
IKE policy                                -
IPsec policy                              -
Peer Address                              198.51.100.103
Authentication mode                       psk
Establish mode                            bidirectional
Status reason                             -
Local IKE Identities                      Type           Value
Peer IKE Identity                         Type           Value
$ ibmcloud is vpn-gateway-connection-create vpct-onprem-to-prod vpct-onprem-vpngw-z1 <prod-gateway-public-ip> "$PSK" --establish-mode bidirectional
Name                                      vpct-onprem-to-prod
Status                                    down
Peer Address                              203.0.113.28
Establish mode                            bidirectional
Status reason                             -
Peer IKE Identity                         Type           Value
```
<!-- ev: c3 -->

A route-mode connection takes no local or peer subnet lists. It shows the status `down` at first. **`ibmcloud is vpn-gateway-connection` prints the preshared key in clear text.** Keep that output out of anything you share. Delete `psk.txt` afterwards.

## Step 4: Add the routes

Each VPC sends traffic for the other side to its connection. The next hop is the connection, so the command names the gateway:

```sh
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 192.168.0.0/24 --action deliver --next-hop vpct-prod-to-onprem --vpngw vpct-prod-vpngw-z1 --name vpct-prod-to-onprem-rt
ibmcloud is vpc-routing-table-route-create vpct-onprem vpct-onprem-default-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop vpct-onprem-to-prod --vpngw vpct-onprem-vpngw-z1 --name vpct-onprem-to-prod-rt
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 192.168.0.0/24 --action deliver --next-hop vpct-prod-to-onprem --vpngw vpct-prod-vpngw-z1 --name vpct-prod-to-onprem-rt
Name          vpct-prod-to-onprem-rt
Action        deliver
Destination   192.168.0.0/24
Next hop      0757-0000016e-0000-4000-8000-00000000016e
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-onprem vpct-onprem-default-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop vpct-onprem-to-prod --vpngw vpct-onprem-vpngw-z1 --name vpct-onprem-to-prod-rt
Name          vpct-onprem-to-prod-rt
Action        deliver
Destination   10.20.0.0/16
Next hop      0757-0000016f-0000-4000-8000-00000000016f
Zone          us-east-1
```
<!-- ev: c4 -->

A route belongs to one zone, and `Next hop` shows the connection's ID. These routes are in zone `us-east-1`, where both gateways are. A server in another zone of `vpct-prod` needs a route in that zone too; this chapter did not test that.

## Step 5: Check the tunnel and the path

```sh
ibmcloud is vpn-gateway-connection vpct-prod-vpngw-z1 vpct-prod-to-onprem
ibmcloud is vpn-gateway-connection vpct-onprem-vpngw-z1 vpct-onprem-to-prod
```

```text
$ ibmcloud is vpn-gateway-connection vpct-prod-vpngw-z1 vpct-prod-to-onprem
Name                                      vpct-prod-to-onprem
Status                                    up
Peer Address                              198.51.100.103
Preshared key                             <psk>
Tunnels                                   Public IP         Status
                                          203.0.113.28    up
                                          198.51.100.203   down
Local IKE Identities                      Type           Value
Attached routes                           ID   Name   Action   Status   Destination   Next hop   Zone
                                          198.51.100.203   down

$ ibmcloud is vpn-gateway-connection vpct-onprem-vpngw-z1 vpct-onprem-to-prod
Name                                      vpct-onprem-to-prod
Status                                    up
Peer Address                              203.0.113.28
Preshared key                             <psk>
Tunnels                                   Public IP         Status
                                          198.51.100.103   up
                                          203.0.113.119    down
Local IKE Identities                      Type           Value
Attached routes                           ID   Name   Action   Status   Destination   Next hop   Zone
                                          203.0.113.119    down
```
<!-- ev: c5 -->

The connection is `up` when one tunnel is up. The second tunnel stayed `down` on both sides, and traffic passed.

The security group and the network ACL of `vpct-prod` have to allow the other side. Add a rule for SSH from the site to the prod server's group, and add the same to the subnet's network ACL, for traffic in both directions. A network ACL is stateless, so each direction needs a rule. The on-premises group also needs an outbound rule: a new security group allows nothing out.

```sh
ibmcloud is security-group-rule-add <prod-server-group> inbound tcp --port-min 22 --port-max 22 --remote 192.168.0.0/24 --name prod-ssh-from-onprem --vpc vpct-prod
ibmcloud is network-acl-rule-add <prod-subnet-acl> allow inbound tcp 192.168.0.0/24 10.20.0.0/16 --destination-port-min 22 --destination-port-max 22 --name allow-onprem-ssh-in --before-rule-id <deny-all-in-id> --vpc vpct-prod
ibmcloud is network-acl-rule-add <prod-subnet-acl> allow outbound tcp 10.20.0.0/16 192.168.0.0/24 --source-port-min 22 --source-port-max 22 --name allow-onprem-ssh-replies-out --before-rule-id <deny-all-out-id> --vpc vpct-prod
ibmcloud is network-acl-rule-add <prod-subnet-acl> allow outbound udp 10.20.0.0/16 192.168.0.0/24 --destination-port-min 53 --destination-port-max 53 --name allow-onprem-dns-out --before-rule-id <deny-all-out-id> --vpc vpct-prod
ibmcloud is network-acl-rule-add <prod-subnet-acl> allow inbound udp 192.168.0.0/24 10.20.0.0/16 --source-port-min 53 --source-port-max 53 --name allow-onprem-dns-replies-in --before-rule-id <deny-all-in-id> --vpc vpct-prod
ibmcloud is security-group-rule-add vpct-onprem-servers-sg outbound tcp --port-min 22 --port-max 22 --remote 10.20.0.0/16 --name onprem-ssh-out --vpc vpct-onprem
```

```text
$ ibmcloud is security-group-rule-add vpct-prod-client-sg inbound tcp --port-min 22 --port-max 22 --remote 192.168.0.0/24 --vpc vpct-prod   (the chapter's rule, here on the test server's group)
Name  client-ssh-from-onprem   (added in setup)
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow inbound tcp 192.168.0.0/24 10.20.0.0/16 --destination-port-min 22 --destination-port-max 22 --name allow-onprem-ssh-in --before-rule-id <deny-all-in-id>
Name                   allow-onprem-ssh-in
Source                 192.168.0.0/24
Destination            10.20.0.0/16
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow outbound tcp 10.20.0.0/16 192.168.0.0/24 --source-port-min 22 --source-port-max 22 --name allow-onprem-ssh-replies-out --before-rule-id <deny-all-out-id>
Name                   allow-onprem-ssh-replies-out
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow outbound udp 10.20.0.0/16 192.168.0.0/24 --destination-port-min 53 --destination-port-max 53 --name allow-onprem-dns-out --before-rule-id <deny-all-out-id>
Name                   allow-onprem-dns-out
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow inbound udp 192.168.0.0/24 10.20.0.0/16 --source-port-min 53 --source-port-max 53 --name allow-onprem-dns-replies-in --before-rule-id <deny-all-in-id>
Name                   allow-onprem-dns-replies-in
```
<!-- ev: c6 -->

From the on-premises server, connect to the prod server, and from the prod server, look up the on-premises name:

```sh
ssh ubuntu@<onprem-floating-ip> "nc -zv -w 3 <prod-server-address> 22"
ssh ubuntu@<prod-server-address> 'dig +short @192.168.0.10 files.onprem.vpct.internal'
```

```text
$ nc -zv -w 3 10.20.0.29 22   (on vpct-onprem-dns-z1-01; the prod group allows 22 from 192.168.0.0/16, the web ACL has no rule yet)
nc: connect to 10.20.0.29 port 22 (tcp) timed out: Operation now in progress
exit 1
$ nc -zv -w 3 $PROD_IP 22   (on vpct-onprem-dns-z1-01)
nc: connect to 10.20.0.29 port 22 (tcp) timed out: Operation now in progress
$ dig +short @192.168.0.10 files.onprem.vpct.internal   (on a vpct-prod server, across the tunnel)
192.168.0.10
$ ibmcloud is security-group-rule-add vpct-onprem-servers-sg outbound tcp --port-min 22 --port-max 22 --remote 10.20.0.0/16 --name onprem-ssh-out --vpc vpct-onprem
Direction              outbound
Name                   onprem-ssh-out
Remote                 10.20.0.0/16
$ nc -zv -w 3 $PROD_IP 22   (on vpct-onprem-dns-z1-01)
Connection to 10.20.0.29 22 port [tcp/ssh] succeeded!
```
<!-- ev: c7 -->

Before the network ACL rules, the connection from the site timed out although the tunnel was up. After them, and after the outbound rule on the on-premises group, SSH worked in both directions and the prod server got the answer `192.168.0.10`.

## What can go wrong

- The connection stays down. The preshared key, the peer address, or the policies differ between the two ends.
- The tunnel is up and nothing passes. A route or a security group rule is missing, or a network ACL denies the traffic. A new security group allows nothing outbound.
- A route's next hop is the connection, so deleting the connection while the route exists is an error.
- The two sides each need their own route. A route on one side gives a one-way path.

## Next steps

Chapter 72 gives administrators a client VPN. To remove what this chapter made:

```sh
ibmcloud is vpc-routing-table-route-delete vpct-prod vpct-prod-default-rt vpct-prod-to-onprem-rt -f
ibmcloud is vpc-routing-table-route-delete vpct-onprem vpct-onprem-default-rt vpct-onprem-to-prod-rt -f
ibmcloud is vpn-gateway-connection-delete vpct-prod-vpngw-z1 vpct-prod-to-onprem -f
ibmcloud is vpn-gateway-connection-delete vpct-onprem-vpngw-z1 vpct-onprem-to-prod -f
ibmcloud is vpn-gateway-delete vpct-prod-vpngw-z1 -f
ibmcloud is vpn-gateway-delete vpct-onprem-vpngw-z1 -f
rm -f psk.txt
ibmcloud is subnet-delete vpct-prod-vpn-z1 --vpc vpct-prod -f
ibmcloud is subnet-delete vpct-onprem-vpn-z1 --vpc vpct-onprem -f
```

```text
$ ibmcloud is vpc-routing-table-route-delete vpct-prod vpct-prod-default-rt vpct-prod-to-onprem-rt -f
Route vpct-prod-to-onprem-rt is deleted.
$ ibmcloud is vpc-routing-table-route-delete vpct-onprem vpct-onprem-default-rt vpct-onprem-to-prod-rt -f
Route vpct-onprem-to-prod-rt is deleted.
$ ibmcloud is vpn-gateway-connection-delete vpct-prod-vpngw-z1 vpct-prod-to-onprem -f
Deletion request for vpn gateway connection vpct-prod-to-onprem has been accepted.
$ ibmcloud is vpn-gateway-connection-delete vpct-onprem-vpngw-z1 vpct-onprem-to-prod -f
Deletion request for vpn gateway connection vpct-onprem-to-prod has been accepted.
$ ibmcloud is vpn-gateway-delete vpct-prod-vpngw-z1 -f
Deletion request for vpn gateway vpct-prod-vpngw-z1 has been accepted.
$ ibmcloud is vpn-gateway-delete vpct-onprem-vpngw-z1 -f
Deletion request for vpn gateway vpct-onprem-vpngw-z1 has been accepted.
(gateways gone after 84s)
$ ibmcloud is subnet-delete vpct-prod-vpn-z1 --vpc vpct-prod -f
Subnet vpct-prod-vpn-z1 is deleted.
$ ibmcloud is subnet-delete vpct-onprem-vpn-z1 --vpc vpct-onprem -f
Subnet vpct-onprem-vpn-z1 is deleted.
```
<!-- ev: c8 -->

The gateways were gone after about 85 seconds. Delete the network ACL rules and the security group rules you added in Step 5 as well.

## Where these come from

- [Creating a VPN gateway](https://cloud.ibm.com/docs/vpc?topic=vpc-vpn-create-gateway): the modes, the key rules, the commands, the route-based steps.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `vpn-gateway-connection-create`, `vpc-routing-table-route-create` and `--next-hop`, `--vpngw`.
