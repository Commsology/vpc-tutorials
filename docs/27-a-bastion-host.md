# Reaching private VPC servers through a bastion host
<!-- evidence: executed -->
<!-- style: v1 -->

Create a bastion server, take the public address off the web server, and reach the web server through the bastion by using a maintenance security group.

This is chapter 27 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 2, Your first VPC. It starts where chapter 26 ends: `vpct-prod-web-z1-01` runs with a floating IP, and you reach it directly over SSH.

By the end you can do five things:

- Create a bastion server with its own security group and floating IP.
- Remove the floating IP from another server.
- Open SSH from the bastion to a server with a maintenance security group, and close it again.
- Connect to a private server through the bastion with one command.
- Check that the private server refuses SSH when the maintenance group is detached.

![The VPC vpct-prod in region us-east. A new bastion server, vpct-prod-bastion-z1-01, sits in the management subnet of zone us-east-1 with a floating IP, and the internet reaches it there. The web server in the web subnet has no floating IP. Two new security groups control SSH.](images/27/bastion-host.drawio.svg)

[Download the diagram](images/27/bastion-host.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The bastion server `vpct-prod-bastion-z1-01` is created in the management subnet `vpct-prod-mgmt-z1`.
2. The floating IP `vpct-prod-bastion-z1-01-fip` lets you reach the bastion over SSH from the internet. The web server `vpct-prod-web-z1-01` no longer has a floating IP, so you reach it only through the bastion.
3. The security group `vpct-prod-bastion-sg` allows SSH in from your address only, and SSH out to the maintenance group only.
4. The security group `vpct-prod-maint-sg` allows SSH from the bastion group. A server joins it only while someone administers it, and the web server is outside it at the end of the chapter.

## Terms used in this tutorial

- **Bastion host**: a server with a public address that accepts SSH, and is the only way in to servers that have none. Also called a jump server.
- **Maintenance security group**: a security group that allows SSH from the bastion. A server joins it only while someone administers it.
- **Jump host**: the server `ssh` connects through on the way to another server (`ssh -J`).

## Before you begin

- Chapters 21 and 22 done, so the management subnet and its ACL exist, and chapter 26 done, with `vpct-prod-web-z1-01` running, and `vpct-lab-key` still in the account.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Bastion server | `vpct-prod-bastion-z1-01` |
| Its security group | `vpct-prod-bastion-sg` |
| Its floating IP | `vpct-prod-bastion-z1-01-fip` |
| Maintenance security group | `vpct-prod-maint-sg` |

The bastion goes in the management subnet `vpct-prod-mgmt-z1` (chapter 21), which uses `vpct-prod-mgmt-acl` (chapter 22). That ACL allows SSH from your own address and traffic inside the VPC, and nothing else.

Traffic reaches the web server like this: your machine, the bastion's floating IP, the bastion, the web server's private address.

## Other options

How to reach servers that have no public address:

| Option | When to pick it | Notes |
|---|---|---|
| Bastion host (this chapter) | A few servers, one admin path to audit | One server to patch and watch. IBM's tutorial uses a maintenance security group the same way |
| A floating IP on each server | A single test server | Every server is exposed to the internet |
| VPN | The admin machine is on a network joined to the VPC | Series 7 |

**IBM's bastion tutorial logs in as root.** IBM's [bastion tutorial](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-secure-management-bastion-server) connects as `root` to an Ubuntu server. IBM's [Connecting to Linux instances](https://cloud.ibm.com/docs/vpc?topic=vpc-vsi_is_connecting_linux) page gives `ubuntu` as the default user for Ubuntu images. This chapter uses `ubuntu`. `ssh root@` to the bastion with the key from chapter 25 fails with `Permission denied (publickey)`, so the second page is right.

## Step 1: Create the two security groups

```sh
for g in bastion maint; do
  ibmcloud is security-group-create vpct-prod-$g-sg vpct-prod --resource-group-name vpct-lab
done
```

```text
Creating security group vpct-prod-bastion-sg in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-0000005e-0000-4000-8000-00000000005e
Name             vpct-prod-bastion-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-0000005e-0000-4000-8000-00000000005e
Created          2026-10-29T15:49:54+00:00
VPC              ID                                          Name
                 r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: sg-create -->

The bastion accepts SSH from your address only:

```sh
MYIP=$(curl -s https://api.ipify.org)/32
ibmcloud is security-group-rule-add vpct-prod-bastion-sg inbound tcp --port-min 22 --port-max 22 --remote $MYIP --name bastion-ssh-in --vpc vpct-prod
```

A server in the maintenance group accepts SSH from the bastion group:

```sh
ibmcloud is security-group-rule-add vpct-prod-maint-sg inbound tcp --port-min 22 --port-max 22 --remote vpct-prod-bastion-sg --name maint-ssh-in --vpc vpct-prod
```

```text
Creating rule for security group vpct-prod-bastion-sg under account <redacted> as user <redacted>...

ID                     r014-0000005f-0000-4000-8000-00000000005f
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   22
Max destination port   22
Local                  0.0.0.0/0
Name                   bastion-ssh-in
Remote                 <your-public-ip>/32

Creating rule for security group vpct-prod-maint-sg under account <redacted> as user <redacted>...

ID                     r014-00000060-0000-4000-8000-000000000060
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   22
Max destination port   22
Local                  0.0.0.0/0
Name                   maint-ssh-in
Remote                 vpct-prod-bastion-sg
```
<!-- ev: sg-rules -->

## Step 2: Limit what the bastion can reach

A new group has no outbound rule, so the bastion can send nothing yet. Allow SSH to the maintenance group and nothing else:

```sh
ibmcloud is security-group-rule-add vpct-prod-bastion-sg outbound tcp --port-min 22 --port-max 22 --remote vpct-prod-maint-sg --name bastion-ssh-out --vpc vpct-prod
ibmcloud is security-group-rules vpct-prod-bastion-sg --vpc vpct-prod
```

```text
Creating rule for security group vpct-prod-bastion-sg under account <redacted> as user <redacted>...

ID                     r014-00000061-0000-4000-8000-000000000061
Direction              outbound
IP version             ipv4
Protocol               tcp
Min destination port   22
Max destination port   22
Local                  0.0.0.0/0
Name                   bastion-ssh-out
Remote                 vpct-prod-maint-sg
Listing rules of security group vpct-prod-bastion-sg under account <redacted> as user <redacted>...
ID                                          Direction   IP version   Remote               Protocol                  Local       Name
r014-0000005f-0000-4000-8000-00000000005f   inbound     ipv4         <your-public-ip>/32     tcp Ports:Min=22,Max=22   0.0.0.0/0   bastion-ssh-in
r014-00000061-0000-4000-8000-000000000061   outbound    ipv4         vpct-prod-maint-sg   tcp Ports:Min=22,Max=22   0.0.0.0/0   bastion-ssh-out
```
<!-- ev: rules-final -->

The bastion now sends only SSH to maintenance-group servers.

## Step 3: Create the bastion

```sh
ibmcloud is instance-create vpct-prod-bastion-z1-01 vpct-prod us-east-1 bx2-2x8 vpct-prod-mgmt-z1 \
  --image <image-name> \
  --keys vpct-lab-key \
  --boot-volume '{"name": "vpct-prod-bastion-z1-01-boot", "volume": {"name": "vpct-prod-bastion-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:2", "chapter:27"]}}' \
  --pnac-name vpct-prod-bastion-z1-01-nic0 \
  --pnac-vni-name vpct-prod-bastion-z1-01-vni0 \
  --pnac-vni-ais false \
  --pnac-vni-ein true \
  --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-prod-bastion-z1-01-ip0 \
  --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-prod-bastion-sg \
  --resource-group-name vpct-lab
```

Use the same `<image-name>` as in chapter 25. When the status is `running`, reserve and tag its floating IP:

```sh
ibmcloud is floating-ip-reserve vpct-prod-bastion-z1-01-fip --vni vpct-prod-bastion-z1-01-vni0 --resource-group-name vpct-lab
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:2,chapter:27"
tag() { ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$(ibmcloud is "$1" "$2" --output json | jq -r .crn)"; }
tag instance vpct-prod-bastion-z1-01
tag floating-ip vpct-prod-bastion-z1-01-fip
tag security-group vpct-prod-bastion-sg
tag security-group vpct-prod-maint-sg
BASTION=$(ibmcloud is floating-ip vpct-prod-bastion-z1-01-fip --output json | jq -r .address)
```

```text
# instance-create
Creating instance vpct-prod-bastion-z1-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_00000062-0000-4000-8000-000000000062
Name                                  vpct-prod-bastion-z1-01
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_00000062-0000-4000-8000-000000000062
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
                                      r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-29T15:50:18+00:00
Network Attachments                   Interface   Name                           ID                                          Subnet              Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-bastion-z1-01-nic0   0757-00000063-0000-4000-8000-000000000063   vpct-prod-mgmt-z1   0757-00000064-0000-4000-8000-000000000064   -             0757-00000065-0000-4000-8000-000000000065   10.20.2.4

Boot volume                           ID   Name   Attachment ID                               Attachment name

# instance (status)
Status  running

# floating-ip-reserve and tag-attach
Creating floating IP vpct-prod-bastion-z1-01-fip in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000066-0000-4000-8000-000000000066
Address          198.51.100.8
Name             vpct-prod-bastion-z1-01-fip
CRN              crn:v1:bluemix:public:is:us-east-1:a/<redacted>::floating-ip:r014-00000066-0000-4000-8000-000000000066
Status           pending
Zone             us-east-1
Created          2026-10-29T15:50:39+00:00
Target           ID                                          Target type                 Name
                 0757-00000065-0000-4000-8000-000000000065   virtual_network_interface   vpct-prod-bastion-z1-01-vni0

Resource group   vpct-lab
The tags were attached
The tags were attached
The tags were attached
The tags were attached
```
<!-- ev: instance -->

The last two commands tag the security groups from Step 1.

## Step 4: Connect to the bastion

```sh
ssh -i ~/.ssh/id_ed25519 ubuntu@$BASTION
```

```text
Warning: Permanently added '198.51.100.8' (ED25519) to the list of known hosts.
vpct-prod-bastion-z1-01
```
<!-- ev: ssh -->

The `ssh` outputs on this page show each command with `hostname` added, so that it prints the server's name and returns. Without it you get a shell prompt on the server.

Type `exit`.

## Step 5: Remove the web server's public address

The web server's address stays in `vpct-prod-web-z1-01-vni0`. Release its floating IP:

```sh
ibmcloud is floating-ip-release vpct-prod-web-z1-01-fip -f
ssh -o ConnectTimeout=5 -i ~/.ssh/id_ed25519 ubuntu@<old-web-fip>
```

```text
Deleting floating IP vpct-prod-web-z1-01-fip under account <redacted> as user <redacted>...
OK
Floating IP vpct-prod-web-z1-01-fip is deleted.
ssh: connect to host 203.0.113.115 port 22: Operation timed out
```
<!-- ev: release -->

The old address no longer answers. Read the web server's private address and save it:

```sh
WEB=$(ibmcloud is instance vpct-prod-web-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
echo "$WEB"
```

```text
10.20.0.4
```
<!-- ev: web -->

## Step 6: Open the maintenance path

The web security group allows SSH only from your public address. A packet from the bastion carries its private address, so the web server refuses it. Join the maintenance group, which allows SSH from the bastion group:

```sh
ibmcloud is security-group-target-add vpct-prod-maint-sg vpct-prod-web-z1-01-vni0 --trt virtual_network_interface --vpc vpct-prod
ssh -J ubuntu@$BASTION ubuntu@$WEB
```

```text
Adding target vpct-prod-web-z1-01-vni0 for security group vpct-prod-maint-sg under account <redacted> as user <redacted>...

ID              0757-0000004c-0000-4000-8000-00000000004c
Name            vpct-prod-web-z1-01-vni0
Href            https://us-east.iaas.cloud.ibm.com/v1/virtual_network_interfaces/0757-0000004c-0000-4000-8000-00000000004c
Resource type   virtual_network_interface
Warning: Permanently added '10.20.0.4' (ED25519) to the list of known hosts.
vpct-prod-web-z1-01
```
<!-- ev: jump -->

The `-J` option connects to the bastion first and then to the web server, using your default key for both, and `-i` does not reach the jump. If your key has another name, put it in `~/.ssh/config` with `IdentityFile`. Type `exit`.

## Step 7: Close the maintenance path

```sh
ibmcloud is security-group-target-remove vpct-prod-maint-sg vpct-prod-web-z1-01-vni0 --trt virtual_network_interface --vpc vpct-prod -f
ssh -o ConnectTimeout=5 -J ubuntu@$BASTION ubuntu@$WEB
```

```text
Detaching target vpct-prod-web-z1-01-vni0 from security group vpct-prod-maint-sg under account <redacted> as user <redacted>...
OK
Target vpct-prod-web-z1-01-vni0 is detached.
Connection timed out during banner exchange
Connection to UNKNOWN port 65535 timed out
```
<!-- ev: remove -->

The connection through the bastion fails. The web server accepts SSH only while it is in the maintenance group.

## Next steps

To remove what this chapter built, delete the bastion server and release its floating IP. Then delete the two security groups. Each group names the other in a rule, and IBM refuses to delete either one (`conflict_field`) until one of those rules is gone, so delete the bastion's outbound rule first. The rule delete command takes the rule's ID, not its name.

```sh
ibmcloud is instance-delete vpct-prod-bastion-z1-01 -f
ibmcloud is floating-ip-release vpct-prod-bastion-z1-01-fip -f
RULE=$(ibmcloud is security-group-rules vpct-prod-bastion-sg --vpc vpct-prod --output json | jq -r '.[] | select(.name == "bastion-ssh-out") | .id')
ibmcloud is security-group-rule-delete vpct-prod-bastion-sg "$RULE" -f --vpc vpct-prod
ibmcloud is security-group-delete vpct-prod-maint-sg -f --vpc vpct-prod
ibmcloud is security-group-delete vpct-prod-bastion-sg -f --vpc vpct-prod
```

```text
Deleting instance vpct-prod-bastion-z1-01 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-bastion-z1-01 has been accepted.
Deleting floating IP vpct-prod-bastion-z1-01-fip under account <redacted> as user <redacted>...
OK
Floating IP vpct-prod-bastion-z1-01-fip is deleted.
Deleting rule bastion-ssh-out from security group vpct-prod-bastion-sg under account <redacted> as user <redacted>...
OK
Rule r014-00000061-0000-4000-8000-000000000061 is deleted.
OK
Security group vpct-prod-maint-sg is deleted.
OK
Security group vpct-prod-bastion-sg is deleted.
```
<!-- ev: teardown -->

Series 2 ends here. Keep `vpct-prod-web-z1-01` and the groups until the series' teardown, or delete the server and the key with chapter 25's commands.

Next is chapter 28, a comparison of the ways in and out of the internet.

## Where these come from

- [Securely access remote instances with a bastion host](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-secure-management-bastion-server): the bastion pattern, the maintenance security group, `ssh -J`.
- [Connecting to Linux instances](https://cloud.ibm.com/docs/vpc?topic=vpc-vsi_is_connecting_linux): default user per image.
- [About security groups](https://cloud.ibm.com/docs/vpc?topic=vpc-using-security-groups): how several groups combine.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the security group target commands.
