# Sending traffic between spokes through the hub firewall
<!-- evidence: executed -->
<!-- style: v1 -->

Route prod-to-dev traffic through the hub FortiGate, allow it with a logged policy, then block it with a firewall rule and read the log.

This is chapter 86 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It starts after chapter 85. Until now prod reaches dev directly across the Transit Gateway. This chapter sends that traffic to the firewall first.

By the end you can do six things:

- Add a spoke route in each VPC whose next hop is the firewall.
- Add the firewall's own routes for the spoke ranges.
- Create a firewall policy that allows and logs prod to dev.
- Show the traffic in the firewall's log.
- Change the policy to deny, and show the connection fail.
- Say why the return path matters.

![A connection from the prod server to the dev server goes through the Transit Gateway to the FortiGate in the hub VPC and back. New routes in prod, dev and the hub send it there, and the firewall has routes and a policy for it.](images/86/spoke-to-spoke-firewall.drawio.svg)

[Download the diagram](images/86/spoke-to-spoke-firewall.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate at the end of this chapter. The VPCs, the Transit Gateway and the firewall were built in earlier chapters; bold labels are created here.

1. The route `vpct-prod-to-dev-via-fgt-rt` in `vpct-prod-default-rt` sends `10.30.0.0/16` to port2 of the firewall, `10.10.1.4`.
2. The route `vpct-dev-to-prod-via-fgt-rt` in `vpct-dev-default-rt` sends `10.20.0.0/16` to the same port2.
3. The hub routes `vpct-hub-tgw-prod-to-fgt-rt` and `vpct-hub-tgw-dev-to-fgt-rt` in `vpct-hub-tgw-ingress-rt` send `10.20.0.0/16` and `10.30.0.0/16` to port2.
4. The firewall gets static routes for both spoke ranges through port2.
5. The firewall policy `prod-to-dev` allows and logs the traffic, then denies it in step 5.

## Terms used in this tutorial

- **Spoke route**: a route in a spoke VPC that sends traffic for another spoke to the firewall.
- **Hub ingress route**: a route in the hub's Transit Gateway ingress table that sends the traffic to the firewall's port2.
- **Firewall policy**: a rule on the FortiGate that matches traffic by interface, address and service, and allows or denies it.
- **Hairpin**: traffic that enters and leaves the firewall by the same interface, port2.

## Before you begin

- Chapter 85 done: the firewall (`vpct-hub-fgt-licensed-fortigate-<suffix>`) with spoofing on, security group rules for the spokes, and the hub ingress table `vpct-hub-tgw-ingress-rt`.
- Chapter 73 done: prod and dev on the Transit Gateway, and the hub attached to it as a fourth connection (`vpct-tgw-hub`).
- Access to the firewall: SSH as `admin` on its floating IP with the SSH key you gave the tile. No password was needed.
- A prod server and a dev server you can log in to. The test runs from the prod server; the dev server needs a public address of its own, or another way in, to look at its side (step 4).
- Two network ACL rules on the prod app subnet: all traffic out to `10.10.0.0/16` and the replies in, named `allow-hub-out` and `allow-hub-in`. The subnet's ACL from earlier chapters allows nothing to the hub.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Where |
|---|---|
| Route to `10.30.0.0/16`, next hop the firewall's port2 | `vpct-prod-default-rt` |
| Route to `10.20.0.0/16`, next hop the firewall's port2 | `vpct-dev-default-rt` |
| Hub route to `10.20.0.0/16` and `10.30.0.0/16`, next hop port2 | `vpct-hub-tgw-ingress-rt` |
| Policy `prod-to-dev` | the FortiGate |

## What IBM says about this pattern

IBM's transit VPC pattern, as the research note read it:

- East-west traffic is inspected by a Transit Gateway ingress route in the hub that points at the firewall's port2, and a spoke egress route that points into the transit VPC.
- "Without the TGW ingress route, communication works until a firewall failover occurs."
- The spoke route's next hop is "an IP of the transit VPC". The page does not say which address. The chapter uses the firewall's port2 address.

## Other options

How to inspect traffic between spokes:

| Option | When to pick it | Notes |
|---|---|---|
| Firewall in the hub (this chapter) | Rules, logs, one place | Needs routes in three VPCs |
| Security groups and ACLs | Port-level rules | No central log |
| A prefix filter on the gateway | Hide a spoke | Hides it from every connection (chapter 74) |

## Step 1: Send spoke traffic to the firewall

```sh
FGT=10.10.1.4
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop $FGT --name vpct-prod-to-dev-via-fgt-rt
ibmcloud is vpc-routing-table-route-create vpct-dev vpct-dev-default-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop $FGT --name vpct-dev-to-prod-via-fgt-rt
ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop $FGT --name vpct-hub-tgw-prod-to-fgt-rt
ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop $FGT --name vpct-hub-tgw-dev-to-fgt-rt
```

```text
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-default-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop $FGT --name vpct-prod-to-dev-via-fgt-rt
Name          vpct-prod-to-dev-via-fgt-rt
Status        stable
Destination   10.30.0.0/16
Next hop      10.10.1.4
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-dev vpct-dev-default-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop $FGT --name vpct-dev-to-prod-via-fgt-rt
Name          vpct-dev-to-prod-via-fgt-rt
Status        stable
Destination   10.20.0.0/16
Next hop      10.10.1.4
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.20.0.0/16 --action deliver --next-hop $FGT --name vpct-hub-tgw-prod-to-fgt-rt
Name          vpct-hub-tgw-prod-to-fgt-rt
Status        stable
Destination   10.20.0.0/16
Next hop      10.10.1.4
Zone          us-east-1
$ ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-tgw-ingress-rt --zone us-east-1 --destination 10.30.0.0/16 --action deliver --next-hop $FGT --name vpct-hub-tgw-dev-to-fgt-rt
Name          vpct-hub-tgw-dev-to-fgt-rt
Status        stable
Destination   10.30.0.0/16
Next hop      10.10.1.4
Zone          us-east-1
```
<!-- ev: s1 -->

The API accepts a next hop in another VPC (`10.10.1.4`, in the hub) and the routes are `stable`. The hub's route to `10.0.0.0/8` from chapter 85 already matches; the two hub routes here are narrower. Before the firewall has routes and a policy, a connection from prod to dev times out.

## Step 2: Give the firewall its routes

On the FortiGate, the spoke ranges are reached back through port2 and its subnet's gateway. In the FortiOS command line, over SSH on the floating IP:

```fortios
config router static
    edit 10
        set dst 10.20.0.0 255.255.0.0
        set gateway 10.10.1.1
        set device port2
    next
    edit 11
        set dst 10.30.0.0 255.255.0.0
        set gateway 10.10.1.1
        set device port2
    next
end
```

```text
$ ssh admin@<firewall-floating-ip> < routes.cfg   (the two static routes in step 2)
show router static
FGT-IBM # config router static
    edit 10
        set dst 10.20.0.0 255.255.0.0
        set gateway 10.10.1.1
        set device "port2"
    next
    edit 11
        set dst 10.30.0.0 255.255.0.0
        set gateway 10.10.1.1
        set device "port2"
    next
end
$ get router info routing-table all
S*      0.0.0.0/0 [5/0] via 10.10.0.1, port1, 00:09:16, [1/0]
C       10.10.0.0/24 is directly connected, port1, 00:09:18
C       10.10.1.0/24 is directly connected, port2, 00:09:18
S       10.20.0.0/16 [10/0] via 10.10.1.1, port2, 00:06:31, [1/0]
S       10.30.0.0/16 [10/0] via 10.10.1.1, port2, 00:06:31, [1/0]
```
<!-- ev: s2 -->

Port2 takes its address by DHCP. The gateway `10.10.1.1` is the first address of the private subnet and the VPC's router; the firewall's table shows port2 as directly connected on `10.10.1.0/24`. Send the commands as a file over SSH (`ssh admin@<floating-ip> < routes.cfg`). The commands are Fortinet's; no Fortinet page was read.

## Step 3: Allow and log prod to dev

```fortios
config firewall policy
    edit 1
        set name "prod-to-dev"
        set srcintf "port2"
        set dstintf "port2"
        set srcaddr "all"
        set dstaddr "all"
        set action accept
        set schedule "always"
        set service "ALL"
        set logtraffic all
    next
end
```

```text
$ show firewall policy
FGT-IBM # config firewall policy
    edit 1
        set name "prod-to-dev"
        set srcintf "port2"
        set dstintf "port2"
        set srcaddr "all"
        set dstaddr "all"
        set schedule "always"
        set service "ALL"
        set logtraffic all
    next
end
```
<!-- ev: s3 -->

The policy used `all` for both addresses, and it worked. The same policy serves both directions because both interfaces are port2. The firewall does not take an address object here.

## Step 4: Show the traffic

From a prod server, connect to the dev server, and read the firewall's log:

```sh
APP1=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
DEV=$(ibmcloud is instance vpct-dev-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
ssh -J ubuntu@$BASTION ubuntu@$APP1 "nc -zv -w 3 $DEV 22"
```

```fortios
execute log filter category 0
execute log display
```

```text
$ ssh ubuntu@<prod-server> "nc -zv -w 6 <dev-server> 22"
Connection to 10.30.0.5 22 port [tcp/ssh] succeeded!
$ execute log filter category 0 ; execute log display   (lines for policy 1)
2026-10-31 13:10:16 srcip=10.20.1.31 dstip=10.30.0.5 dstport=22 action=client-rst policyid=1
2026-10-31 13:10:08 srcip=10.20.1.31 dstip=10.30.0.5 dstport=22 action=client-rst policyid=1
```
<!-- ev: s4 -->

The connection succeeds and the log shows it. `client-rst` is how the log records a connection that the client closes with a reset, which `nc` does after it connects. Send the log commands on standard input (`printf 'execute log filter category 0\nexecute log display\n' | ssh admin@<floating-ip>`). The raw lines carry many fields. The sketch in Step 4 keeps the date, the time, the two addresses, the port, the action and the policy.

**It did not work at first.** The connection timed out three times, for three separate reasons, one after the other:

1. The prod subnet's network ACL had no rule for `10.10.0.0/16`. Even a connection to the firewall's own port2 timed out until the ACL rules named in "Before you begin" existed.
2. With that fixed, a packet capture on the firewall (`diagnose sniffer packet any "host 10.30.0.5" 4 8 l`) showed the SYN arriving on port2 and leaving on port2, with no reply. A capture on the dev server showed nothing arriving. The tile's private security group allows outbound only to its own members, so it dropped the forwarded packet. One rule fixed it: allow all outbound to `10.0.0.0/8` on the private group (`hub-fgt-out-estate`).
3. The firewall needed the routes of step 2 and the policy of step 3.

## Step 5: Block it with a rule

Change the action to deny and repeat:

```fortios
config firewall policy
    edit 1
        set action deny
    next
end
```

```sh
ssh -J ubuntu@$BASTION ubuntu@$APP1 "nc -zv -w 3 $DEV 22"
```

```text
$ config firewall policy ; edit 1 ; set action deny ; next ; end
$ ssh ubuntu@<prod-server> "nc -zv -w 6 <dev-server> 22"
nc: connect to 10.30.0.5 port 22 (tcp) timed out: Operation now in progress
$ execute log filter category 0 ; execute log display   (lines for policy 1)
2026-10-31 13:10:44 srcip=10.20.1.31 dstip=10.30.0.5 dstport=22 action=deny policyid=1
2026-10-31 13:10:42 srcip=10.20.1.31 dstip=10.30.0.5 dstport=22 action=deny policyid=1
2026-10-31 13:10:41 srcip=10.20.1.31 dstip=10.30.0.5 dstport=22 action=deny policyid=1
```
<!-- ev: s5 -->

The connection fails. The firewall's log shows the denied connection, one line for each attempt of the client.

## What can go wrong

- The connection works with the policy denying. The traffic did not go through the firewall: it still takes the direct route over the Transit Gateway. Check the spoke routes.
- The connection hangs with the policy allowing. The return path is wrong. The reply must also reach the firewall, so both spoke routes are needed.
- The firewall drops the traffic without logging. The spoofing setting, or the security group of port2: its outbound rule covers the firewall's own group only until you add the estate range.
- A connection times out before it reaches the firewall. The network ACL of the spoke's subnet has no rule for the hub range.

## Next steps

Chapter 87 inspects internet traffic. To remove the routes and the policy:

```sh
ibmcloud is vpc-routing-table-route-delete vpct-prod vpct-prod-default-rt vpct-prod-to-dev-via-fgt-rt -f
ibmcloud is vpc-routing-table-route-delete vpct-dev vpct-dev-default-rt vpct-dev-to-prod-via-fgt-rt -f
ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-prod-to-fgt-rt -f
ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-dev-to-fgt-rt -f
```

```text
$ ibmcloud is vpc-routing-table-route-delete vpct-prod vpct-prod-default-rt vpct-prod-to-dev-via-fgt-rt -f
Route vpct-prod-to-dev-via-fgt-rt is deleted.
$ ibmcloud is vpc-routing-table-route-delete vpct-dev vpct-dev-default-rt vpct-dev-to-prod-via-fgt-rt -f
Route vpct-dev-to-prod-via-fgt-rt is deleted.
$ ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-prod-to-fgt-rt -f
Route vpct-hub-tgw-prod-to-fgt-rt is deleted.
$ ibmcloud is vpc-routing-table-route-delete vpct-hub vpct-hub-tgw-ingress-rt vpct-hub-tgw-dev-to-fgt-rt -f
Route vpct-hub-tgw-dev-to-fgt-rt is deleted.
```
<!-- ev: s6 -->

Also delete the policy on the firewall (`config firewall policy`, `delete 1`, `end`).

## Where these come from

- [Transit VPC pattern](https://cloud.ibm.com/docs/pattern-transit-vpc?topic=pattern-transit-vpc-transit-vpc): the east-west design (read in the research note).
- `research/2026-10-28-fortigate-research.md`, section 3: what the sources say about the routes.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `vpc-routing-table-route-create`.
- [config router static](https://docs.fortinet.com/document/fortigate/7.2.4/cli-reference/577620/config-router-static) (FortiOS CLI reference): the `dst`, `gateway` and `device` settings of a static route.
- [Viewing the FortiGate routing table](https://docs.fortinet.com/document/fortigate/7.0.0/sd-wan-sd-branch-deployment-guide/629003/viewing-the-fortigate-routing-table): `get router info routing-table all`.
- [Firewall policies](https://docs.fortinet.com/document/fortigate/7.0.19/administration-guide/660088/firewall-policies): `config firewall policy` and its settings.
- [Log-related diagnostic commands](https://docs.fortinet.com/document/fortigate/7.6.6/administration-guide/668197/log-related-diagnostic-commands): `execute log filter category` and `execute log display`.
