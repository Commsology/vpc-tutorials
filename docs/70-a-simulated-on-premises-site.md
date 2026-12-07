# Building a simulated on-premises site in a VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Create the VPC vpct-onprem with one server that runs a DNS service for onprem.vpct.internal, and show that it has no network path to the other VPCs.

This is chapter 70 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the first chapter of series 7, Connecting VPCs and sites. A second VPC stands in for an on-premises site. It is a stand-in: it runs in IBM Cloud, in the same region. The later chapters join it to the estate with a VPN, and chapter 55's forwarding rule finally reaches a server that answers.

By the end you can do five things:

- Create a VPC with the address range `192.168.0.0/16`, which no other VPC in the series uses.
- Create a subnet and a server with a fixed address, `192.168.0.10`.
- Run a DNS service on the server for the zone `onprem.vpct.internal`.
- Check the answer from the server itself.
- Show that `vpct-prod` cannot reach it.

![In region us-east, a new VPC vpct-onprem with one zone, one subnet, a public gateway, a security group and a DNS server stands in for an on-premises site. The internet reaches the server through a floating IP. The VPC vpct-prod has no path to it.](images/70/onprem-site.drawio.svg)

[Download the diagram](images/70/onprem-site.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The VPC `vpct-onprem` has the range 192.168.0.0/16.
2. The address prefix `vpct-onprem-z1` (192.168.0.0/18) is in us-east-1.
3. The subnet `vpct-onprem-servers-z1` has the range 192.168.0.0/24.
4. The public gateway `vpct-onprem-pgw-z1` gives the subnet outbound access.
5. The security group `vpct-onprem-servers-sg` allows SSH from your address, DNS from 10.0.0.0/8 and traffic inside the site.
6. The server `vpct-onprem-dns-z1-01` at 192.168.0.10 runs a DNS service for `onprem.vpct.internal`. The floating IP `vpct-onprem-dns-z1-01-fip` is for your own SSH access.
7. A server in `vpct-prod` and the site's server cannot reach each other. Both connection tests time out.

## Terms used in this tutorial

- **On-premises site**: here, a VPC that stands in for a customer's own data centre.
- **Address prefix**: the range of addresses a VPC zone holds. With manual address prefix management you create them yourself.
- **Reserved IP**: an address in a subnet that you keep for one purpose.
- **DNS forwarding**: a resolver sends queries for one zone to another DNS server.

## Before you begin

- Chapters 20 to 25 done, so the naming, the tags and the SSH key `vpct-lab-key` exist.
- Chapter 55 done or planned: its custom resolver forwards `onprem.vpct.internal` to `192.168.0.10`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | Address |
|---|---|---|
| VPC | `vpct-onprem` | `192.168.0.0/16` |
| Address prefix | `vpct-onprem-z1` | `192.168.0.0/18`, us-east-1 |
| Subnet | `vpct-onprem-servers-z1` | `192.168.0.0/24` |
| Public gateway | `vpct-onprem-pgw-z1` | |
| Security group | `vpct-onprem-servers-sg` | |
| Server | `vpct-onprem-dns-z1-01` | `192.168.0.10` |

The address plan gives the site one zone and no other VPC overlaps it.

## Step 1: Create the VPC and rename its defaults

```sh
ibmcloud is vpc-create vpct-onprem --address-prefix-management manual --resource-group-name vpct-lab
ibmcloud is vpc-address-prefix-create vpct-onprem-z1 vpct-onprem us-east-1 192.168.0.0/18
DEFAULT_SG_ID=$(ibmcloud is vpc vpct-onprem --output json | jq -r '.default_security_group.id')
DEFAULT_ACL_ID=$(ibmcloud is vpc vpct-onprem --output json | jq -r '.default_network_acl.id')
DEFAULT_RT_ID=$(ibmcloud is vpc vpct-onprem --output json | jq -r '.default_routing_table.id')
ibmcloud is security-group-update "$DEFAULT_SG_ID" --name vpct-onprem-default-sg
ibmcloud is network-acl-update "$DEFAULT_ACL_ID" --name vpct-onprem-default-acl
ibmcloud is vpc-routing-table-update vpct-onprem "$DEFAULT_RT_ID" --name vpct-onprem-default-rt
```

```text
$ ibmcloud is vpc-create vpct-onprem --address-prefix-management manual --resource-group-name vpct-lab
Creating vpc vpct-onprem in resource group vpct-lab
Name                                           vpct-onprem
Status                                         available
Default network ACL                            ID                                          Name
Default security group                         ID                                          Name
Default routing table                          ID                                          Name
$ ibmcloud is vpc-address-prefix-create vpct-onprem-z1 vpct-onprem us-east-1 192.168.0.0/18
Name          vpct-onprem-z1
CIDR block    192.168.0.0/18
Zone          us-east-1
$ ibmcloud is security-group-update "$DEFAULT_SG_ID" --name vpct-onprem-default-sg
Name             vpct-onprem-default-sg
$ ibmcloud is network-acl-update "$DEFAULT_ACL_ID" --name vpct-onprem-default-acl
Name             vpct-onprem-default-acl
$ ibmcloud is vpc-routing-table-update vpct-onprem "$DEFAULT_RT_ID" --name vpct-onprem-default-rt
Name                                       vpct-onprem-default-rt
```
<!-- ev: step1 -->

Tag the VPC and its defaults as chapter 20 does, with `series:7` and `chapter:70`.

## Step 2: Create the subnet and a public gateway

The server downloads a package, so the subnet needs outbound access (chapter 24):

```sh
ibmcloud is subnet-create vpct-onprem-servers-z1 vpct-onprem --ipv4-cidr-block 192.168.0.0/24 --resource-group-name vpct-lab
ibmcloud is public-gateway-create vpct-onprem-pgw-z1 vpct-onprem us-east-1 --resource-group-name vpct-lab
ibmcloud is subnet-update vpct-onprem-servers-z1 --pgw vpct-onprem-pgw-z1 --vpc vpct-onprem
```

```text
$ ibmcloud is subnet-create vpct-onprem-servers-z1 vpct-onprem --ipv4-cidr-block 192.168.0.0/24 --resource-group-name vpct-lab
Name                vpct-onprem-servers-z1
Status              pending
IPv4 CIDR           192.168.0.0/24
Zone                us-east-1
$ ibmcloud is public-gateway-create vpct-onprem-pgw-z1 vpct-onprem us-east-1 --resource-group-name vpct-lab
Name             vpct-onprem-pgw-z1
Status           available
Zone             us-east-1
Floating IP      ID                                          Name                 Address
$ ibmcloud is subnet-update vpct-onprem-servers-z1 --pgw vpct-onprem-pgw-z1 --vpc vpct-onprem
Name                vpct-onprem-servers-z1
CRN                 crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000168-0000-4000-8000-000000000168
--
Public Gateway      ID                                          Name
```
<!-- ev: step2 -->

## Step 3: Create the security group

A new security group allows nothing out, so open what the server needs: web access for the package download, and DNS. Allow SSH from your own address, DNS from the private ranges of the estate, and all traffic inside the site. Name every rule. Replace `<your-address>` with the public address of your workstation:

```sh
ibmcloud is security-group-create vpct-onprem-servers-sg vpct-onprem --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound tcp --port-min 22 --port-max 22 --remote <your-address>/32 --name onprem-ssh-in --vpc vpct-onprem
ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound udp --port-min 53 --port-max 53 --remote 10.0.0.0/8 --name onprem-dns-udp-in --vpc vpct-onprem
ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound tcp --port-min 53 --port-max 53 --remote 10.0.0.0/8 --name onprem-dns-tcp-in --vpc vpct-onprem
ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound all --remote vpct-onprem-servers-sg --name onprem-internal-in --vpc vpct-onprem
ibmcloud is security-group-rule-add vpct-onprem-servers-sg outbound tcp --port-min 80 --port-max 80 --remote 0.0.0.0/0 --name onprem-http-out --vpc vpct-onprem
ibmcloud is security-group-rule-add vpct-onprem-servers-sg outbound tcp --port-min 443 --port-max 443 --remote 0.0.0.0/0 --name onprem-https-out --vpc vpct-onprem
ibmcloud is security-group-rule-add vpct-onprem-servers-sg outbound udp --port-min 53 --port-max 53 --remote 0.0.0.0/0 --name onprem-dns-out --vpc vpct-onprem
```

```text
$ ibmcloud is security-group-create vpct-onprem-servers-sg vpct-onprem --resource-group-name vpct-lab
Name             vpct-onprem-servers-sg
$ ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound tcp --port-min 22 --port-max 22 --remote <your-address>/32 --name ... --vpc vpct-onprem
Direction              inbound
Protocol               tcp
Name                   onprem-ssh-in
Remote                 <your-address>/32
$ ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound udp --port-min 53 --port-max 53 --remote 10.0.0.0/8 --name ... --vpc vpct-onprem
Direction              inbound
Protocol               udp
Name                   onprem-dns-udp-in
Remote                 10.0.0.0/8
$ ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound tcp --port-min 53 --port-max 53 --remote 10.0.0.0/8 --name ... --vpc vpct-onprem
Direction              inbound
Protocol               tcp
Name                   onprem-dns-tcp-in
Remote                 10.0.0.0/8
$ ibmcloud is security-group-rule-add vpct-onprem-servers-sg inbound all --remote vpct-onprem-servers-sg --name ... --vpc vpct-onprem
Direction    inbound
Protocol     icmp_tcp_udp
Name         onprem-internal-in
Remote       vpct-onprem-servers-sg
```
<!-- ev: step3 -->

The run added the four inbound rules; the three outbound rules came after the package download failed without them.

## Step 4: Create the server with a fixed address

```sh
ibmcloud is instance-create vpct-onprem-dns-z1-01 vpct-onprem us-east-1 bx2-2x8 vpct-onprem-servers-z1 \
  --image <image-name> --keys vpct-lab-key \
  --boot-volume '{"name": "vpct-onprem-dns-z1-01-boot", "volume": {"name": "vpct-onprem-dns-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:7", "chapter:70"]}}' \
  --pnac-name vpct-onprem-dns-z1-01-nic0 --pnac-vni-name vpct-onprem-dns-z1-01-vni0 \
  --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true \
  --pnac-vni-rip-address 192.168.0.10 --pnac-vni-rip-name vpct-onprem-dns-z1-01-ip0 --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-onprem-servers-sg --resource-group-name vpct-lab
ibmcloud is floating-ip-reserve vpct-onprem-dns-z1-01-fip --vni vpct-onprem-dns-z1-01-vni0 --resource-group-name vpct-lab
```

```text
$ ibmcloud is instance-create vpct-onprem-dns-z1-01 vpct-onprem us-east-1 bx2-2x8 vpct-onprem-servers-z1 --image <image-name> --keys vpct-lab-key ... --pnac-vni-rip-address 192.168.0.10 ... --pnac-vni-sgs vpct-onprem-servers-sg
Name                                  vpct-onprem-dns-z1-01
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_00000169-0000-4000-8000-000000000169
Status                                pending
Availability Class                    standard
--
Network Attachments                   Interface   Name                         ID                                          Subnet                   Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-onprem-dns-z1-01-nic0   0757-0000016a-0000-4000-8000-00000000016a   vpct-onprem-servers-z1   0757-00000168-0000-4000-8000-000000000168   -             0757-0000016b-0000-4000-8000-00000000016b   192.168.0.10
$ ibmcloud is floating-ip-reserve vpct-onprem-dns-z1-01-fip --vni vpct-onprem-dns-z1-01-vni0 --resource-group-name vpct-lab
Address          <floating-ip>
Name             vpct-onprem-dns-z1-01-fip
Target           ID                                          Target type                 Name
```
<!-- ev: step4 -->

A floating IP for a network attachment goes on the virtual network interface (`--vni`), not on the attachment. Tag the server, the interface, the reserved IP and the floating IP as chapter 25 does.

The address `192.168.0.10` is the one in chapter 55's forwarding rule. The floating IP is for your own SSH access to this site only.

## Step 5: Run the DNS service

Install `dnsmasq`, answer for the zone, and look up a name on the server:

```sh
ssh ubuntu@<floating-ip> 'sudo apt-get update && sudo apt-get install -y dnsmasq dnsutils'
ssh ubuntu@<floating-ip> 'printf "listen-address=192.168.0.10\nbind-interfaces\nno-resolv\nhost-record=files.onprem.vpct.internal,192.168.0.10\n" | sudo tee /etc/dnsmasq.d/onprem.conf && sudo systemctl restart dnsmasq'
ssh ubuntu@<floating-ip> 'dig +short @192.168.0.10 files.onprem.vpct.internal'
```

```text
$ sudo apt-get update && sudo apt-get install -y dnsmasq dnsutils

No user sessions are running outdated binaries.

No VM guests are running outdated hypervisor (qemu) binaries on this host.
--- port 53 before config:
UNCONN 0      0             127.0.0.54:53        0.0.0.0:*    users:(("systemd-resolve",pid=498,fd=18))
UNCONN 0      0          127.0.0.53%lo:53        0.0.0.0:*    users:(("systemd-resolve",pid=498,fd=16))
$ printf "listen-address=192.168.0.10
bind-interfaces
no-resolv
host-record=files.onprem.vpct.internal,192.168.0.10
" | sudo tee /etc/dnsmasq.d/onprem.conf && sudo systemctl restart dnsmasq
listen-address=192.168.0.10
bind-interfaces
no-resolv
host-record=files.onprem.vpct.internal,192.168.0.10
active
$ dig +short @192.168.0.10 files.onprem.vpct.internal
192.168.0.10
UNCONN 0      0           192.168.0.10:53        0.0.0.0:*    users:(("dnsmasq",pid=2071,fd=4))        
UNCONN 0      0             127.0.0.54:53        0.0.0.0:*    users:(("systemd-resolve",pid=498,fd=18))
UNCONN 0      0          127.0.0.53%lo:53        0.0.0.0:*    users:(("systemd-resolve",pid=498,fd=16))
```
<!-- ev: step5 -->

On the Ubuntu image the resolver service already holds port 53, but only on `127.0.0.53` and `127.0.0.54`. With `listen-address` and `bind-interfaces`, dnsmasq binds to `192.168.0.10` alone and the two coexist, so nothing needs to be stopped.

## Step 6: Show that there is no path to the estate

Test in both directions. From a server in `vpct-prod`, try the DNS port of the site's server. From the site's server, try SSH to that prod server's private address:

```sh
ssh ubuntu@<prod-server> 'nc -zv -w 3 192.168.0.10 53'
ssh ubuntu@<floating-ip> 'nc -zv -w 3 <prod-server-private-address> 22'
```

```text
$ nc -zv -w 3 192.168.0.10 53   (on a vpct-prod server)
exit 1
nc: connect to 192.168.0.10 port 53 (tcp) timed out: Operation now in progress
$ nc -zv -w 3 10.20.0.29 22   (on vpct-onprem-dns-z1-01, the other direction)
exit 1
nc: connect to 10.20.0.29 port 22 (tcp) timed out: Operation now in progress
```
<!-- ev: step6 -->

Both connections time out. The two VPCs have no route between them. That is not the only thing that stops the traffic here: the prod subnet's network ACL and the site's security group would also drop it. So the timeout shows that the traffic does not pass, not why. Chapter 71 adds the route and the rules together.

## Next steps

Leave the site in place for chapters 71 to 78. To remove it:

```sh
ibmcloud is floating-ip-release vpct-onprem-dns-z1-01-fip -f
ibmcloud is instance-delete vpct-onprem-dns-z1-01 -f
ibmcloud is subnet-public-gateway-detach vpct-onprem-servers-z1 --vpc vpct-onprem -f
ibmcloud is public-gateway-delete vpct-onprem-pgw-z1 -f
ibmcloud is subnet-delete vpct-onprem-servers-z1 --vpc vpct-onprem -f
ibmcloud is security-group-delete vpct-onprem-servers-sg --vpc vpct-onprem -f
ibmcloud is vpc-delete vpct-onprem -f
```

```text
$ ibmcloud is floating-ip-release vpct-onprem-dns-z1-01-fip -f
Deleting floating IP vpct-onprem-dns-z1-01-fip under account <redacted> as user <redacted>...
OK
Floating IP vpct-onprem-dns-z1-01-fip is deleted.
$ ibmcloud is instance-delete vpct-onprem-dns-z1-01 -f
Deleting instance vpct-onprem-dns-z1-01 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-onprem-dns-z1-01 has been accepted.
$ ibmcloud is subnet-update vpct-onprem-servers-z1 --pgw "" --vpc vpct-onprem
$ ibmcloud is subnet-public-gateway-detach vpct-onprem-servers-z1 --vpc vpct-onprem -f
Detaching public gateway from subnet vpct-onprem-servers-z1 under account <redacted> as user <redacted>...
OK
Public gateway is detached.
$ ibmcloud is public-gateway-delete vpct-onprem-pgw-z1 -f
Deleting public gateway vpct-onprem-pgw-z1 under account <redacted> as user <redacted>...
OK
Public gateway vpct-onprem-pgw-z1 is deleted.
$ ibmcloud is subnet-delete vpct-onprem-servers-z1 --vpc vpct-onprem -f
$ ibmcloud is security-group-delete vpct-onprem-servers-sg --vpc vpct-onprem -f
Deleting security group vpct-onprem-servers-sg under account <redacted> as user <redacted>...
OK
Security group vpct-onprem-servers-sg is deleted.
$ ibmcloud is vpc-delete vpct-onprem -f
Deleting vpc vpct-onprem under account <redacted> as user <redacted>...
OK
vpc vpct-onprem is deleted.
```
<!-- ev: step7 -->

The subnet delete printed nothing in the run and the subnet was gone afterwards. The run waited for the server to finish deleting before the subnet delete.

## Where these come from

- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `vpc-create`, `instance-create` and its primary network attachment options, `subnet-update`, `public-gateway-create`.
- Chapters 20, 21, 24 and 25 of this series: the same steps for `vpct-prod`.
