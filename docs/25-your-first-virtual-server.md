# Creating your first virtual server and reaching it over SSH
<!-- evidence: executed -->
<!-- style: v1 -->

Create a virtual server in vpct-prod, give it a floating IP, connect over SSH, then block a web request with a network ACL rule and a security group change.

This is chapter 25 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 2, Your first VPC. It starts where chapter 24 ends: `vpct-prod` has subnets, `vpct-prod-web-acl`, `vpct-prod-web-sg` and a public gateway on the app subnet in us-east-1.

By the end you can do five things:

- Upload an SSH public key.
- Create a virtual server with a named virtual network interface, boot volume and security group.
- Give it a floating IP and connect to it over SSH.
- Serve a web page from it.
- Block that page with a network ACL rule, and again with a security group change, and restore it.

![The VPC vpct-prod in region us-east. A new virtual server, vpct-prod-web-z1-01, sits in the web subnet of zone us-east-1 and takes a floating IP. The internet reaches the server through that floating IP.](images/25/first-virtual-server.drawio.svg)

[Download the diagram](images/25/first-virtual-server.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The virtual server `vpct-prod-web-z1-01` is created in the subnet `vpct-prod-web-z1`. It has its own boot volume and virtual network interface, and joins the security group `vpct-prod-web-sg`.
2. The floating IP `vpct-prod-web-z1-01-fip` is attached to the server's network interface. SSH and web requests from the internet reach the server through it. The network ACL `vpct-prod-web-acl` and the security group both filter that traffic.

## Terms used in this tutorial

- **Virtual server instance**: a virtual machine in a VPC. Also called a virtual server or instance.
- **Profile**: the size of a virtual server. `bx2-2x8` is a balanced profile with 2 vCPUs and 8 GiB of memory.
- **Image**: the operating system a virtual server's boot volume is created from.
- **Boot volume**: the block volume that holds the server's operating system.
- **Virtual network interface (VNI)**: a network interface that is its own resource. It holds the server's private address, security groups and floating IP. Chapter 26 covers it further.
- **Reserved IP**: a private address that IBM keeps for one resource, with a name of your choice.
- **Floating IP**: a public IPv4 address that maps to one interface and works in both directions.

## Before you begin

- Chapter 24 done.
- An SSH key pair on your machine. This chapter uses `~/.ssh/id_ed25519` and `~/.ssh/id_ed25519.pub`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| SSH key | `vpct-lab-key` |
| Virtual server | `vpct-prod-web-z1-01` |
| Boot volume | `vpct-prod-web-z1-01-boot` |
| Virtual network interface | `vpct-prod-web-z1-01-vni0` |
| Reserved IP | `vpct-prod-web-z1-01-ip0` |
| Floating IP | `vpct-prod-web-z1-01-fip` |

The server goes in `vpct-prod-web-z1`, uses the profile `bx2-2x8`, and joins `vpct-prod-web-sg`.

## Other options

How a virtual server's network interface is built:

| Option | When to pick it | Notes |
|---|---|---|
| Virtual network interface (this chapter) | Any new build | Has its own lifecycle, IAM permissions, secondary IP addresses and floating IP. IBM says new features are added only to VNIs |
| Instance network interface | You follow an older script | Still supported. IBM's create-instance page shows it. The style is fixed when the server is created: a server cannot mix the two |

How to reach the server:

| Option | When to pick it | Notes |
|---|---|---|
| Floating IP (this chapter) | A short test with one server | Exposes the server to the internet. The security group limits who can connect |
| Bastion host | Several servers | Chapter 27 |
| VPN | Your network and the VPC are joined | Series 7 |

## Step 1: Upload your public key

```sh
ibmcloud is key-create vpct-lab-key @$HOME/.ssh/id_ed25519.pub --key-type ed25519 --resource-group-name vpct-lab
```

```text
Creating key vpct-lab-key in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000044-0000-4000-8000-000000000044
Name             vpct-lab-key
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::key:r014-00000044-0000-4000-8000-000000000044
Type             ed25519
Length           256
FingerPrint      SHA256:YsNI0jdCCZNUZZUwes+gnm465A3l1q3Dqgk+4kI1DbA
Key              ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIzXi0U3J2D3Blo2K/6u4EOhkUtXFy13Kly2a3sfwHPN
Created          2026-10-29T15:45:23+00:00
Resource group   vpct-lab
```
<!-- ev: key-create -->

## Step 2: Choose an image

```sh
ibmcloud is images | grep -i ubuntu
```

```text
r014-00000045-0000-4000-8000-000000000045   ibm-ubuntu-22-04-5-minimal-amd64-20                 available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000046-0000-4000-8000-000000000046   ibm-ubuntu-24-04-5-minimal-amd64-2                  available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000047-0000-4000-8000-000000000047   ibm-ubuntu-26-04-1-minimal-amd64-2                  available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000048-0000-4000-8000-000000000048   ibm-ubuntu-22-04-5-minimal-s390x-9                  available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000049-0000-4000-8000-000000000049   ibm-ubuntu-24-04-4-minimal-s390x-2                  available   public       Default          cloud_init         000000000000e5a00000000000000001
```
<!-- ev: images -->

Pick the newest Ubuntu image that is not deprecated and note its name. Replace `<image-name>` in the next step with it. IBM's page lists `ubuntu` as the default login user for Ubuntu images.

## Step 3: Create the server

The command creates the server, its boot volume, its virtual network interface and the interface's reserved IP in one call.

```sh
ibmcloud is instance-create vpct-prod-web-z1-01 vpct-prod us-east-1 bx2-2x8 vpct-prod-web-z1 \
  --image <image-name> \
  --keys vpct-lab-key \
  --boot-volume '{"name": "vpct-prod-web-z1-01-boot", "volume": {"name": "vpct-prod-web-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:2", "chapter:25"]}}' \
  --pnac-name vpct-prod-web-z1-01-nic0 \
  --pnac-vni-name vpct-prod-web-z1-01-vni0 \
  --pnac-vni-ais false \
  --pnac-vni-ein true \
  --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-prod-web-z1-01-ip0 \
  --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-prod-web-sg \
  --resource-group-name vpct-lab
```

```text
Creating instance vpct-prod-web-z1-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_0000004a-0000-4000-8000-00000000004a
Name                                  vpct-prod-web-z1-01
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_0000004a-0000-4000-8000-00000000004a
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

Created                               2026-10-29T15:45:35+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z1-01-nic0   0757-0000004b-0000-4000-8000-00000000004b   vpct-prod-web-z1   0757-0000000c-0000-4000-8000-00000000000c   -             0757-0000004c-0000-4000-8000-00000000004c   10.20.0.4

Boot volume                           ID   Name   Attachment ID                               Attachment name
```
<!-- ev: instance-create -->

Check until the status is `running`:

```sh
ibmcloud is instance vpct-prod-web-z1-01
```

```text
Getting instance vpct-prod-web-z1-01 under account <redacted> as user <redacted>...

ID                                    0757_0000004a-0000-4000-8000-00000000004a
Name                                  vpct-prod-web-z1-01
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_0000004a-0000-4000-8000-00000000004a
Status                                running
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
Lifecycle Reasons                     Code   Message
                                      -      -

Lifecycle State                       stable
Metadata service                      Enabled   Protocol   Response hop limit
                                      false     http       1

Image                                 ID                                          Name
                                      r014-00000047-0000-4000-8000-000000000047   ibm-ubuntu-26-04-1-minimal-amd64-2

Numa Count                            1
VPC                                   ID                                          Name
                                      r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-29T15:45:35+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z1-01-nic0   0757-0000004b-0000-4000-8000-00000000004b   vpct-prod-web-z1   0757-0000000c-0000-4000-8000-00000000000c   -             0757-0000004c-0000-4000-8000-00000000004c   10.20.0.4

Boot volume                           ID                                          Name                           Attachment ID                               Attachment name
                                      r014-0000004d-0000-4000-8000-00000000004d   vpct-prod-web-z1-01-boot-vol   0757-0000004e-0000-4000-8000-00000000004e   vpct-prod-web-z1-01-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Threads per core                      2
```
<!-- ev: instance-running -->

## Step 4: Tag the server and its parts

The boot volume took its tags in Step 3. Tag the rest:

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:2,chapter:25"
CRN=$(ibmcloud is instance vpct-prod-web-z1-01 --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
CRN=$(ibmcloud is virtual-network-interface vpct-prod-web-z1-01-vni0 --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
CRN=$(ibmcloud is key vpct-lab-key --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
```

```text
The tags were attached
The tags were attached
The tags were attached
```
<!-- ev: tags -->

## Step 5: Give the server a floating IP

```sh
ibmcloud is floating-ip-reserve vpct-prod-web-z1-01-fip --vni vpct-prod-web-z1-01-vni0 --resource-group-name vpct-lab
```

```text
Creating floating IP vpct-prod-web-z1-01-fip in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-0000004f-0000-4000-8000-00000000004f
Address          203.0.113.115
Name             vpct-prod-web-z1-01-fip
CRN              crn:v1:bluemix:public:is:us-east-1:a/<redacted>::floating-ip:r014-0000004f-0000-4000-8000-00000000004f
Status           pending
Zone             us-east-1
Created          2026-10-29T15:46:14+00:00
Target           ID                                          Target type                 Name
                 0757-0000004c-0000-4000-8000-00000000004c   virtual_network_interface   vpct-prod-web-z1-01-vni0

Resource group   vpct-lab
```
<!-- ev: fip-reserve -->

Tag it, and save its address:

```sh
CRN=$(ibmcloud is floating-ip vpct-prod-web-z1-01-fip --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
FIP=$(ibmcloud is floating-ip vpct-prod-web-z1-01-fip --output json | jq -r .address)
```

A floating IP stays in the account until you release it, even after the server is deleted, and it is billed while it exists.

```text
The tags were attached
```
<!-- ev: fip-tag -->

## Step 6: Connect over SSH

```sh
ssh -i ~/.ssh/id_ed25519 ubuntu@$FIP
```

```text
$ ssh -i ~/.ssh/id_ed25519 ubuntu@$FIP hostname
Warning: Permanently added '<floating-ip>' (ED25519) to the list of known hosts.
vpct-prod-web-z1-01
```
<!-- ev: ssh -->

The output shows the command with `hostname` added, so that it prints the server's name and returns. Without it you get a shell prompt on the server. The first connection asks you to accept the host key, which is the `Warning` line.

If your machine offers several keys, the server can refuse the login with `Too many authentication failures` before it reaches this one. Add `-o IdentitiesOnly=yes` to the command.

The web ACL and the web security group both allow port 22 from your address only. The login works from your machine and fails from any other address.

## Step 7: Serve a web page

On the server, start a web server on port 80:

```sh
echo "vpct-prod-web-z1-01" | sudo tee /tmp/index.html
cd /tmp && sudo python3 -m http.server 80
```

Leave it running. In a second terminal on your machine, request the page:

```sh
curl -m 5 http://$FIP/
```

```text
vpct-prod-web-z1-01
```
<!-- ev: curl -->

The page text prints. The ACL allows port 80 inbound, the security group allows it, and the replies leave through the ACL's outbound reply rule.

## Step 8: Block the page at the network ACL

Add a deny rule before the rule that allows port 80, then request the page again:

```sh
ibmcloud is network-acl-rule-add vpct-prod-web-acl deny inbound tcp 0.0.0.0/0 10.20.0.0/16 \
  --destination-port-min 80 --destination-port-max 80 --name deny-http-test --before-rule allow-http-in --vpc vpct-prod
curl -m 5 http://$FIP/
```

```text
Adding rule for network ACL r014-00000050-0000-4000-8000-000000000050 under account <redacted> as user <redacted>...

ID                     00000051-0000-4000-8000-000000000051
Name                   deny-http-test
Direction              inbound
Action                 deny
IP version             ipv4
Source                 0.0.0.0/0
Destination            10.20.0.0/16
Protocol               tcp
Min source port        1
Max source port        65535
Min destination port   80
Max destination port   80
Created                2026-10-29T15:47:17+00:00
curl: (28) Connection timed out after 5003 milliseconds
```
<!-- ev: acl-deny -->

The request times out. The ACL drops the packet before the server sees it. Remove the rule, and the page returns:

```sh
ibmcloud is network-acl-rule-delete vpct-prod-web-acl deny-http-test -f --vpc vpct-prod
curl -m 5 http://$FIP/
```

```text
Deleting rule deny-http-test from network ACL vpct-prod-web-acl under account <redacted> as user <redacted>...
OK
Rule deny-http-test is deleted.
vpct-prod-web-z1-01
```
<!-- ev: acl-restore -->

## Step 9: Block the page at the security group

Find the ID of the port 80 rule in the web group, delete it, and request the page:

```sh
ibmcloud is security-group-rules vpct-prod-web-sg --vpc vpct-prod
```

```text
Listing rules of security group vpct-prod-web-sg under account <redacted> as user <redacted>...
ID                                          Direction   IP version   Remote             Protocol                    Local       Name
r014-00000038-0000-4000-8000-000000000038   inbound     ipv4         0.0.0.0/0          tcp Ports:Min=443,Max=443   0.0.0.0/0   web-https-in
r014-0000003a-0000-4000-8000-00000000003a   inbound     ipv4         0.0.0.0/0          tcp Ports:Min=80,Max=80     0.0.0.0/0   web-http-in
r014-0000003b-0000-4000-8000-00000000003b   inbound     ipv4         <your-public-ip>/32   tcp Ports:Min=22,Max=22     0.0.0.0/0   web-ssh-in
r014-0000003c-0000-4000-8000-00000000003c   inbound     ipv4         <your-public-ip>/32   icmp Type=8,Code=0          0.0.0.0/0   web-ping-in
r014-0000003d-0000-4000-8000-00000000003d   outbound    ipv4         0.0.0.0/0          icmp_tcp_udp                0.0.0.0/0   web-all-out
```
<!-- ev: sg-rules-before -->

```sh
ibmcloud is security-group-rule-delete vpct-prod-web-sg <port-80-rule-id> -f --vpc vpct-prod
curl -m 5 http://$FIP/
```

The request times out again, this time at the security group. Add the rule back:

```sh
ibmcloud is security-group-rule-add vpct-prod-web-sg inbound tcp --port-min 80 --port-max 80 --name web-http-in --vpc vpct-prod
curl -m 5 http://$FIP/
```

```text
Deleting rule r014-0000003a-0000-4000-8000-00000000003a from security group  vpct-prod-web-sg under account <redacted> as user <redacted>...
OK
Rule r014-0000003a-0000-4000-8000-00000000003a is deleted.
curl: (28) Connection timed out after 5002 milliseconds

Creating rule for security group vpct-prod-web-sg under account <redacted> as user <redacted>...

ID                     r014-00000052-0000-4000-8000-000000000052
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   80
Max destination port   80
Local                  0.0.0.0/0
Name                   web-http-in
Remote                 0.0.0.0/0
vpct-prod-web-z1-01
```
<!-- ev: sg-block-restore -->

Stop the web server with Ctrl-C and leave the SSH session with `exit`.

## Next steps

To remove what this chapter built, delete the server, release the floating IP, and delete the key. The boot volume and the virtual network interface go with the server. The server is billed while it exists, and the floating IP is billed until released. If you did chapter 27, it already released the floating IP, and the release command fails with `No resource found`.

IBM refuses to delete the key while the server that uses it still exists, and a deleted server takes a short time to go. Run the key delete after the server is gone.

```sh
ibmcloud is instance-delete vpct-prod-web-z1-01 -f
ibmcloud is floating-ip-release vpct-prod-web-z1-01-fip -f
ibmcloud is instance vpct-prod-web-z1-01
ibmcloud is key-delete vpct-lab-key -f
```

```text
Deleting instance vpct-prod-web-z1-01 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-web-z1-01 has been accepted.
FAILED
No resource found with ID or name: vpct-prod-web-z1-01-fip

Deleting key vpct-lab-key under account <redacted> as user <redacted>...
FAILED
Failed to delete key vpct-lab-key.

FAILED
Error code: conflict_field
Error message: SSH-key still in use by 1 instance(s). First instance ID: 0757_0000004a-0000-4000-8000-00000000004a
Trace ID: 00000053-0000-4000-8000-000000000053

FAILED
No resource found with ID or name: vpct-prod-web-z1-01

Deleting key vpct-lab-key under account <redacted> as user <redacted>...
OK
Key vpct-lab-key is deleted.
--- instances
--- volumes
--- virtual network interfaces
--- floating IPs
vpct-prod-pgw-z1
```
<!-- ev: teardown -->

Chapter 26 starts from this server and adds a second interface. Keep it until then.

Next is chapter 26, reserved IPs and virtual network interfaces.

## Where these come from

- [Creating virtual server instances](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-virtual-servers): the create command, the profile, the image and key lists, the floating IP.
- [Connecting to Linux instances](https://cloud.ibm.com/docs/vpc?topic=vpc-vsi_is_connecting_linux): the default login user, the SSH command.
- [About virtual network interfaces](https://cloud.ibm.com/docs/vpc?topic=vpc-vni-about): what a VNI holds, and that new features are on VNIs only.
- [About floating IPs](https://cloud.ibm.com/docs/vpc?topic=vpc-fip-about): the floating IP is not released with the server.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the options used here.
