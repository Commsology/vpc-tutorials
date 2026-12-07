# Sending internet traffic through the hub firewall
<!-- evidence: executed -->
<!-- style: v1 -->

Reserve a public address range in the hub, send inbound web traffic to the FortiGate with an ingress table, and route prod's outbound traffic through it.

This is chapter 87 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 8, Routing and firewalls. It starts after chapter 86. The firewall already inspects traffic between spokes. This chapter does the same for traffic from and to the internet.

By the end you can do six things:

- Reserve a public address range in the hub.
- Create an internet ingress route table and a route to the firewall.
- Publish a prod web server on the range's address with a firewall address mapping.
- Send prod's outbound traffic through the firewall.
- Check an inbound request and the address an outbound request leaves from.
- Say what a public address range can and cannot do.

![The hub VPC vpct-hub with a public address range, an internet ingress table and the firewall. A request from the internet reaches the firewall at port1 and is forwarded to the prod server in vpct-prod-app-z1. A new table makes that subnet's outbound traffic go back through the firewall.](images/87/internet-through-firewall.drawio.svg)

[Download the diagram](images/87/internet-through-firewall.drawio.svg) to open and edit it in draw.io.

The diagram shows the estate at the end of this chapter. The VPCs, the firewall and the prod server were built in earlier chapters; bold labels are created here.

1. The public address range `vpct-hub-par-z1` has one address in zone 1.
2. The internet ingress table `vpct-hub-internet-ingress-rt` has a route from the range's address to the firewall's port1 address, `10.10.0.4`.
3. On the firewall, the VIP `prod-web` maps the address to the server `10.20.1.31` on port 80. Policy 2, `internet-to-web`, allows the request. Policy 3, `prod-to-internet`, allows the outbound traffic with source NAT.
4. The table `vpct-prod-app-fw-rt` is attached to `vpct-prod-app-z1` only. It sends `0.0.0.0/0` to port2, `10.10.1.4`, with two `delegate` routes for the VPC and the platform resolvers.

## Terms used in this tutorial

- **Public address range (PAR)**: a block of 1 to 16 public IPv4 addresses bound to one VPC and one zone. IBM says it cannot be assigned to a resource. It is the destination of a route.
- **Internet ingress table**: the route table that routes traffic that arrives from the internet.
- **Virtual IP (VIP)**: a FortiGate object that maps a public address and port to a private server, a destination address translation.
- **Source NAT**: the firewall replaces the source address of outbound packets with its own public address.

## Before you begin

- Chapter 86 done: the firewall with its routes to the spokes. A server in `vpct-prod-app-z1` that answers on port 80, with no public address: the lab ran `python3 -m http.server 80` on `vpct-prod-app-z1-01`, because the image has no web server and the subnet has no way out to install one.
- Rules the earlier chapters left out, all named: on the firewall's public security group, TCP 80 in from `0.0.0.0/0`; on `vpct-prod-app-sg`, TCP 80 in from `0.0.0.0/0`; on `vpct-prod-app-acl`, TCP 80 in from anywhere and the replies out (`allow-http-in`, `allow-http-replies-out`).
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Public address range | `vpct-hub-par-z1`, 1 address, zone 1 |
| Internet ingress table | `vpct-hub-internet-ingress-rt` |
| Route | the range's address, next hop the firewall's port1 address |
| Route table `vpct-prod-app-fw-rt` | attached to the app subnet only, with `0.0.0.0/0` to the firewall's port2 and two `delegate` routes |
| FortiGate VIP and policies | on the FortiGate |

## What IBM says about public address ranges

- A public address range is a contiguous set of public IPs that you reserve and bind to a VPC in an availability zone.
- IBM says: "Public address ranges can't be assigned directly to resources. They are used only in ingress custom route tables to direct traffic to next-hop target resources such as firewalls."
- Only IPv4 ranges work with ingress routing. IBM marks bring-your-own IP and public IPv6 ranges beta, for allowlisted accounts.
- The cross-zone firewall tile is the only tile with a public address range, which lets the public entry address move between zones (chapter 83).
- A public gateway is outbound only, and cannot front a firewall. The skill `ibm-cloud-vpc` reports it.
- IBM's custom routes page says public ingress routing is console only. The CLI has `--internet-ingress`.

## Other options

How traffic gets in from the internet:

| Option | When to pick it | Notes |
|---|---|---|
| Public address range and internet ingress (this chapter) | Inspect inbound traffic | Needs a route per address |
| Floating IP on the firewall's port1 | One firewall, no range | Does not move between zones |
| Application load balancer | HTTP, with TLS | Chapter 50; not inspected by the firewall |

## Step 1: Reserve the range

```sh
ibmcloud is public-address-range-create --ipv4-address-count 1 --name vpct-hub-par-z1 --vpc vpct-hub --zone us-east-1 --resource-group-name vpct-lab
ibmcloud is public-address-ranges
```

```text
$ ibmcloud is public-address-range-create --ipv4-address-count 1 --name vpct-hub-par-z1 --vpc vpct-hub --zone us-east-1 --resource-group-name vpct-lab
ID                   r014-00000199-0000-4000-8000-000000000199
Name                 vpct-hub-par-z1
CIDR                 <par-address>/32
Created at           2026-10-31T20:12:55+00:00
IPv4 address count   1
Lifecycle state      pending
VPC                  r014-00000184-0000-4000-8000-000000000184
Zone                 us-east-1
Resource group       vpct-lab
Href                 https://us-east.iaas.cloud.ibm.com/v1/public_address_ranges/r014-00000199-0000-4000-8000-000000000199
CRN                  crn:v1:bluemix:public:is:us-east:a/<redacted>::public-address-range:r014-00000199-0000-4000-8000-000000000199
```
<!-- ev: s1 -->

The range is a `/32` and the address is the one used in the rest of this chapter. Tag the range with `resource tag-attach` and its CRN. IBM's catalogue lists a public address range at $0.006 an hour in us-east.

## Step 2: Create the internet ingress table and the route

```sh
PAR=<the address>
FGT1=10.10.0.4
ibmcloud is vpc-routing-table-create vpct-hub --name vpct-hub-internet-ingress-rt --internet-ingress true
ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-internet-ingress-rt --zone us-east-1 --destination $PAR/32 --action deliver --next-hop $FGT1 --name vpct-hub-par-to-fgt-rt
```

```text
$ ibmcloud is vpc-routing-table-create vpct-hub --name vpct-hub-internet-ingress-rt --internet-ingress true
Name                                       vpct-hub-internet-ingress-rt
Status                                     pending
Route Internet Ingress                     true
$ ibmcloud is vpc-routing-table-route-create vpct-hub vpct-hub-internet-ingress-rt --zone us-east-1 --destination $PAR/32 --action deliver --next-hop $FGT1 --name vpct-hub-par-to-fgt-rt
Name          vpct-hub-par-to-fgt-rt
Action        deliver
Status        stable
Destination   <par-address>/32
Next hop      10.10.0.4
Zone          us-east-1
```
<!-- ev: s2 -->

The next hop is the firewall's port1 address, in the same zone as the route.

## Step 3: Map the address to the web server

In the FortiOS command line:

```fortios
config firewall vip
    edit "prod-web"
        set extip <par-address>
        set extintf "port1"
        set mappedip "10.20.1.31"
        set portforward enable
        set extport 80
        set mappedport 80
    next
end
config firewall policy
    edit 2
        set name "internet-to-web"
        set srcintf "port1"
        set dstintf "port2"
        set srcaddr "all"
        set dstaddr "prod-web"
        set action accept
        set schedule "always"
        set service "HTTP"
        set logtraffic all
    next
end
```

```text
$ show firewall vip ; show firewall policy   (policies 2 and 3)
FGT-IBM # config firewall vip
    edit "prod-web"
        set extip <par-address>
        set mappedip "10.20.1.31"
        set extintf "port1"
        set portforward enable
        set extport 80
        set mappedport 80
    next
end
    edit 2
        set name "internet-to-web"
        set srcintf "port1"
        set dstintf "port2"
        set action accept
        set srcaddr "all"
        set dstaddr "prod-web"
        set schedule "always"
        set service "HTTP"
        set logtraffic all
    next
    edit 3
        set name "prod-to-internet"
        set srcintf "port2"
        set dstintf "port1"
        set action accept
        set srcaddr "all"
        set dstaddr "all"
        set schedule "always"
        set service "ALL"
        set logtraffic all
--More-- 
         
        set nat enable

FGT-IBM # 
```
<!-- ev: s3 -->

The policy `prod-to-internet` (policy 3) goes in with the policy commands in this step. Step 4 needs it. The commands are Fortinet's; no Fortinet page was read. The firewall already had its route to `10.20.0.0/16` from chapter 86.

## Step 4: Send the app subnet's outbound traffic through the firewall

The web server's reply must come back through the firewall, or the request never completes. Without a route, the reply has no way out. The first test, with no route, timed out for ever; the same request returned `200` once the route existed.

**Do not put the default route in the default table.** The lab did, and the bastion's floating IP stopped answering at once: every subnet of the VPC uses that table, so the replies to the bastion's own public address went to the firewall too. Make a table for the one subnet:

```sh
ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-app-fw-rt
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-app-fw-rt --zone us-east-1 --destination 0.0.0.0/0 --action deliver --next-hop 10.10.1.4 --name vpct-prod-default-via-fgt-rt
ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-app-fw-rt
```

**Add two `delegate` routes.** A default route to the firewall also catches the VPC's own traffic and the platform services. Two things broke in the lab and each needed a route:

- SSH from the bastion to the web server timed out, because the server's replies to the bastion's subnet went to the firewall. A `delegate` route for `10.20.0.0/16` fixes it.
- The server could not resolve a name, because the platform resolvers at `161.26.0.0/16` are reachable only inside the VPC. A `delegate` route for that range fixes it.

```sh
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-app-fw-rt --zone us-east-1 --destination 10.20.0.0/16 --action delegate --name vpct-prod-local-delegate-rt
ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-app-fw-rt --zone us-east-1 --destination 161.26.0.0/16 --action delegate --name vpct-prod-platform-dns-delegate-rt
```

```text
$ ibmcloud is vpc-routing-table-create vpct-prod --name vpct-prod-app-fw-rt
Name                                       vpct-prod-app-fw-rt
Status                                     pending
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-app-fw-rt --zone us-east-1 --destination 0.0.0.0/0 --action deliver --next-hop 10.10.1.4 --name vpct-prod-default-via-fgt-rt
Name          vpct-prod-default-via-fgt-rt
Action        deliver
Status        stable
Destination   0.0.0.0/0
Next hop      10.10.1.4
Zone          us-east-1
$ ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-app-fw-rt
Name                vpct-prod-app-z1
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-app-fw-rt --zone us-east-1 --destination 10.20.0.0/16 --action delegate --name vpct-prod-local-delegate-rt
Name          vpct-prod-local-delegate-rt
Action        delegate
$ ibmcloud is vpc-routing-table-route-create vpct-prod vpct-prod-app-fw-rt --zone us-east-1 --destination 161.26.0.0/16 --action delegate --name vpct-prod-platform-dns-delegate-rt
Name          vpct-prod-platform-dns-delegate-rt
Action        delegate
Destination   161.26.0.0/16
```
<!-- ev: s4 -->

The policy `prod-to-internet` (policy 3 in step 3) allows port2 to port1 with source NAT. The app subnet has no public gateway, so the lab did not learn which of a custom default route and a public gateway wins.

## Step 5: Check both directions

From your own workstation, request the range's address. From a prod server without a floating IP, read the address its outbound requests leave from:

```sh
curl -s -o /dev/null -w '%{http_code}\n' http://$PAR/
ssh -J ubuntu@$BASTION ubuntu@<web-server-address> 'curl -s https://ifconfig.me'
```

```text
$ curl -s -o /dev/null -w "%{http_code}" http://<par-address>/   (from the workstation)
200
$ ssh ubuntu@<web-server> "curl -s -m 10 https://ifconfig.me"   (no floating IP, no public gateway; default route through the firewall)
<firewall-floating-ip>
$ the same firewall log, newest lines for policies 2 and 3
2026-10-31 13:20:10 srcip=10.20.1.31 dstip=34.160.111.145 dstport=443 action=close policyid=3
2026-10-31 13:20:10 srcip=<your-address> dstip=<par-address> dstport=80 action=close policyid=2
2026-10-31 13:19:39 srcip=10.20.1.31 dstip=34.160.111.145 dstport=443 action=close policyid=3
2026-10-31 13:18:42 srcip=<your-address> dstip=<par-address> dstport=80 action=close policyid=2
```
<!-- ev: s5 -->

The first request returns the web server's response. The second prints the firewall's floating IP, not a public gateway's. The firewall's log shows both: policy 2 for the inbound request and policy 3 for the outbound one.

**The public address is probed within minutes.** The log also showed requests to the range's address from addresses that are not yours, a few minutes after the range existed. Only the request that matches the VIP and the policy gets through, but plan for a public address to be scanned.

## What can go wrong

- The inbound request times out. The internet ingress route is missing, the next hop is not in the same zone, or the firewall policy denies it.
- Replies leave by another path. The web server's default route is not through the firewall, so the reply does not return as it came.
- The range's address is not the firewall's. IBM says you cannot assign it: only the route and the VIP join it to a server.
- The default route sends outbound traffic to a next hop that is not a real address.
- The bastion, or any server with a floating IP, stops answering after a default route to the firewall in the default table.
- Names do not resolve after the default route. Delegate `161.26.0.0/16`.

## Next steps

Chapter 88 builds an HA pair. To remove what this chapter made, put the subnet back on the default table, delete the new tables, and delete the range. Delete the VIP and policies 2 and 3 on the firewall too:

```sh
ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-default-rt
ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-app-fw-rt -f
ibmcloud is vpc-routing-table-delete vpct-hub vpct-hub-internet-ingress-rt -f
ibmcloud is public-address-range-delete vpct-hub-par-z1 -f
```

```text
$ ibmcloud is subnet-update vpct-prod-app-z1 --vpc vpct-prod --rt vpct-prod-default-rt
Name                vpct-prod-app-z1
$ ibmcloud is vpc-routing-table-delete vpct-prod vpct-prod-app-fw-rt -f   (it still holds three routes)
Routing table vpct-prod-app-fw-rt is deleted.
$ ibmcloud is vpc-routing-table-delete vpct-hub vpct-hub-internet-ingress-rt -f
Routing table vpct-hub-internet-ingress-rt is deleted.
$ ibmcloud is public-address-range-delete vpct-hub-par-z1 -f
Deleting public address range vpct-hub-par-z1 under account <redacted> as user <redacted>...
OK
Public address range vpct-hub-par-z1 is deleted.
```
<!-- ev: s6 -->

Both tables were deleted with their routes still in them, so no route needs deleting first. The range deleted without waiting.

## Where these come from

- [Getting started with public address ranges](https://cloud.ibm.com/docs/vpc?topic=vpc-about-par): what a range is and how ingress routing uses it.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `public-address-range-create` and `--internet-ingress`.
- [Configuring VIPs](https://docs.fortinet.com/document/fortigate/8.0.2/administration-guide/443514/configuring-vips) (FortiOS administration guide): `config firewall vip`, `extip`, `extintf` and `mappedip`.
- [Configuring a port forwarding virtual IP](https://docs.fortinet.com/document/container-fortios/7.2.2/administration-guide/998139/configuring-a-port-forwarding-virtual-ip) (Container FortiOS administration guide): `portforward`, `extport` and `mappedport`, and a policy with the VIP as `dstaddr`.
- [Firewall policy](https://docs.fortinet.com/document/fortigate/8.0.0/administration-guide/656084/firewall-policy) (FortiOS administration guide): `config firewall policy` and its settings, including `nat`.
- `research/2026-10-28-misleading-docs-networking.md`, the public address range section.
