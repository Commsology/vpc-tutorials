# Controlling subnet traffic with network ACLs in IBM VPC
<!-- evidence: executed -->
<!-- style: v1 -->

Create network ACLs for the web, app and management subnets of vpct-prod, add rules to each, attach them, and read back what they allow and deny.

This is chapter 22 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 2, Your first VPC. It starts where chapter 21 ends: `vpct-prod` has nine subnets, all attached to the default ACL `vpct-prod-default-acl`.

By the end you can do four things:

- Create a network ACL in a named resource group.
- Add inbound and outbound rules in a chosen order.
- Attach an ACL to a subnet.
- Read an ACL's rules and say which traffic it allows.

![The VPC vpct-prod with three new ACLs. The web ACL admits internet traffic on ports 443 and 80. The app and management ACLs take no traffic that starts on the internet. Each ACL serves the three subnets of its tier.](images/22/network-acls.drawio.svg)

[Download the diagram](images/22/network-acls.drawio.svg) to open and edit it in draw.io.

Bold labels are created in this chapter. Grey labels, the subnets, were built in chapter 21.

1. The web ACL vpct-prod-web-acl.
2. The app ACL vpct-prod-app-acl.
3. The management ACL vpct-prod-mgmt-acl.

## Terms used in this tutorial

- **Network ACL**: access control list. A set of ordered allow and deny rules applied to all traffic entering and leaving a subnet.
- **Rule priority**: the position of a rule in the list. IBM evaluates higher-priority rules first, and they override lower ones.
- **Stateless**: a rule applies to one direction of one packet. Replies need their own rules.
- **Implicit deny**: traffic that matches no rule is dropped.

## Before you begin

- Chapter 21 done: `vpct-prod` has the subnets `vpct-prod-web-z1` to `vpct-prod-mgmt-z3`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What the three ACLs allow

An ACL controls traffic to and from subnets, not servers. Every subnet has exactly one ACL, and one ACL can serve many subnets. This chapter makes one ACL per tier (web, app and management), so each ACL serves three subnets, one per zone.

The web ACL, `vpct-prod-web-acl`, applies to the three web subnets:

| Direction | Action | Protocol | Source | Destination | Port | Name |
|---|---|---|---|---|---|---|
| Inbound | Allow | icmp_tcp_udp | 10.20.0.0/16 | 0.0.0.0/0 | any | `allow-vpc-in` |
| Inbound | Allow | TCP | 0.0.0.0/0 | 10.20.0.0/16 | destination 443 | `allow-https-in` |
| Inbound | Allow | TCP | 0.0.0.0/0 | 10.20.0.0/16 | destination 80 | `allow-http-in` |
| Inbound | Allow | TCP | your address | 10.20.0.0/16 | destination 22 | `allow-ssh-in` |
| Inbound | Allow | TCP | 0.0.0.0/0 | 10.20.0.0/16 | source 80 or 443 | `allow-web-replies-in` |
| Inbound | Allow | UDP | 161.26.0.0/24 | 10.20.0.0/16 | source 53 | `allow-dns-replies-in` |
| Inbound | Deny | any | 0.0.0.0/0 | 0.0.0.0/0 | any | `deny-all-in` |
| Outbound | Allow | icmp_tcp_udp | 0.0.0.0/0 | 10.20.0.0/16 | any | `allow-vpc-out` |
| Outbound | Allow | TCP | 10.20.0.0/16 | 0.0.0.0/0 | destination 80 or 443 | `allow-web-out` |
| Outbound | Allow | TCP | 10.20.0.0/16 | 0.0.0.0/0 | source 80 or 443 | `allow-replies-out` |
| Outbound | Allow | TCP | 10.20.0.0/16 | your address | source 22 | `allow-replies-out-22` |
| Outbound | Allow | UDP | 10.20.0.0/16 | 161.26.0.0/24 | destination 53 | `allow-dns-out` |
| Outbound | Deny | any | 0.0.0.0/0 | 0.0.0.0/0 | any | `deny-all-out` |

