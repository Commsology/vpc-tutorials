# Putting an application load balancer before the web tier
<!-- evidence: executed -->
<!-- style: v1 -->

Create two web servers in different zones, a public application load balancer across the three web subnets, and check that requests reach both servers.

This is chapter 50 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the first chapter of series 5, Load balancing and DNS. It starts where chapter 49 ends. The load balancer gets its own security group, a pool of the two web servers, and an HTTP listener on port 80.

By the end you can do five things:

- Create a public application load balancer in a named resource group and security group.
- Create a pool with a health check, and add servers to it.
- Create a listener that sends traffic to the pool.
- Request a page through the load balancer and see which server answered.
- Take a server out of rotation and put it back.

![The VPC vpct-prod in region us-east. A new public load balancer, vpct-prod-web-alb, receives HTTP requests from the internet on port 80 and passes them to two new web servers, one in the web subnet of zone us-east-2 and one in zone us-east-3. The security group vpct-prod-web-alb-sg is attached to the load balancer. The web subnet in zone us-east-1 is also shown. Numbered 1 to 3: pool members, load balancer, security group.](images/50/application-load-balancer.drawio.svg)

[Download the diagram](images/50/application-load-balancer.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The web servers `vpct-prod-web-z2-01` and `vpct-prod-web-z3-01` are created in the web subnets of zones us-east-2 and us-east-3. Both are members of the pool `vpct-prod-web-pool`, which the load balancer's listener on port 80 sends requests to.
2. The public application load balancer `vpct-prod-web-alb` is created across the web subnets of all three zones. It receives HTTP requests from the internet on port 80 and shares them between the pool members.
3. The security group `vpct-prod-web-alb-sg` is attached to the load balancer. It allows port 80 in from anywhere and port 80 out to the web servers' group `vpct-prod-web-sg`.

## Terms used in this tutorial

- **Application load balancer (ALB)**: a layer 7 load balancer that spreads HTTP, HTTPS and TCP connections across servers in one VPC.
- **Listener**: the front-end port of the load balancer that receives requests.
- **Pool**: the back-end set of servers, with a method for choosing between them and a health check.
- **Health check**: a probe that decides whether a pool member gets traffic.
- **FQDN**: the fully qualified domain name IBM assigns to a load balancer. Send traffic to it, not to an address.

## Before you begin

- Chapters 22, 23 and 31 done: the ACLs, `vpct-prod-web-sg`, and `web-userdata.yaml`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Web server, zone 2 | `vpct-prod-web-z2-01` |
| Web server, zone 3 | `vpct-prod-web-z3-01` |
| Load balancer security group | `vpct-prod-web-alb-sg` |
| Load balancer | `vpct-prod-web-alb` |
| Pool | `vpct-prod-web-pool` |

## How the load balancer chooses a server

IBM offers three methods: round-robin, which is the default and gives each server about the same number of connections; weighted round-robin, with a weight from 0 to 100 and a default of 50; and least connections. A weight of 0 sends no new connections to a server and lets existing ones finish. Weights apply only to weighted round-robin.

A public ALB gets an FQDN that maps to one or more public addresses. IBM says the addresses can change with maintenance and scaling, so send traffic to the FQDN. The back-end servers must be in the same region and VPC.

## Other options

Which load balancer:

| Option | When to pick it | Notes |
|---|---|---|
| Public ALB (this chapter) | HTTP or HTTPS from the internet to the web tier | Layer 7. Up to 10 listeners and 50 servers in a pool |
| Private ALB | The same, for clients inside the region and VPC | The FQDN maps to private addresses |
| Network load balancer | TCP and UDP at layer 4, or the app tier (chapter 52) | |
| Floating IP on each server | One server | No spreading and no health check |

## Step 1: Create the two web servers

The user data from chapter 31 starts a web server. This version writes the host name into the page, so each server is recognisable:

```yaml
#cloud-config
runcmd:
  - [ sh, -c, "mkdir -p /srv/web && hostname > /srv/web/index.html && cd /srv/web && nohup python3 -m http.server 80 >/var/log/web.log 2>&1 &" ]
```

Save it as `web-host-userdata.yaml`. Create the servers:

```sh
for z in 2 3; do
  ibmcloud is instance-create vpct-prod-web-z$z-01 vpct-prod us-east-$z bx2-2x8 vpct-prod-web-z$z \
    --image <image-name> --keys vpct-lab-key --user-data @web-host-userdata.yaml \
    --boot-volume '{"name": "vpct-prod-web-z'$z'-01-boot", "volume": {"name": "vpct-prod-web-z'$z'-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:5", "chapter:50"]}}' \
    --pnac-name vpct-prod-web-z$z-01-nic0 --pnac-vni-name vpct-prod-web-z$z-01-vni0 \
    --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true \
    --pnac-vni-rip-name vpct-prod-web-z$z-01-ip0 --pnac-vni-rip-auto-delete true \
    --pnac-vni-sgs vpct-prod-web-sg --resource-group-name vpct-lab
done
```

```text
Creating instance vpct-prod-web-z2-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0767_000000e2-0000-4000-8000-0000000000e2
Name                                  vpct-prod-web-z2-01
CRN                                   crn:v1:bluemix:public:is:us-east-2:a/<redacted>::instance:0767_000000e2-0000-4000-8000-0000000000e2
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
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-2
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-30T11:57:36+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z2-01-nic0   0767-000000e3-0000-4000-8000-0000000000e3   vpct-prod-web-z2   0767-00000096-0000-4000-8000-000000000096   -             0767-000000e4-0000-4000-8000-0000000000e4   10.20.64.6

Boot volume                           ID   Name   Attachment ID                               Attachment name
                                      -    -      0767-000000e5-0000-4000-8000-0000000000e5   vpct-prod-web-z2-01-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Threads per core                      2
Creating instance vpct-prod-web-z3-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0777_000000e6-0000-4000-8000-0000000000e6
Name                                  vpct-prod-web-z3-01
CRN                                   crn:v1:bluemix:public:is:us-east-3:a/<redacted>::instance:0777_000000e6-0000-4000-8000-0000000000e6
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
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-3
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-30T11:57:48+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z3-01-nic0   0777-000000e7-0000-4000-8000-0000000000e7   vpct-prod-web-z3   0777-00000097-0000-4000-8000-000000000097   -             0777-000000e8-0000-4000-8000-0000000000e8   10.20.128.6

Boot volume                           ID   Name   Attachment ID                               Attachment name
                                      -    -      0777-000000e9-0000-4000-8000-0000000000e9   vpct-prod-web-z3-01-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Threads per core                      2
$ ibmcloud is instances
vpct-prod-web-z2-01	running	us-east-2
vpct-prod-web-z3-01	running	us-east-3
```
<!-- ev: servers -->

Read their private addresses:

```sh
for z in 2 3; do
  ibmcloud is instance vpct-prod-web-z$z-01 --output json | jq -r '.primary_network_attachment.primary_ip.address'
done
```

Neither server has a floating IP. The web subnets have no public gateway, which does not matter here: the servers only answer requests.

## Step 2: Create the security group for the load balancer

```sh
ibmcloud is security-group-create vpct-prod-web-alb-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-prod-web-alb-sg inbound tcp --port-min 80 --port-max 80 --name alb-http-in --vpc vpct-prod
ibmcloud is security-group-rule-add vpct-prod-web-alb-sg outbound tcp --port-min 80 --port-max 80 --remote vpct-prod-web-sg --name alb-http-out --vpc vpct-prod
```

```text
Creating security group vpct-prod-web-alb-sg in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-000000ea-0000-4000-8000-0000000000ea
Name             vpct-prod-web-alb-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-000000ea-0000-4000-8000-0000000000ea
Created          2026-10-30T11:58:07+00:00
VPC              ID                                          Name
                 r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab

Creating rule for security group vpct-prod-web-alb-sg under account <redacted> as user <redacted>...

ID                     r014-000000eb-0000-4000-8000-0000000000eb
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   80
Max destination port   80
Local                  0.0.0.0/0
Name                   broiler-happiness-unrevised-viable
Remote                 0.0.0.0/0
$ ibmcloud is security-group-rules vpct-prod-web-alb-sg
Listing rules of security group vpct-prod-web-alb-sg under account <redacted> as user <redacted>...
ID                                          Direction   IP version   Remote             Protocol                  Local       Name
r014-000000eb-0000-4000-8000-0000000000eb   inbound     ipv4         0.0.0.0/0          tcp Ports:Min=80,Max=80   0.0.0.0/0   alb-http-in
r014-000000ec-0000-4000-8000-0000000000ec   outbound    ipv4         vpct-prod-web-sg   tcp Ports:Min=80,Max=80   0.0.0.0/0   alb-http-out
```
<!-- ev: sg -->

A new security group allows nothing outbound, and the load balancer sends its health checks and requests from this group. Without the outbound rule every pool member is `faulted` and requests get a 503. The web servers' group already allows port 80 from anywhere (chapter 23). The web ACL allows port 80 in and the replies out (chapter 22).

## Step 3: Create the load balancer

```sh
ibmcloud is load-balancer-create vpct-prod-web-alb public \
  --subnet vpct-prod-web-z1 --subnet vpct-prod-web-z2 --subnet vpct-prod-web-z3 --vpc vpct-prod \
  --family application --sg vpct-prod-web-alb-sg --resource-group-name vpct-lab
ibmcloud is load-balancer vpct-prod-web-alb --vpc vpct-prod | grep -E '^(Status|Provisioning|Hostname|Is public|Subnets)'
```

```text
Creating load balancer vpct-prod-web-alb in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                 r014-000000ed-0000-4000-8000-0000000000ed
Name                               vpct-prod-web-alb
CRN                                crn:v1:bluemix:public:is:us-east:a/<redacted>::load-balancer:r014-000000ed-0000-4000-8000-0000000000ed
Family                             application
Host name                          f935fd10-us-east.lb.appdomain.cloud
Subnets                            ID                                          Name
                                   0757-0000006f-0000-4000-8000-00000000006f   vpct-prod-web-z1
                                   0767-00000096-0000-4000-8000-000000000096   vpct-prod-web-z2
                                   0777-00000097-0000-4000-8000-000000000097   vpct-prod-web-z3

Public IPs                         -
Private IPs
Provision status                   create_pending
Operating status                   offline
Is public                          true
Is private path                    false
Listeners
Pools                              ID   Name

Resource group                     ID                                 Name
                                   0123456789abcdef0123456789abcdef   -

Created                            2026-10-30T11:58:22+00:00
Availability                       subnet
Instance Group Supported           true
SourceIP Session Supported         true
Security groups supported          true
UDP Supported                      false
Asymmetric Routing Supported       false
Failsafe policy actions            drop,fail,forward
Access mode                        public
Advanced Health Checks Supported   true
FQDN Pool Members Supported        true
mTLS Supported                     true
Subnets                            ID                                          Name
Is public                          true
22s create_pending
42s create_pending
62s create_pending
82s create_pending
100s create_pending
119s create_pending
138s create_pending
157s create_pending
176s create_pending
195s create_pending
215s create_pending
234s active
Subnets                            ID                                          Name
Is public                          true
```
<!-- ev: lb -->

IBM says three subnets in three zones give the load balancer appliances in each zone, which is how it keeps working if a zone fails.

Tag it:

```sh
CRN=$(ibmcloud is load-balancer vpct-prod-web-alb --vpc vpct-prod --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:50" --resource-id "$CRN"
```

## Step 4: Create the pool and add the servers

```sh
M=$(for z in 2 3; do ibmcloud is instance vpct-prod-web-z$z-01 --output json | jq -c '{port: 80, target: {address: .primary_network_attachment.primary_ip.address}}'; done | jq -s -c .)
ibmcloud is load-balancer-pool-create vpct-prod-web-pool vpct-prod-web-alb round_robin http 5 2 2 http \
  --members "$M" --health-monitor-url / --health-monitor-port 80 --vpc vpct-prod
ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod
```

```text
Creating pool vpct-prod-web-pool of load balancer r014-000000ed-0000-4000-8000-0000000000ed under account <redacted> as user <redacted>...

ID                                         r014-000000ee-0000-4000-8000-0000000000ee
Name                                       vpct-prod-web-pool
Protocol                                   http
Algorithm                                  round_robin
Instance group                             -
Proxy protocol                             disabled
Health monitor                             Type   Port   Health monitor URL   Delay   Retries   Timeout   Request Body   Request Headers   Request Method   Response Body   Response Codes
                                           http   80     /                    5       2         2         -              -                 get              -               200

Session persistence                        Type   Cookie name
                                           -      -

Members                                    r014-000000ef-0000-4000-8000-0000000000ef,r014-000000f0-0000-4000-8000-0000000000f0
Provision status                           active
Failsafe policy                            Action   Target ID   Target name   Healthy Member Threshold Count
                                           fail     -           -             0

Created                                    0000-12-31T23:58:45-00:01
Server Authentication Verify Certificate   -
Server Authentication CA CRN               -
Client Authentication Certificate CRN      -
Listing members of load balancer pool vpct-prod-web-pool under account <redacted> as user <redacted>...
ID                                          Port   Target        Weight   Health    Created                     Provision status
r014-000000ef-0000-4000-8000-0000000000ef   80     10.20.64.6    50       unknown   2026-10-30T12:02:28+00:00   active
r014-000000f0-0000-4000-8000-0000000000f0   80     10.20.128.6   50       unknown   2026-10-30T12:02:28+00:00   active

$ ibmcloud is load-balancer-pool-members ... (after the outbound rule)
Listing members of load balancer pool vpct-prod-web-pool under account <redacted> as user <redacted>...
ID                                          Port   Target        Weight   Health   Created                     Provision status
r014-000000ef-0000-4000-8000-0000000000ef   80     10.20.64.6    50       ok       2026-10-30T12:02:28+00:00   active
r014-000000f0-0000-4000-8000-0000000000f0   80     10.20.128.6   50       ok       2026-10-30T12:02:28+00:00   active
```
<!-- ev: pool2 -->

The arguments after the algorithm are the protocol, the health check delay in seconds, the number of retries, the timeout in seconds and the health check type.

## Step 5: Create the listener

```sh
POOL=$(ibmcloud is load-balancer-pool vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod --output json | jq -r .id)
ibmcloud is load-balancer-listener-create vpct-prod-web-alb --protocol http --port 80 --default-pool $POOL --vpc vpct-prod
```

```text
Creating listener of load balancer r014-000000ed-0000-4000-8000-0000000000ed under account <redacted> as user <redacted>...

ID                             r014-000000f1-0000-4000-8000-0000000000f1
Certificate instance           -
Connection limit               -
Ports                          80
Idle connection timeout        50
Protocol                       http
Default pool                   r014-000000ee-0000-4000-8000-0000000000ee
Accept proxy protocol          false
Provision status               create_pending
Created                        0000-12-31T23:58:45-00:01
Client Authentication CA CRN   -
Client Authentication CRL      -
```
<!-- ev: listener -->

The `--default-pool` option takes the pool's ID. The pool's name gives `pool_not_found`.

## Step 6: Request the page

```sh
LB=$(ibmcloud is load-balancer vpct-prod-web-alb --vpc vpct-prod --output json | jq -r .hostname)
for i in $(seq 1 6); do curl -s -m 5 http://$LB/; done
```

```text
$ for i in $(seq 1 6); do curl -s -m 5 http://$LB/; done
vpct-prod-web-z2-01
vpct-prod-web-z3-01
vpct-prod-web-z3-01
vpct-prod-web-z2-01
vpct-prod-web-z3-01
vpct-prod-web-z2-01
```
<!-- ev: curl -->

Both servers' host names appear. If a request times out, look at the pool members' health.

## Step 7: Take one server out of rotation

Set one member's weight to 0 and request again. Weights apply only to weighted round-robin, so switch the pool's method first:

```sh
ibmcloud is load-balancer-pool-update vpct-prod-web-alb vpct-prod-web-pool --algorithm weighted_round_robin --vpc vpct-prod
MEMBER=$(ibmcloud is load-balancer-pool-members vpct-prod-web-alb vpct-prod-web-pool --vpc vpct-prod --output json | jq -r '.[0].id')
ibmcloud is load-balancer-pool-member-update vpct-prod-web-alb vpct-prod-web-pool $MEMBER --weight 0 --vpc vpct-prod
for i in $(seq 1 6); do curl -s -m 5 http://$LB/; done
```

```text
$ ibmcloud is load-balancer-pool-update ... --algorithm weighted_round_robin
Algorithm                                  weighted_round_robin
$ ibmcloud is load-balancer-pool-member-update ... --weight 0
Weight             0
$ six requests
vpct-prod-web-z3-01
vpct-prod-web-z3-01
vpct-prod-web-z3-01
vpct-prod-web-z3-01
vpct-prod-web-z3-01
vpct-prod-web-z3-01
$ restore: weight 50 and round_robin
Weight             50
Algorithm                                  round_robin
```
<!-- ev: weight -->

Set the weight back to 50 and the method to `round_robin`. A load balancer accepts one change at a time: while `Provisioning status` is `update_pending`, the next update fails. Wait until it reads `active` between updates.

## Next steps

To remove what this chapter built, delete the load balancer first, then the servers and the group. The load balancer takes about three minutes to go, and until then deleting its group fails with `conflict_field`. Chapter 51 and 53 use the load balancer; keep it until then if you continue.

```sh
ibmcloud is load-balancer-delete vpct-prod-web-alb --vpc vpct-prod -f
ibmcloud is instance-delete vpct-prod-web-z2-01 -f
ibmcloud is instance-delete vpct-prod-web-z3-01 -f
until ! ibmcloud is load-balancer vpct-prod-web-alb --vpc vpct-prod > /dev/null 2>&1; do sleep 10; done
ibmcloud is security-group-delete vpct-prod-web-alb-sg --vpc vpct-prod -f
```

```text
$ ibmcloud is load-balancer-delete vpct-prod-web-alb --vpc vpct-prod -f
Deleting load balancer vpct-prod-web-alb
OK
Deletion request for load balancer vpct-prod-web-alb has been accepted.
$ ibmcloud is instance-delete vpct-prod-web-z2-01 -f
Deleting instance vpct-prod-web-z2-01
OK
Deletion request for instance vpct-prod-web-z2-01 has been accepted.
$ ibmcloud is instance-delete vpct-prod-web-z3-01 -f
Deleting instance vpct-prod-web-z3-01
OK
Deletion request for instance vpct-prod-web-z3-01 has been accepted.
$ ibmcloud is security-group-delete vpct-prod-web-alb-sg --vpc vpct-prod -f   (straight away)
Error code: conflict_field
Error message: This security group is still associated to one or more network interfaces and load balancers. Please remove all associations before deleting this security group.
load balancer gone after 185s
$ ibmcloud is security-group-delete vpct-prod-web-alb-sg --vpc vpct-prod -f
Deleting security group vpct-prod-web-alb-sg
OK
Security group vpct-prod-web-alb-sg is deleted.
```
<!-- ev: teardown -->

Next is chapter 51, TLS with Secrets Manager.

## Where these come from

- [About application load balancers](https://cloud.ibm.com/docs/vpc?topic=vpc-load-balancers-about): public and private load balancers, methods, listeners and pools, high availability across zones.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the load balancer commands.
