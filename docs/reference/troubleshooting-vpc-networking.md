# Why can't my VPC server reach another private address?
<!-- evidence: none -->
<!-- style: v1 -->

Work through the checks in order when a connection to a private address fails, from the target's state to route tables, security groups and network ACLs.

This page is a reference for the series. Each check removes one kind of cause. Stop at the first check that finds a problem, fix it, and test again. The commands read state only.

![The path of a packet: sender, its security group, its subnet network ACL and route table, a Transit Gateway or VPN, then the receiver subnet network ACL, security group and receiver.](../images/ref/troubleshooting-vpc-networking.drawio.svg)

[Download the diagram](../images/ref/troubleshooting-vpc-networking.drawio.svg) to open and edit it in draw.io.

The diagram shows the path the checks follow. Nothing in it is built by this page.

1. A packet passes each item in order.
2. Each check on this page tests one item.

## What's happening

A connection from one server to a private address times out or is refused. The cause is in one of eight places. The checks in this page follow the path of a packet.

## Why it's happening

A packet passes the sender's security group, the sender subnet's network ACL, the routes of the sender's route table, any Transit Gateway or VPN, the receiver's route table, its network ACL and its security group, and then the receiver's own firewall. A rule or a route that is missing at any step drops the packet without a message.

## How to fix it

### Check 1: Find the target

Search every resource group, because a wrong resource group is the most common mistake:

```sh
ibmcloud is instances --all-resource-groups --output json | jq -r '.[] | select(.primary_network_interface.primary_ip.address=="<IP>" or .primary_network_attachment.primary_ip.address=="<IP>") | {name, status, vpc: .vpc.name, zone: .zone.name}'
```

If nothing is found, check the region with `ibmcloud target`, or that the address is on classic infrastructure.

### Check 2: Is the target running

```sh
ibmcloud is instance <name> --output json | jq '{status, lifecycle_state}'
```

The status must be `running`.

### Check 3: Is there a path between the VPCs

If the two servers are in different VPCs, both VPCs need a connection on the same Transit Gateway, and the connection must be `attached`:

```sh
ibmcloud tg connections <gateway-id> --output json | jq -r '.[] | [.name, .network_type, .status] | @tsv'
```

A new connection takes about 30 seconds to leave `pending`. Chapter 73 builds the gateway.

### Check 4: Do any ranges overlap

Two joined networks must not share a range. Compare the address prefixes of the VPCs:

```sh
ibmcloud is vpc-address-prefixes <vpc> --output json | jq -r '.[] | [.name, .cidr, .zone.name] | @tsv'
```

The address plan lists the ranges in this series.

### Check 5: Read the route tables

```sh
ibmcloud is vpc-routing-tables <vpc> --output json | jq -r '.[] | [.name, .route_transit_gateway_ingress, (.advertise_routes_to | join(","))] | @tsv'
ibmcloud is vpc-routing-table-routes <vpc> <table> --output json | jq -r '.[] | [.name, .destination, .action, .priority, .next_hop.address, .zone.name] | @tsv'
```

Look for a `drop` route that matches, a route with a next hop that does not exist (the API accepts it and the packets vanish), and a route in the wrong zone. A smaller priority wins. Chapters 80 to 82 explain.

### Check 6: Read the security groups

Both ends need a rule. The target needs an inbound rule from the source address or group. The source needs an outbound rule:

```sh
ibmcloud is security-group <sg> --output json | jq '.rules'
```

A rule `all` does not cover ESP. Chapter 23 builds the rules.

### Check 7: Read the network ACLs

A network ACL is stateless. It needs a rule for the request and a rule for the reply. Check the ACL of both subnets:

```sh
ibmcloud is network-acl <acl> --output json | jq '.rules[] | {name, direction, action, source, destination, protocol}'
```

Chapter 22 builds them.

### Check 8: Read the server's own firewall

An operating system firewall can drop traffic that the VPC allows. Check it on the target. A Windows server drops ping by default.

## Where the series covers each cause

| Cause | Chapter |
|---|---|
| Wrong region or group | 13 and 16 |
| No Transit Gateway connection | 73 |
| A prefix filter hides a VPC | 74 |
| A drop or missing route | 80, 81, 82 |
| A security group or an ACL | 22 and 23 |
| A firewall policy, spoofing, or a security group on the firewall | 85 to 88 |
| A DNS answer that is wrong | 54, 55 and 78 |

## Where these come from

- The skill `ibmcloud-vpc-network-troubleshooting` of the repository's owner: the order of the checks and the commands (reported).
- The chapters named in the tables, and the evidence files of chapters 73, 74 and 80 to 82.