The app ACL, `vpct-prod-app-acl`, applies to the three app subnets. It takes no traffic that starts on the internet:

| Direction | Action | Protocol | Source | Destination | Port | Name |
|---|---|---|---|---|---|---|
| Inbound | Allow | icmp_tcp_udp | 10.20.0.0/16 | 10.20.0.0/16 | any | `allow-vpc-in` |
| Inbound | Allow | TCP | 0.0.0.0/0 | 10.20.0.0/16 | source 80 or 443 | `allow-web-replies-in` |
| Inbound | Allow | UDP | 161.26.0.0/24 | 10.20.0.0/16 | source 53 | `allow-dns-replies-in` |
| Inbound | Deny | any | 0.0.0.0/0 | 0.0.0.0/0 | any | `deny-all-in` |
| Outbound | Allow | icmp_tcp_udp | 10.20.0.0/16 | 10.20.0.0/16 | any | `allow-vpc-out` |
| Outbound | Allow | TCP | 10.20.0.0/16 | 0.0.0.0/0 | destination 80 or 443 | `allow-web-out` |
| Outbound | Allow | UDP | 10.20.0.0/16 | 161.26.0.0/24 | destination 53 | `allow-dns-out` |
| Outbound | Deny | any | 0.0.0.0/0 | 0.0.0.0/0 | any | `deny-all-out` |

The management ACL, `vpct-prod-mgmt-acl`, applies to the three management subnets, where the bastion of chapter 27 runs. It allows SSH from your address only, and traffic inside the VPC:

| Direction | Action | Protocol | Source | Destination | Port | Name |
|---|---|---|---|---|---|---|
| Inbound | Allow | TCP | your address | 10.20.0.0/16 | destination 22 | `allow-ssh-in` |
| Inbound | Allow | icmp_tcp_udp | 10.20.0.0/16 | 10.20.0.0/16 | any | `allow-vpc-in` |
| Inbound | Allow | UDP | 161.26.0.0/24 | 10.20.0.0/16 | source 53 | `allow-dns-replies-in` |
| Inbound | Deny | any | 0.0.0.0/0 | 0.0.0.0/0 | any | `deny-all-in` |
| Outbound | Allow | icmp_tcp_udp | 10.20.0.0/16 | 10.20.0.0/16 | any | `allow-vpc-out` |
| Outbound | Allow | TCP | 10.20.0.0/16 | your address | source 22 | `allow-ssh-replies-out` |
| Outbound | Allow | UDP | 10.20.0.0/16 | 161.26.0.0/24 | destination 53 | `allow-dns-out` |
| Outbound | Deny | any | 0.0.0.0/0 | 0.0.0.0/0 | any | `deny-all-out` |

SSH is never open to `0.0.0.0/0`. Both SSH rules, and the reply rule that matches each, name your own public address as a `/32`. Anyone else's SSH packets are dropped by the ACL before they reach a server. If your address changes, replace the rules. The commands in Step 2 read your address into `MYIP` first.

Rules run in the order of the tables, top to bottom, so the deny rule comes last in each direction. A table row that names two or three ports is one rule per port, named with the port as a suffix, such as `allow-web-out-443`. The two DNS rules let a server ask IBM's resolvers, `161.26.0.10` and `161.26.0.11`, for names. Without them a server cannot look up any name, even when its web traffic is allowed. An ACL is stateless: the web ACL needs the reply rules because a reply is a separate packet that the ACL checks on its own.

## Other options

How to start a new ACL:

| Option | When to pick it | Notes |
|---|---|---|
| A new ACL with no rules (this chapter) | You write every rule | Traffic that matches no rule is denied |
| `--source-acl` | You want a copy of an existing ACL, such as the default | The copy includes the default's allow-all rules, which you must insert rules before |
| `--rules` | You have the whole rule set in a JSON file | Keeps the rule set in one file |

