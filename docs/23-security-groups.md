# Controlling server traffic with security groups in IBM VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Create a security group for the web tier and one for the app tier of vpct-prod, add rules that name an address or another security group, and read them back.

This is chapter 23 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 2, Your first VPC. It starts where chapter 22 ends: the subnets of `vpct-prod` have their own network ACLs, and no server exists yet.

By the end you can do four things:

- Create a security group in a named resource group.
- Add inbound rules for an address range and for another security group.
- Read a security group's rules.
- Say which of the two layers, the ACL or the security group, drops a given packet.

![The VPC vpct-prod in region us-east with its nine subnets in grey. Two security groups, one for the web tier and one for the app tier, are new. The internet reaches the web group on ports 443 and 80.](images/23/security-groups.drawio.svg)

[Download the diagram](images/23/security-groups.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The security group `vpct-prod-web-sg` allows inbound TCP 443 and 80 from anywhere, and SSH and ping from your address only. It is drawn once, but it applies to the whole VPC.
2. The security group `vpct-prod-app-sg` allows inbound TCP 8080 and 22 from members of `vpct-prod-web-sg` only. No server uses either group yet.

## Terms used in this tutorial

- **Security group**: a set of allow rules applied to the network interfaces of servers, load balancers and other targets. Traffic that matches no rule is dropped.
- **Target**: a resource that a security group is attached to, such as a virtual server's network interface.
- **Remote**: the part of a rule that says where traffic comes from, or goes to. It is an address, a CIDR block or another security group.
- **Stateful**: a rule that allows traffic one way also allows the replies. A security group is stateful. A network ACL is not.

## Before you begin

- Chapter 22 done: `vpct-prod` has `vpct-prod-web-acl` and `vpct-prod-app-acl` attached.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What the two security groups allow

A security group applies to a server's network interface, not to a subnet. One group can serve targets in many subnets and zones, so this chapter makes one group per tier for the whole VPC.

The web group, `vpct-prod-web-sg`:

| Direction | Protocol | Port | Remote | Purpose |
|---|---|---|---|---|
| Inbound | TCP | 443 | 0.0.0.0/0 | HTTPS from anywhere |
| Inbound | TCP | 80 | 0.0.0.0/0 | HTTP from anywhere |
| Inbound | TCP | 22 | `<your-public-ip>/32` | SSH from your machine only |
| Inbound | ICMP | type 8, code 0 | `<your-public-ip>/32` | Ping from your machine only |
| Outbound | all | any | 0.0.0.0/0 | Anything the server starts |

The app group, `vpct-prod-app-sg`:

| Direction | Protocol | Port | Remote | Purpose |
|---|---|---|---|---|
| Inbound | TCP | 8080 | `vpct-prod-web-sg` | Web servers reach the app tier |
| Inbound | TCP | 22 | `vpct-prod-web-sg` | SSH from a web server |
| Outbound | all | any | 0.0.0.0/0 | Anything the server starts |

A rule that names a security group applies to every target the group is attached to now and later, so a new web server needs no change to the app group. A new group has no rules at all, outbound as well, so each group gets an outbound allow rule in the steps of this chapter. The VPC's default security group is different: it starts with an outbound allow rule and an inbound rule from itself.

Two layers filter each packet: the network ACL from chapter 22 at the subnet, and the security group at the interface. The packet needs an allow at both. The web ACL allows ports 80 and 443 from anywhere and port 22 from your address only, and the web group allows the same, so for the web servers the two layers agree. The app ACL allows only addresses inside the VPC, so the app group's rules work on top of it.

## Other options

Where to keep the rules for a tier:

| Option | When to pick it | Notes |
|---|---|---|
| One group per tier (this chapter) | The tiers need different rules | Add a group for a new role without touching the others |
| The VPC's default security group | A throwaway test | A server created without a group joins it, so changes to its rules reach every such server |
| Several groups on one interface | A rule set shared by many tiers, such as ping | IBM combines the rules of every attached group, and the least restrictive rule wins |

## Step 1: Create the security groups

```sh
for t in web app; do
  ibmcloud is security-group-create vpct-prod-$t-sg vpct-prod --resource-group-name vpct-lab
done
```

```text
Creating security group vpct-prod-web-sg in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000037-0000-4000-8000-000000000037
Name             vpct-prod-web-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-00000037-0000-4000-8000-000000000037
Created          2026-10-29T15:43:32+00:00
VPC              ID                                          Name
                 r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: sg-create -->

A new group has no rules. Check:

```sh
ibmcloud is security-group vpct-prod-web-sg
```

```text
Getting security group vpct-prod-web-sg under account <redacted> as user <redacted>...

ID               r014-00000037-0000-4000-8000-000000000037
Name             vpct-prod-web-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-00000037-0000-4000-8000-000000000037
Created          2026-10-29T15:43:32+00:00
VPC              ID                                          Name
                 r014-0000000f-0000-4000-8000-00000000000f   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: sg-new -->

## Step 2: Add the web rules

Find your public address, then add the rules:

```sh
MYIP=$(curl -s https://api.ipify.org)/32
A=vpct-prod-web-sg
ibmcloud is security-group-rule-add $A inbound tcp --port-min 443 --port-max 443 --name web-https-in --vpc vpct-prod
ibmcloud is security-group-rule-add $A inbound tcp --port-min 80 --port-max 80 --name web-http-in --vpc vpct-prod
ibmcloud is security-group-rule-add $A inbound tcp --port-min 22 --port-max 22 --remote $MYIP --name web-ssh-in --vpc vpct-prod
ibmcloud is security-group-rule-add $A inbound icmp --icmp-type 8 --icmp-code 0 --remote $MYIP --name web-ping-in --vpc vpct-prod
ibmcloud is security-group-rule-add $A outbound icmp_tcp_udp --name web-all-out --vpc vpct-prod
```

```text
Creating rule for security group vpct-prod-web-sg under account <redacted> as user <redacted>...

ID                     r014-00000038-0000-4000-8000-000000000038
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   443
Max destination port   443
Local                  0.0.0.0/0
Name                   web-https-in
Remote                 0.0.0.0/0
```
<!-- ev: rule-add-first -->

A rule with no `--remote` allows `0.0.0.0/0`. A rule with no `--name` gets a name made of four random words, so every rule here passes one.

## Step 3: Add the app rules

```sh
A=vpct-prod-app-sg
ibmcloud is security-group-rule-add $A inbound tcp --port-min 8080 --port-max 8080 --remote vpct-prod-web-sg --name app-8080-in --vpc vpct-prod
ibmcloud is security-group-rule-add $A inbound tcp --port-min 22 --port-max 22 --remote vpct-prod-web-sg --name app-ssh-in --vpc vpct-prod
ibmcloud is security-group-rule-add $A outbound icmp_tcp_udp --name app-all-out --vpc vpct-prod
```

```text
Creating rule for security group vpct-prod-app-sg under account <redacted> as user <redacted>...

ID                     r014-00000039-0000-4000-8000-000000000039
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   8080
Max destination port   8080
Local                  0.0.0.0/0
Name                   app-8080-in
Remote                 vpct-prod-web-sg
```
<!-- ev: rule-add-remote -->

## Step 4: Check the rules

```sh
ibmcloud is security-group-rules vpct-prod-web-sg --vpc vpct-prod
ibmcloud is security-group-rules vpct-prod-app-sg --vpc vpct-prod
```

```text
Listing rules of security group vpct-prod-web-sg under account <redacted> as user <redacted>...
ID                                          Direction   IP version   Remote             Protocol                    Local       Name
r014-00000038-0000-4000-8000-000000000038   inbound     ipv4         0.0.0.0/0          tcp Ports:Min=443,Max=443   0.0.0.0/0   web-https-in
r014-0000003a-0000-4000-8000-00000000003a   inbound     ipv4         0.0.0.0/0          tcp Ports:Min=80,Max=80     0.0.0.0/0   web-http-in
r014-0000003b-0000-4000-8000-00000000003b   inbound     ipv4         <your-public-ip>/32   tcp Ports:Min=22,Max=22     0.0.0.0/0   web-ssh-in
r014-0000003c-0000-4000-8000-00000000003c   inbound     ipv4         <your-public-ip>/32   icmp Type=8,Code=0          0.0.0.0/0   web-ping-in
r014-0000003d-0000-4000-8000-00000000003d   outbound    ipv4         0.0.0.0/0          icmp_tcp_udp                0.0.0.0/0   web-all-out
Listing rules of security group vpct-prod-app-sg under account <redacted> as user <redacted>...
ID                                          Direction   IP version   Remote             Protocol                      Local       Name
r014-00000039-0000-4000-8000-000000000039   inbound     ipv4         vpct-prod-web-sg   tcp Ports:Min=8080,Max=8080   0.0.0.0/0   app-8080-in
r014-0000003e-0000-4000-8000-00000000003e   inbound     ipv4         vpct-prod-web-sg   tcp Ports:Min=22,Max=22       0.0.0.0/0   app-ssh-in
r014-0000003f-0000-4000-8000-00000000003f   outbound    ipv4         0.0.0.0/0          icmp_tcp_udp                  0.0.0.0/0   app-all-out
```
<!-- ev: rules -->

Check that each rule matches its table row, and that the two app rules show `vpct-prod-web-sg` as the remote.

## Step 5: Tag the security groups

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:2,chapter:23"
for t in web app; do
  CRN=$(ibmcloud is security-group vpct-prod-$t-sg --output json | jq -r .crn)
  ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
done
```

```text
The tags were attached
The tags were attached
```
<!-- ev: tags -->

No server uses the groups yet. Chapter 25 attaches `vpct-prod-web-sg` to the first server's network interface.

## Next steps

To remove what this chapter built, delete the two groups. A group cannot be deleted while a target uses it or another group's rule names it, so delete the app group first, then the web group. Later chapters build on them, so keep them until the series' teardown.

```sh
ibmcloud is security-group-delete vpct-prod-app-sg -f --vpc vpct-prod
ibmcloud is security-group-delete vpct-prod-web-sg -f --vpc vpct-prod
```

```text
Deleting security group vpct-prod-app-sg under account <redacted> as user <redacted>...
OK
Security group vpct-prod-app-sg is deleted.
Deleting security group vpct-prod-web-sg under account <redacted> as user <redacted>...
OK
Security group vpct-prod-web-sg is deleted.
```
<!-- ev: teardown -->

Next is chapter 24, public gateways, which give a subnet outbound access to the internet.

## Where these come from

- [About security groups](https://cloud.ibm.com/docs/vpc?topic=vpc-using-security-groups): defaults, stateful rules, targets, remote security groups, how several groups combine.
- [Setting up a security group for your resource](https://cloud.ibm.com/docs/vpc?topic=vpc-configuring-the-security-group): the CLI commands and the rule syntax.
- [Security groups CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference#security-groups-cli-ref): the options used here.
