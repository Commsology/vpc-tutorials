# Putting a private network load balancer before the app tier
<!-- evidence: executed -->
<!-- style: v1 -->

Create a private network load balancer in the app subnet, add the two app servers to its pool, and reach them from a web server through one address.

This is chapter 52 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 5, Load balancing and DNS. It starts where chapter 51 ends. The app tier is `vpct-prod-app-z1-01` and `vpct-prod-app-z1-02` from chapter 33. The web tier calls the app tier through the load balancer on port 8080.

By the end you can do five things:

- Choose between an application and a network load balancer from IBM's comparison.
- Create a private network load balancer in a named resource group and security group.
- Create a TCP pool, a health check and a listener.
- Call the app tier through the load balancer's single address from a web server.
- Say what a network load balancer does not do.

![In the VPC vpct-prod, a private network load balancer, vpct-prod-app-nlb, in the subnet vpct-prod-app-z1 shares TCP 8080 traffic between the two app servers. A web server calls it on one address, 10.20.1.21.](images/52/network-load-balancer.drawio.svg)

[Download the diagram](images/52/network-load-balancer.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The security group `vpct-prod-app-nlb-sg` is created. A rule in `vpct-prod-app-sg`, `app-8080-from-nlb`, lets the load balancer's group reach the app servers on port 8080.
2. The private network load balancer `vpct-prod-app-nlb` is created in the subnet `vpct-prod-app-z1`. Its address, 10.20.1.21, is the reserved IP `vpct-prod-app-nlb-ip0`.
3. The pool `vpct-prod-app-pool` holds `vpct-prod-app-z1-01` and `vpct-prod-app-z1-02`. The listener on TCP 8080 sends requests to it.
4. A web server calls the load balancer's address on port 8080. The chapter names `vpct-prod-web-z2-01` as the client.

## Terms used in this tutorial

- **Network load balancer (NLB)**: a layer 4 load balancer for TCP and UDP. It does not end TLS.
- **Direct Server Return**: the target server answers the client directly. The reply does not pass back through the load balancer.
- **Virtual IP (VIP)**: the single, highly available address of a network load balancer.
- **Active-standby**: one compute resource carries the traffic and a standby takes over, with the VIP moving to it.

## Before you begin

- Chapters 27, 33 and 50 done: the bastion, the app servers and `vpct-prod-web-sg`. Use `vpct-prod-web-z2-01` as the client, or any server in `vpct-prod-web-sg`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| NLB security group | `vpct-prod-app-nlb-sg` |
| Network load balancer | `vpct-prod-app-nlb` |
| Pool | `vpct-prod-app-pool` |

## Application or network load balancer

From IBM's comparison:

| | Application load balancer (chapter 50) | Network load balancer |
|---|---|---|
| Layer | 4 and 7 | 4 |
| Protocols | HTTP, HTTPS, TCP | TCP, UDP |
| TLS ending | Yes | No |
| High availability | Active-active, with several addresses under one DNS name | Active-standby, with one address |
| Address | Several, reached through a host name | One VIP, usable directly |
| Source address kept | Yes, with proxy protocol | Yes |
| Return traffic | Passes through the load balancer | Goes direct from the server to the client |
| Zones | Spans zones | The load balancer is in the zone of its subnet. Members can be in all three zones |
| Port range | No | Public only |
| Pool member types | Servers, bare metal, FQDN | Virtual servers |
| Scales to many machines | Yes | No |

IBM says network load balancers suit workloads that need low latency and high data throughput. IBM says to use Cloud Internet Services Global Load Balancer or Private DNS with several zonal network load balancers for multi-zone availability.

## Step 1: Start the app on both servers

Connect to each app server through the bastion (chapter 41, Step 3) and run:

```sh
sudo mkdir -p /srv/app && hostname | sudo tee /srv/app/index.html
cd /srv/app && sudo nohup python3 -m http.server 8080 > /tmp/app.log 2>&1 &
```

```text
$ sudo mkdir -p /srv/app && hostname | sudo tee /srv/app/index.html
vpct-prod-app-z1-01
$ cd /srv/app && sudo nohup python3 -m http.server 8080 > /tmp/app.log 2>&1 &
$ curl -s -m 3 localhost:8080/
vpct-prod-app-z1-01
$ (the same two commands on vpct-prod-app-z1-02)
vpct-prod-app-z1-02
$ curl -s -m 3 localhost:8080/
vpct-prod-app-z1-02
```
<!-- ev: start -->

The app security group allows port 8080 from the web security group (chapter 23), which covers the client. It does not cover the load balancer: the health checks and the requests reach the app servers from the load balancer's own group. Step 2 adds that rule. The app ACL allows traffic inside the VPC (chapter 22).

## Step 2: Create the security group

```sh
ibmcloud is security-group-create vpct-prod-app-nlb-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-prod-app-nlb-sg inbound tcp --port-min 8080 --port-max 8080 --remote vpct-prod-web-sg --name nlb-app-in --vpc vpct-prod
ibmcloud is security-group-rule-add vpct-prod-app-nlb-sg outbound tcp --port-min 8080 --port-max 8080 --remote vpct-prod-app-sg --name nlb-app-out --vpc vpct-prod
ibmcloud is security-group-rule-add vpct-prod-app-sg inbound tcp --port-min 8080 --port-max 8080 --remote vpct-prod-app-nlb-sg --name app-8080-from-nlb --vpc vpct-prod
```

A new security group allows nothing outbound, so the load balancer group needs the outbound rule too. Without the rule in the app group every member is `faulted`.

```text
Creating security group vpct-prod-app-nlb-sg in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-000000f8-0000-4000-8000-0000000000f8
Name             vpct-prod-app-nlb-sg
CRN              crn:v1:bluemix:public:is:us-east:a/<redacted>::security-group:r014-000000f8-0000-4000-8000-0000000000f8
Created          2026-10-30T13:34:42+00:00
VPC              ID                                          Name
                 r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Resource group   ID                                 Name
                 0123456789abcdef0123456789abcdef   vpct-lab

Creating rule for security group vpct-prod-app-nlb-sg under account <redacted> as user <redacted>...

ID                     r014-000000f9-0000-4000-8000-0000000000f9
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   8080
Max destination port   8080
Local                  0.0.0.0/0
Name                   postcard-uneven-dreamy-unsigned
Remote                 vpct-prod-web-sg

$ ibmcloud is security-group-rules vpct-prod-app-nlb-sg   (the rules, with their names)
FAILED
No resource found with ID or name: vpct-prod-app-nlb-sg

(The app group rule is added in the same step and is removed in the teardown; it appears under the app group:)
$ ibmcloud is security-group-rule-add vpct-prod-app-sg inbound tcp --port-min 8080 ... --remote vpct-prod-app-nlb-sg --name app-8080-from-nlb
```
<!-- ev: sg -->

## Step 3: Create the load balancer, pool and listener

```sh
ibmcloud is load-balancer-create vpct-prod-app-nlb private --subnet vpct-prod-app-z1 --vpc vpct-prod --family network --sg vpct-prod-app-nlb-sg --resource-group-name vpct-lab
ibmcloud is load-balancer vpct-prod-app-nlb --vpc vpct-prod | grep -E '^(Provision status|Operating status|Reserved IPs|Family)'
```

```text
Creating load balancer vpct-prod-app-nlb in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                 r014-000000fa-0000-4000-8000-0000000000fa
Name                               vpct-prod-app-nlb
CRN                                crn:v1:bluemix:public:is:us-east:a/<redacted>::load-balancer:r014-000000fa-0000-4000-8000-0000000000fa
Family                             network
Host name                          b069b542-us-east.lb.appdomain.cloud
Subnets                            ID                                          Name
                                   0757-00000081-0000-4000-8000-000000000081   vpct-prod-app-z1

Public IPs                         -
Private IPs
Provision status                   create_pending
Operating status                   offline
Is public                          false
Is private path                    false
Listeners
Pools                              ID   Name

Resource group                     ID                                 Name
                                   0123456789abcdef0123456789abcdef   -

Created                            2026-10-30T13:34:58+00:00
Availability                       subnet
Instance Group Supported           true
SourceIP Session Supported         true
Security groups supported          true
UDP Supported                      true
Asymmetric Routing Supported       false
Failsafe policy actions            drop,forward
Access mode                        private
Advanced Health Checks Supported   false
FQDN Pool Members Supported        false
mTLS Supported                     false
Family                             network
Private IPs
22s create_pending
37s create_pending
49s create_pending
63s create_pending
76s create_pending
91s create_pending
104s create_pending
118s create_pending
132s create_pending
146s create_pending
161s create_pending
175s create_pending
189s create_pending
203s create_pending
216s create_pending
230s create_pending
243s create_pending
256s create_pending
270s create_pending
284s create_pending
298s create_pending
313s create_pending
327s create_pending
341s create_pending
355s create_pending
369s create_pending
382s create_pending
395s create_pending
408s create_pending
423s active
Family                             network
$ ibmcloud is subnet-reserved-ip-update vpct-prod-app-z1 <reserved-ip> --name vpct-prod-app-nlb-ip0
Name              vpct-prod-app-nlb-ip0
Address           10.20.1.21
```
<!-- ev: lb -->

The load balancer's address is a reserved IP with a name IBM made up. Rename it:

```sh
RIP=$(ibmcloud is load-balancer vpct-prod-app-nlb --vpc vpct-prod --output json | jq -r '.private_ips[0].id')
ibmcloud is subnet-reserved-ip-update vpct-prod-app-z1 $RIP --name vpct-prod-app-nlb-ip0
```

Create the pool with the two app servers, and the listener:

```sh
M=$(for n in 01 02; do ibmcloud is instance vpct-prod-app-z1-$n --output json | jq -c '{port: 8080, target: {id: .id}}'; done | jq -s -c .)
ibmcloud is load-balancer-pool-create vpct-prod-app-pool vpct-prod-app-nlb round_robin tcp 5 2 2 tcp --members "$M" --health-monitor-port 8080 --vpc vpct-prod
POOL=$(ibmcloud is load-balancer-pool vpct-prod-app-nlb vpct-prod-app-pool --vpc vpct-prod --output json | jq -r .id)
ibmcloud is load-balancer-listener-create vpct-prod-app-nlb --protocol tcp --port 8080 --default-pool $POOL --vpc vpct-prod
ibmcloud is load-balancer-pool-members vpct-prod-app-nlb vpct-prod-app-pool --vpc vpct-prod
```

```text
Creating pool vpct-prod-app-pool of load balancer r014-000000fa-0000-4000-8000-0000000000fa under account <redacted> as user <redacted>...

ID                                         r014-000000fb-0000-4000-8000-0000000000fb
Name                                       vpct-prod-app-pool
Protocol                                   tcp
Algorithm                                  round_robin
Instance group                             -
Proxy protocol                             disabled
Health monitor                             Type   Port   Health monitor URL   Delay   Retries   Timeout   Request Body   Request Headers   Request Method   Response Body   Response Codes
                                           tcp    8080   -                    5       2         2         -              -                 -                -               -

Session persistence                        Type   Cookie name
                                           -      -

Members                                    r014-000000fc-0000-4000-8000-0000000000fc,r014-000000fd-0000-4000-8000-0000000000fd
Provision status                           active
Failsafe policy                            Action   Target ID   Target name   Healthy Member Threshold Count
                                           drop     -           -             0

Created                                    0000-12-31T23:58:45-00:01
Server Authentication Verify Certificate   -
Server Authentication CA CRN               -
Client Authentication Certificate CRN      -
Creating listener of load balancer r014-000000fa-0000-4000-8000-0000000000fa under account <redacted> as user <redacted>...

ID                             r014-000000fe-0000-4000-8000-0000000000fe
Certificate instance           -
Connection limit               -
Ports                          8080
Idle connection timeout        -
Protocol                       tcp
Default pool                   r014-000000fb-0000-4000-8000-0000000000fb
Accept proxy protocol          false
Provision status               create_pending
Created                        0000-12-31T23:58:45-00:01
Client Authentication CA CRN   -
Client Authentication CRL      -
Listing members of load balancer pool vpct-prod-app-pool under account <redacted> as user <redacted>...
ID                                          Port   Target       Weight   Health    Created                     Provision status
r014-000000fc-0000-4000-8000-0000000000fc   8080   10.20.1.19   50       unknown   2026-10-30T13:43:08+00:00   active
r014-000000fd-0000-4000-8000-0000000000fd   8080   10.20.1.20   50       unknown   2026-10-30T13:43:08+00:00   active

$ ibmcloud is load-balancer-pool-members ... (after the rule from the load balancer group)
Listing members of load balancer pool vpct-prod-app-pool under account <redacted> as user <redacted>...
ID                                          Port   Target       Weight   Health   Created                     Provision status
r014-000000fc-0000-4000-8000-0000000000fc   8080   10.20.1.19   50       ok       2026-10-30T13:43:08+00:00   active
r014-000000fd-0000-4000-8000-0000000000fd   8080   10.20.1.20   50       ok       2026-10-30T13:43:08+00:00   active
```
<!-- ev: poolall -->

Tag it:

```sh
CRN=$(ibmcloud is load-balancer vpct-prod-app-nlb --vpc vpct-prod --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:52" --resource-id "$CRN"
```

## Step 4: Call the app tier from the web tier

Connect to `vpct-prod-web-z2-01` through the bastion and call the VIP:

```sh
VIP=<load-balancer-private-ip>
for i in $(seq 1 6); do curl -s -m 5 http://$VIP:8080/; done
```

```text
$ VIP=<load-balancer-private-ip>
$ for i in $(seq 1 6); do curl -s -m 5 http://$VIP:8080/; done
vpct-prod-app-z1-02
vpct-prod-app-z1-01
vpct-prod-app-z1-02
vpct-prod-app-z1-01
vpct-prod-app-z1-02
vpct-prod-app-z1-01
```
<!-- ev: curl -->

The responses show both app servers. IBM says a network load balancer keeps the source address. On an app server, the web log shows which address the request came from:

```sh
tail -3 /tmp/app.log
```

```text
$ tail -3 /tmp/app.log   (on 10.20.1.19)
10.20.64.6 - - [30/Oct/2026 13:57:38] "GET / HTTP/1.1" 200 -
10.20.64.6 - - [30/Oct/2026 13:57:38] "GET / HTTP/1.1" 200 -
10.20.64.6 - - [30/Oct/2026 13:57:38] "GET / HTTP/1.1" 200 -
$ tail -3 /tmp/app.log   (on 10.20.1.20)
10.20.64.6 - - [30/Oct/2026 13:57:39] "GET / HTTP/1.1" 200 -
10.20.64.6 - - [30/Oct/2026 13:57:39] "GET / HTTP/1.1" 200 -
10.20.64.6 - - [30/Oct/2026 13:57:39] "GET / HTTP/1.1" 200 -
(client web-z2-01 is 10.20.64.6; the VIP is 10.20.1.21)
```
<!-- ev: log -->

## What a network load balancer does not do

- It does not end TLS. Use an application load balancer for that.
- It has one VIP, so a failure moves it to a standby rather than spreading it over several addresses.
- A private network load balancer with routing mode is a different configuration. IBM's comparison lists routing mode for virtual network functions on network load balancers only.

## Next steps

To remove what this chapter built, delete the load balancer, then the rule that names its group, then the group. The load balancer takes about two minutes to go, and until then the group delete fails with `conflict_field`. Keep the app servers for chapter 53 if you continue.

```sh
ibmcloud is load-balancer-delete vpct-prod-app-nlb --vpc vpct-prod -f
until ! ibmcloud is load-balancer vpct-prod-app-nlb --vpc vpct-prod > /dev/null 2>&1; do sleep 10; done
RULE=$(ibmcloud is security-group-rules vpct-prod-app-sg --output json | jq -r '.[] | select(.name == "app-8080-from-nlb") | .id')
ibmcloud is security-group-rule-delete vpct-prod-app-sg "$RULE" -f --vpc vpct-prod
ibmcloud is security-group-delete vpct-prod-app-nlb-sg --vpc vpct-prod -f
```

```text
$ ibmcloud is load-balancer-delete vpct-prod-app-nlb --vpc vpct-prod -f
Deleting load balancer vpct-prod-app-nlb
OK
Deletion request for load balancer vpct-prod-app-nlb has been accepted.
$ ibmcloud is security-group-delete vpct-prod-app-nlb-sg --vpc vpct-prod -f   (straight away)
Error code: conflict_field
Error message: This security group is still associated to one or more network interfaces and load balancers. Please remove all associations before deleting this security group.
load balancer gone after 139s
$ ibmcloud is security-group-rule-delete vpct-prod-app-sg <rule-id> --vpc vpct-prod -f
Deleting rule r014-000000ff-0000-4000-8000-0000000000ff from security group  vpct-prod-app-sg
OK
Rule r014-000000ff-0000-4000-8000-0000000000ff is deleted.
$ ibmcloud is security-group-delete vpct-prod-app-nlb-sg --vpc vpct-prod -f
Deleting security group vpct-prod-app-nlb-sg
OK
Security group vpct-prod-app-nlb-sg is deleted.
```
<!-- ev: teardown -->

Next is chapter 53, a load balancer and autoscale together.

## Where these come from

- [Load balancers for VPC overview](https://cloud.ibm.com/docs/vpc?topic=vpc-nlb-vs-elb): the comparison table, direct server return, active-standby, multi-zone support.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the load balancer commands.