**IBM's ACL page uses old option names.** IBM's [About network ACLs](https://cloud.ibm.com/docs/vpc?topic=vpc-using-acls) page shows `--source-acl-id`, `--network-acl-id` and `--ipv4_cidr_block`. The CLI uses `--source-acl`, `--acl` and `--ipv4-cidr-block`. The CLI still takes `--before-rule-id` and prints a deprecation notice, but `network-acl-create --source-acl-id` prints the same notice and then fails with `No resource found with ID or name:`, as if the value were empty. The page also shows the rule name first in `network-acl-rule-add`, where its own syntax line and the CLI put the ACL first. Its second table labels two deny rows "Allow" and gives `10.0.20.0/24` for `10.10.20.0/24`. The protocol `all`, which the page uses, is deprecated too: the CLI prints a notice and stores `icmp_tcp_udp` for an allow rule and `any` for a deny rule. This chapter uses those two names. Follow this chapter's commands.

## Step 1: Create the ACLs

```sh
for t in web app mgmt; do
  ibmcloud is network-acl-create vpct-prod-$t-acl vpct-prod --resource-group-name vpct-lab
done
```

```text
Creating network ACL vpct-prod-web-acl in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000010-0000-4000-8000-000000000010
Name             vpct-prod-web-acl
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::network-acl:r014-00000010-0000-4000-8000-000000000010
Created          2026-11-02T12:43:02+00:00
VPC              ID                                          Name
                 r014-00000011-0000-4000-8000-000000000011   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: acl-create -->

Check the new ACLs have no rules:

```sh
ibmcloud is network-acl-rules vpct-prod-web-acl --vpc vpct-prod
```

```text
Listing rules of network ACL vpct-prod-web-acl under account <redacted> as user <redacted>...
No rules were found.
```
<!-- ev: acl-rules-empty -->

## Step 2: Add the web ACL rules

Read your public address first. Every SSH rule in this chapter uses it:

```sh
MYIP=$(curl -s https://api.ipify.org)/32
```

The arguments are the ACL, the action, the direction, the protocol, the source and the destination. Each new rule goes after the rules already in the ACL.

```sh
A=vpct-prod-web-acl
V=10.20.0.0/16
ibmcloud is network-acl-rule-add $A allow inbound icmp_tcp_udp $V 0.0.0.0/0 --name allow-vpc-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow inbound tcp 0.0.0.0/0 $V --destination-port-min 443 --destination-port-max 443 --name allow-https-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow inbound tcp 0.0.0.0/0 $V --destination-port-min 80 --destination-port-max 80 --name allow-http-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow inbound tcp $MYIP $V --destination-port-min 22 --destination-port-max 22 --name allow-ssh-in --vpc vpct-prod
for p in 80 443; do
  ibmcloud is network-acl-rule-add $A allow inbound tcp 0.0.0.0/0 $V --source-port-min $p --source-port-max $p --name allow-web-replies-in-$p --vpc vpct-prod
done
ibmcloud is network-acl-rule-add $A allow inbound udp 161.26.0.0/24 $V --source-port-min 53 --source-port-max 53 --name allow-dns-replies-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A deny inbound any 0.0.0.0/0 0.0.0.0/0 --name deny-all-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow outbound icmp_tcp_udp 0.0.0.0/0 $V --name allow-vpc-out --vpc vpct-prod
for p in 80 443; do
  ibmcloud is network-acl-rule-add $A allow outbound tcp $V 0.0.0.0/0 --destination-port-min $p --destination-port-max $p --name allow-web-out-$p --vpc vpct-prod
done
for p in 80 443; do
  ibmcloud is network-acl-rule-add $A allow outbound tcp $V 0.0.0.0/0 --source-port-min $p --source-port-max $p --name allow-replies-out-$p --vpc vpct-prod
done
ibmcloud is network-acl-rule-add $A allow outbound tcp $V $MYIP --source-port-min 22 --source-port-max 22 --name allow-replies-out-22 --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow outbound udp $V 161.26.0.0/24 --destination-port-min 53 --destination-port-max 53 --name allow-dns-out --vpc vpct-prod
ibmcloud is network-acl-rule-add $A deny outbound any 0.0.0.0/0 0.0.0.0/0 --name deny-all-out --vpc vpct-prod
```

```text
Adding rule for network ACL r014-00000010-0000-4000-8000-000000000010 under account <redacted> as user <redacted>...

ID            00000012-0000-4000-8000-000000000012
Name          allow-vpc-in
Direction     inbound
Action        allow
IP version    ipv4
Source        10.20.0.0/16
Destination   0.0.0.0/0
Protocol      icmp_tcp_udp
Created       2026-11-02T12:43:15+00:00
```
<!-- ev: rule-add-first -->

## Step 3: Add the app ACL rules

```sh
A=vpct-prod-app-acl
V=10.20.0.0/16
ibmcloud is network-acl-rule-add $A allow inbound icmp_tcp_udp $V $V --name allow-vpc-in --vpc vpct-prod
for p in 80 443; do
  ibmcloud is network-acl-rule-add $A allow inbound tcp 0.0.0.0/0 $V --source-port-min $p --source-port-max $p --name allow-web-replies-in-$p --vpc vpct-prod
done
ibmcloud is network-acl-rule-add $A allow inbound udp 161.26.0.0/24 $V --source-port-min 53 --source-port-max 53 --name allow-dns-replies-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A deny inbound any 0.0.0.0/0 0.0.0.0/0 --name deny-all-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow outbound icmp_tcp_udp $V $V --name allow-vpc-out --vpc vpct-prod
for p in 80 443; do
  ibmcloud is network-acl-rule-add $A allow outbound tcp $V 0.0.0.0/0 --destination-port-min $p --destination-port-max $p --name allow-web-out-$p --vpc vpct-prod
done
ibmcloud is network-acl-rule-add $A allow outbound udp $V 161.26.0.0/24 --destination-port-min 53 --destination-port-max 53 --name allow-dns-out --vpc vpct-prod
ibmcloud is network-acl-rule-add $A deny outbound any 0.0.0.0/0 0.0.0.0/0 --name deny-all-out --vpc vpct-prod
```

## Step 4: Add the management ACL rules

```sh
A=vpct-prod-mgmt-acl
V=10.20.0.0/16
ibmcloud is network-acl-rule-add $A allow inbound tcp $MYIP $V --destination-port-min 22 --destination-port-max 22 --name allow-ssh-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow inbound icmp_tcp_udp $V $V --name allow-vpc-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow inbound udp 161.26.0.0/24 $V --source-port-min 53 --source-port-max 53 --name allow-dns-replies-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A deny inbound any 0.0.0.0/0 0.0.0.0/0 --name deny-all-in --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow outbound icmp_tcp_udp $V $V --name allow-vpc-out --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow outbound tcp $V $MYIP --source-port-min 22 --source-port-max 22 --name allow-ssh-replies-out --vpc vpct-prod
ibmcloud is network-acl-rule-add $A allow outbound udp $V 161.26.0.0/24 --destination-port-min 53 --destination-port-max 53 --name allow-dns-out --vpc vpct-prod
ibmcloud is network-acl-rule-add $A deny outbound any 0.0.0.0/0 0.0.0.0/0 --name deny-all-out --vpc vpct-prod
```

## Step 5: Check the rule order

```sh
ibmcloud is network-acl-rules vpct-prod-web-acl --vpc vpct-prod
ibmcloud is network-acl-rules vpct-prod-app-acl --vpc vpct-prod
ibmcloud is network-acl-rules vpct-prod-mgmt-acl --vpc vpct-prod
```

```text
Listing rules of network ACL vpct-prod-web-acl under account <redacted> as user <redacted>...

inbound
ID                                     Name                       Action   IP version   Protocol                             Source              Destination    Created
00000012-0000-4000-8000-000000000012   allow-vpc-in               allow    ipv4         icmp_tcp_udp                         10.20.0.0/16        0.0.0.0/0      2026-11-02T12:43:15+00:00
00000013-0000-4000-8000-000000000013   allow-https-in             allow    ipv4         tcp                                  0.0.0.0/0           10.20.0.0/16   2026-11-02T12:43:17+00:00
                                                                                        Source ports: Min=1,Max=65535
                                                                                        Destination ports: Min=443,Max=443
00000014-0000-4000-8000-000000000014   allow-http-in              allow    ipv4         tcp                                  0.0.0.0/0           10.20.0.0/16   2026-11-02T12:43:19+00:00
                                                                                        Source ports: Min=1,Max=65535
                                                                                        Destination ports: Min=80,Max=80
00000015-0000-4000-8000-000000000015   allow-ssh-in               allow    ipv4         tcp                                  <your-address>/32   10.20.0.0/16   2026-11-02T12:43:21+00:00
                                                                                        Source ports: Min=1,Max=65535
                                                                                        Destination ports: Min=22,Max=22
00000016-0000-4000-8000-000000000016   allow-web-replies-in-80    allow    ipv4         tcp                                  0.0.0.0/0           10.20.0.0/16   2026-11-02T12:43:23+00:00
                                                                                        Source ports: Min=80,Max=80
                                                                                        Destination ports: Min=1,Max=65535
00000017-0000-4000-8000-000000000017   allow-web-replies-in-443   allow    ipv4         tcp                                  0.0.0.0/0           10.20.0.0/16   2026-11-02T12:43:25+00:00
                                                                                        Source ports: Min=443,Max=443
                                                                                        Destination ports: Min=1,Max=65535
00000018-0000-4000-8000-000000000018   allow-dns-replies-in       allow    ipv4         udp                                  161.26.0.0/24       10.20.0.0/16   2026-11-02T12:43:27+00:00
                                                                                        Source ports: Min=53,Max=53
                                                                                        Destination ports: Min=1,Max=65535
00000019-0000-4000-8000-000000000019   deny-all-in                deny     ipv4         any                                  0.0.0.0/0           0.0.0.0/0      2026-11-02T12:43:29+00:00

outbound
ID                                     Name                    Action   IP version   Protocol                             Source         Destination         Created
0000001a-0000-4000-8000-00000000001a   allow-vpc-out           allow    ipv4         icmp_tcp_udp                         0.0.0.0/0      10.20.0.0/16        2026-11-02T12:43:31+00:00
0000001b-0000-4000-8000-00000000001b   allow-web-out-80        allow    ipv4         tcp                                  10.20.0.0/16   0.0.0.0/0           2026-11-02T12:43:33+00:00
                                                                                     Source ports: Min=1,Max=65535
                                                                                     Destination ports: Min=80,Max=80
0000001c-0000-4000-8000-00000000001c   allow-web-out-443       allow    ipv4         tcp                                  10.20.0.0/16   0.0.0.0/0           2026-11-02T12:43:35+00:00
                                                                                     Source ports: Min=1,Max=65535
                                                                                     Destination ports: Min=443,Max=443
0000001d-0000-4000-8000-00000000001d   allow-replies-out-80    allow    ipv4         tcp                                  10.20.0.0/16   0.0.0.0/0           2026-11-02T12:43:38+00:00
                                                                                     Source ports: Min=80,Max=80
                                                                                     Destination ports: Min=1,Max=65535
0000001e-0000-4000-8000-00000000001e   allow-replies-out-443   allow    ipv4         tcp                                  10.20.0.0/16   0.0.0.0/0           2026-11-02T12:43:40+00:00
                                                                                     Source ports: Min=443,Max=443
                                                                                     Destination ports: Min=1,Max=65535
0000001f-0000-4000-8000-00000000001f   allow-replies-out-22    allow    ipv4         tcp                                  10.20.0.0/16   <your-address>/32   2026-11-02T12:43:42+00:00
                                                                                     Source ports: Min=22,Max=22
                                                                                     Destination ports: Min=1,Max=65535
00000020-0000-4000-8000-000000000020   allow-dns-out           allow    ipv4         udp                                  10.20.0.0/16   161.26.0.0/24       2026-11-02T12:43:44+00:00
                                                                                     Source ports: Min=1,Max=65535
                                                                                     Destination ports: Min=53,Max=53
00000021-0000-4000-8000-000000000021   deny-all-out            deny     ipv4         any                                  0.0.0.0/0      0.0.0.0/0           2026-11-02T12:43:46+00:00
Listing rules of network ACL vpct-prod-app-acl under account <redacted> as user <redacted>...

inbound
ID                                     Name                       Action   IP version   Protocol                             Source          Destination    Created
00000022-0000-4000-8000-000000000022   allow-vpc-in               allow    ipv4         icmp_tcp_udp                         10.20.0.0/16    10.20.0.0/16   2026-11-02T12:43:48+00:00
00000023-0000-4000-8000-000000000023   allow-web-replies-in-80    allow    ipv4         tcp                                  0.0.0.0/0       10.20.0.0/16   2026-11-02T12:43:49+00:00
                                                                                        Source ports: Min=80,Max=80
                                                                                        Destination ports: Min=1,Max=65535
00000024-0000-4000-8000-000000000024   allow-web-replies-in-443   allow    ipv4         tcp                                  0.0.0.0/0       10.20.0.0/16   2026-11-02T12:43:52+00:00
                                                                                        Source ports: Min=443,Max=443
                                                                                        Destination ports: Min=1,Max=65535
00000025-0000-4000-8000-000000000025   allow-dns-replies-in       allow    ipv4         udp                                  161.26.0.0/24   10.20.0.0/16   2026-11-02T12:43:53+00:00
                                                                                        Source ports: Min=53,Max=53
                                                                                        Destination ports: Min=1,Max=65535
00000026-0000-4000-8000-000000000026   deny-all-in                deny     ipv4         any                                  0.0.0.0/0       0.0.0.0/0      2026-11-02T12:43:55+00:00

outbound
ID                                     Name                Action   IP version   Protocol                             Source         Destination     Created
00000027-0000-4000-8000-000000000027   allow-vpc-out       allow    ipv4         icmp_tcp_udp                         10.20.0.0/16   10.20.0.0/16    2026-11-02T12:43:58+00:00
00000028-0000-4000-8000-000000000028   allow-web-out-80    allow    ipv4         tcp                                  10.20.0.0/16   0.0.0.0/0       2026-11-02T12:44:00+00:00
                                                                                 Source ports: Min=1,Max=65535
                                                                                 Destination ports: Min=80,Max=80
00000029-0000-4000-8000-000000000029   allow-web-out-443   allow    ipv4         tcp                                  10.20.0.0/16   0.0.0.0/0       2026-11-02T12:44:02+00:00
                                                                                 Source ports: Min=1,Max=65535
                                                                                 Destination ports: Min=443,Max=443
0000002a-0000-4000-8000-00000000002a   allow-dns-out       allow    ipv4         udp                                  10.20.0.0/16   161.26.0.0/24   2026-11-02T12:44:04+00:00
                                                                                 Source ports: Min=1,Max=65535
                                                                                 Destination ports: Min=53,Max=53
0000002b-0000-4000-8000-00000000002b   deny-all-out        deny     ipv4         any                                  0.0.0.0/0      0.0.0.0/0       2026-11-02T12:44:06+00:00
Listing rules of network ACL vpct-prod-mgmt-acl under account <redacted> as user <redacted>...

inbound
ID                                     Name                   Action   IP version   Protocol                             Source              Destination    Created
0000002c-0000-4000-8000-00000000002c   allow-ssh-in           allow    ipv4         tcp                                  <your-address>/32   10.20.0.0/16   2026-11-02T12:44:08+00:00
                                                                                    Source ports: Min=1,Max=65535
                                                                                    Destination ports: Min=22,Max=22
0000002d-0000-4000-8000-00000000002d   allow-vpc-in           allow    ipv4         icmp_tcp_udp                         10.20.0.0/16        10.20.0.0/16   2026-11-02T12:44:10+00:00
0000002e-0000-4000-8000-00000000002e   allow-dns-replies-in   allow    ipv4         udp                                  161.26.0.0/24       10.20.0.0/16   2026-11-02T12:44:12+00:00
                                                                                    Source ports: Min=53,Max=53
                                                                                    Destination ports: Min=1,Max=65535
0000002f-0000-4000-8000-00000000002f   deny-all-in            deny     ipv4         any                                  0.0.0.0/0           0.0.0.0/0      2026-11-02T12:44:14+00:00

outbound
ID                                     Name                    Action   IP version   Protocol                             Source         Destination         Created
00000030-0000-4000-8000-000000000030   allow-vpc-out           allow    ipv4         icmp_tcp_udp                         10.20.0.0/16   10.20.0.0/16        2026-11-02T12:44:16+00:00
00000031-0000-4000-8000-000000000031   allow-ssh-replies-out   allow    ipv4         tcp                                  10.20.0.0/16   <your-address>/32   2026-11-02T12:44:18+00:00
                                                                                     Source ports: Min=22,Max=22
                                                                                     Destination ports: Min=1,Max=65535
00000032-0000-4000-8000-000000000032   allow-dns-out           allow    ipv4         udp                                  10.20.0.0/16   161.26.0.0/24       2026-11-02T12:44:20+00:00
                                                                                     Source ports: Min=1,Max=65535
                                                                                     Destination ports: Min=53,Max=53
00000033-0000-4000-8000-000000000033   deny-all-out            deny     ipv4         any                                  0.0.0.0/0      0.0.0.0/0           2026-11-02T12:44:22+00:00
```
<!-- ev: rules -->

Check that each direction lists its rules in the order of the tables, with the deny rule last.

## Step 6: Attach the ACLs to the subnets

```sh
for z in 1 2 3; do
  ibmcloud is subnet-update vpct-prod-web-z$z --acl vpct-prod-web-acl --vpc vpct-prod
  ibmcloud is subnet-update vpct-prod-app-z$z --acl vpct-prod-app-acl --vpc vpct-prod
  ibmcloud is subnet-update vpct-prod-mgmt-z$z --acl vpct-prod-mgmt-acl --vpc vpct-prod
done
```

```text
Updating subnet vpct-prod-web-z1 under account <redacted> as user <redacted>...

ID                  0757-00000034-0000-4000-8000-000000000034
Name                vpct-prod-web-z1
CRN                 crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000034-0000-4000-8000-000000000034
Status              pending
IPv4 CIDR           10.20.0.0/24
Address available   251
Address total       256
Zone                us-east-1
Created             2026-11-02T12:41:56+00:00
ACL                 ID                                          Name
                    r014-00000010-0000-4000-8000-000000000010   vpct-prod-web-acl

Routing table       ID                                          Name
                    r014-00000035-0000-4000-8000-000000000035   vpct-prod-default-rt

Public Gateway      -
VPC                 ID                                          Name
                    r014-00000011-0000-4000-8000-000000000011   vpct-prod

Resource group      ID                                 Name
                    0123456789abcdef0123456789abcdef   vpct-lab
```
<!-- ev: subnet-update -->

## Step 7: Tag the ACLs

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:2,chapter:22"
for t in web app mgmt; do
  CRN=$(ibmcloud is network-acl vpct-prod-$t-acl --output json | jq -r .crn)
  ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
done
```

```text
The tags were attached
The tags were attached
The tags were attached
```
<!-- ev: tags -->

## Step 8: Check the attachment

```sh
ibmcloud is subnets --vpc vpct-prod --output json | \
  jq -r '.[] | [.name, .zone.name, .network_acl.name] | @tsv' | sort
```

```text
vpct-prod-app-z1	us-east-1	vpct-prod-app-acl
vpct-prod-app-z2	us-east-2	vpct-prod-app-acl
vpct-prod-app-z3	us-east-3	vpct-prod-app-acl
vpct-prod-mgmt-z1	us-east-1	vpct-prod-mgmt-acl
vpct-prod-mgmt-z2	us-east-2	vpct-prod-mgmt-acl
vpct-prod-mgmt-z3	us-east-3	vpct-prod-mgmt-acl
vpct-prod-web-z1	us-east-1	vpct-prod-web-acl
vpct-prod-web-z2	us-east-2	vpct-prod-web-acl
vpct-prod-web-z3	us-east-3	vpct-prod-web-acl
```
<!-- ev: subnets -->

The three web subnets show `vpct-prod-web-acl`, the three app subnets `vpct-prod-app-acl` and the three management subnets `vpct-prod-mgmt-acl`.

An ACL decides on traffic only when something sends it. The first server arrives in chapter 25, where you reach it on ports 22 and 80, which the web ACL allows, and on a port it does not allow, which the web ACL drops.

## Next steps

To remove what this chapter built, put the subnets back on the default ACL, then delete the three ACLs. Later chapters build on them, so keep them until the series' teardown.

```sh
for z in 1 2 3; do
  ibmcloud is subnet-update vpct-prod-web-z$z --acl vpct-prod-default-acl --vpc vpct-prod
  ibmcloud is subnet-update vpct-prod-app-z$z --acl vpct-prod-default-acl --vpc vpct-prod
  ibmcloud is subnet-update vpct-prod-mgmt-z$z --acl vpct-prod-default-acl --vpc vpct-prod
done
ibmcloud is network-acl-delete vpct-prod-web-acl -f --vpc vpct-prod
ibmcloud is network-acl-delete vpct-prod-app-acl -f --vpc vpct-prod
ibmcloud is network-acl-delete vpct-prod-mgmt-acl -f --vpc vpct-prod
```

```text
Updating subnet vpct-prod-web-z1 under account <redacted> as user <redacted>...

ID                  0757-00000034-0000-4000-8000-000000000034
Name                vpct-prod-web-z1
CRN                 crn:v1:bluemix:public:is:us-east-1:a/<redacted>::subnet:0757-00000034-0000-4000-8000-000000000034
Status              pending
IPv4 CIDR           10.20.0.0/24
Address available   251
Address total       256
Zone                us-east-1
Created             2026-11-02T12:41:56+00:00
ACL                 ID                                          Name
                    r014-00000036-0000-4000-8000-000000000036   vpct-prod-default-acl

Routing table       ID                                          Name
                    r014-00000035-0000-4000-8000-000000000035   vpct-prod-default-rt

Public Gateway      -
VPC                 ID                                          Name
                    r014-00000011-0000-4000-8000-000000000011   vpct-prod

Resource group      ID                                 Name
                    0123456789abcdef0123456789abcdef   vpct-lab
...
Deleting network ACL vpct-prod-web-acl under account <redacted> as user <redacted>...
OK
Network ACL vpct-prod-web-acl is deleted.
Deleting network ACL vpct-prod-app-acl under account <redacted> as user <redacted>...
OK
Network ACL vpct-prod-app-acl is deleted.
Deleting network ACL vpct-prod-mgmt-acl under account <redacted> as user <redacted>...
OK
Network ACL vpct-prod-mgmt-acl is deleted.
```
<!-- ev: teardown -->

Next is chapter 23, security groups, which control traffic at the server instead of the subnet.

## Where these come from

- [About network ACLs](https://cloud.ibm.com/docs/vpc?topic=vpc-using-acls): ACL behaviour, rule order, the default ACL, attaching an ACL to a subnet, `network-acl-rule-add` syntax.
- [Network ACL CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference#network-acls): the commands and options used here.
- [Network ACL quotas](https://cloud.ibm.com/docs/vpc?topic=vpc-quotas#acl-quotas): the limits on rules.
