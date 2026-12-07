# Offering a service from the shared VPC with Private Path
<!-- evidence: executed -->
<!-- style: v1 -->

Offer a web service in vpct-shared as a Private Path service, connect to it from vpct-prod through an endpoint gateway, and approve the connection.

This is chapter 56 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 5, Load balancing and DNS. It starts where chapter 55 ends. The provider is `vpct-shared` with the test server from chapter 54. The consumer is `vpct-prod`. The two VPCs have no route between them. Private Path joins them without one.

By the end you can do six things:

- Create a Private Path network load balancer in front of a service.
- Create and publish a Private Path service.
- Create an endpoint gateway in another VPC that targets the service.
- Approve the consumer's connection.
- Reach the service from the consumer over private addresses.
- Say what Private Path gives that a route does not.

![The test server in the VPC vpct-shared sits behind a Private Path network load balancer and a Private Path service. A server in vpct-prod reaches it through an endpoint gateway in vpct-prod, with no route between the two VPCs.](images/56/private-path-service.drawio.svg)

[Download the diagram](images/56/private-path-service.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` and `vpct-shared` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The Private Path network load balancer `vpct-shared-pp-nlb` is created in `vpct-shared-services-z1`. Its pool `vpct-shared-pp-pool` holds the test server `vpct-shared-svc-z1-01` on port 80.
2. The Private Path service `vpct-shared-pps` is created for that load balancer and published.
3. The endpoint gateway `vpct-prod-pps-vpe`, with the security group `vpct-prod-vpe-sg`, is created in `vpct-prod`. It gets the reserved IP `vpct-prod-pps-vpe-ip0` in the subnet `vpct-prod-web-z1`.
4. The provider permits the gateway's connection request.
5. A server in `vpct-prod-web-sg` calls the gateway's private address on port 80. The page comes from the test server.

## Terms used in this tutorial

- **Private Path service**: a service offered by a provider through a Private Path network load balancer. Consumers reach it only through an endpoint gateway the provider approves.
- **Private Path NLB**: the network load balancer that fronts a Private Path service.
- **Endpoint gateway (VPE gateway)**: a gateway in the consumer's VPC that gives the service a private address there.
- **Account policy**: the provider's rule for requests from one account: permit, deny or review.
- **Zonal affinity**: a setting that sends traffic to the load balancer in the same zone as the client when there is one.

## Before you begin

- Chapter 54 done: `vpct-shared`, its subnet `vpct-shared-services-z1`, and the test server `vpct-shared-svc-z1-01` with its floating IP.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name | VPC |
|---|---|---|
| Private Path NLB | `vpct-shared-pp-nlb` | `vpct-shared` |
| Private Path service | `vpct-shared-pps` | `vpct-shared` |
| Endpoint gateway | `vpct-prod-pps-vpe` | `vpct-prod` |
| Its security group | `vpct-prod-vpe-sg` | `vpct-prod` |

## How Private Path works

IBM's steps, with the provider first: the provider creates the service, associates it with a Private Path NLB, and gives consumers the service's CRN. The consumer creates an endpoint gateway with that CRN, which sends a connection request to the provider. The provider permits or denies it. If it is permitted, the consumer can reach the service. Traffic stays on IBM's backbone. The provider's service answers the consumer directly (Direct Server Return).

A Private Path NLB must be in the same account and region as the service. A Private Path NLB has no security group: access control is through the Private Path service.

## Other options

How a VPC reaches a service in another VPC:

| Option | When to pick it | Notes |
|---|---|---|
| Private Path (this chapter) | The provider controls who connects | The consumer sees one private address |
| Transit Gateway (series 7) | The VPCs trust each other | Whole networks are joined by routes |
| Public load balancer | The service is for the internet | |
| VPN | Two sites | Series 7 |

## Step 1: Start the service

On `vpct-shared-svc-z1-01`, over SSH to its floating IP, start a page on port 80:

```sh
sudo mkdir -p /srv/svc && hostname | sudo tee /srv/svc/index.html
cd /srv/svc && sudo nohup python3 -m http.server 80 > /tmp/svc.log 2>&1 < /dev/null &
```

Without `< /dev/null` the SSH session never returns, because the background process keeps it open.

Allow port 80 from the load balancer's subnet:

```sh
ibmcloud is security-group-rule-add vpct-shared-svc-sg inbound tcp --port-min 80 --port-max 80 --remote 10.40.0.0/24 --vpc vpct-shared
```

```text
$ sudo mkdir -p /srv/svc && hostname | sudo tee /srv/svc/index.html
vpct-shared-svc-z1-01
$ cd /srv/svc && sudo nohup python3 -m http.server 80 > /tmp/svc.log 2>&1 < /dev/null &
$ curl -s localhost/
vpct-shared-svc-z1-01
$ ibmcloud is security-group-rule-add vpct-shared-svc-sg inbound tcp --port-min 80 --port-max 80 --remote 10.40.0.0/24 --vpc vpct-shared
Creating rule for security group vpct-shared-svc-sg

ID                     r014-0000012a-0000-4000-8000-00000000012a
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   80
Max destination port   80
Local                  0.0.0.0/0
Name                   atonable-curing-grill-hypocrisy
Remote                 10.40.0.0/24
```
<!-- ev: step1 -->

## Step 2: Create the Private Path load balancer

The access type is `private-path`, with a hyphen.

```sh
ibmcloud is load-balancer-create vpct-shared-pp-nlb private-path --subnet vpct-shared-services-z1 --vpc vpct-shared --family network --resource-group-name vpct-lab
M=$(ibmcloud is instance vpct-shared-svc-z1-01 --output json | jq -c '[{port: 80, target: {id: .id}}]')
ibmcloud is load-balancer-pool-create vpct-shared-pp-pool vpct-shared-pp-nlb round_robin tcp 5 2 2 tcp --members "$M" --vpc vpct-shared
POOL=$(ibmcloud is load-balancer-pools vpct-shared-pp-nlb --vpc vpct-shared --output json | jq -r '.[] | select(.name == "vpct-shared-pp-pool") | .id')
ibmcloud is load-balancer-listener-create vpct-shared-pp-nlb --protocol tcp --port 80 --default-pool $POOL --vpc vpct-shared
ibmcloud is load-balancer vpct-shared-pp-nlb --vpc vpct-shared | grep -E '^(Status|Provisioning|Family|Is public|Is private path)'
```

```text
$ ibmcloud is load-balancer-create vpct-shared-pp-nlb private-path --subnet vpct-shared-services-z1 --vpc vpct-shared --family network --resource-group-name vpct-lab
Creating load balancer vpct-shared-pp-nlb in resource group vpct-lab

ID                                 r014-d-0000012b-0000-4000-8000-00000000012b
Name                               vpct-shared-pp-nlb
CRN                                crn:v1:bluemix:public:is:us-east:a/<redacted>::load-balancer:r014-d-0000012b-0000-4000-8000-00000000012b
Family                             network
Host name                          hostname.invalid
Subnets                            ID                                          Name
                                   0757-00000112-0000-4000-8000-000000000112   vpct-shared-services-z1

Public IPs                         -
Reserved IPs                       ID                                          Name                                  Address     Subnet
                                   0757-0000012c-0000-4000-8000-00000000012c   aide-unmasked-appliance-kept          0.0.0.0     0757-00000112-0000-4000-8000-000000000112
                                   0757-0000012d-0000-4000-8000-00000000012d   recast-floral-cut-chalice             10.40.0.8   0757-00000112-0000-4000-8000-000000000112
                                   0757-0000012e-0000-4000-8000-00000000012e   charming-eradicate-junior-transpire   0.0.0.0     0757-00000112-0000-4000-8000-000000000112
                                   0757-0000012f-0000-4000-8000-00000000012f   wasabi-pulp-unmixed-drainer           0.0.0.0     0757-00000112-0000-4000-8000-000000000112
                                   0757-00000130-0000-4000-8000-000000000130   excavate-general-unscathed-cupped     0.0.0.0     0757-00000112-0000-4000-8000-000000000112

Provision status                   create_pending
Operating status                   offline
Is public                          false
Is private path                    true
Listeners
Pools                              ID   Name

Resource group                     ID                                 Name
                                   0123456789abcdef0123456789abcdef   vpct-lab

Created                            2026-10-30T17:40:38+00:00
Availability                       region
$ M=$(ibmcloud is instance vpct-shared-svc-z1-01 --output json | jq -c ...)
$ ibmcloud is load-balancer-pool-create vpct-shared-pp-pool vpct-shared-pp-nlb round_robin tcp 5 2 2 tcp --members "$M" --vpc vpct-shared
Creating pool vpct-shared-pp-pool of load balancer r014-d-0000012b-0000-4000-8000-00000000012b

ID                                         r014-00000131-0000-4000-8000-000000000131
Name                                       vpct-shared-pp-pool
Protocol                                   tcp
Algorithm                                  round_robin
Instance group                             -
Proxy protocol                             disabled
Health monitor                             Type   Port   Health monitor URL   Delay   Retries   Timeout   Request Body   Request Headers   Request Method   Response Body   Response Codes
                                           tcp    -      -                    5       2         2         -              -                 -                -               -

Session persistence                        Type   Cookie name
                                           -      -

Members                                    r014-00000132-0000-4000-8000-000000000132
Provision status                           create_pending
Failsafe policy                            Action   Target ID   Target name   Healthy Member Threshold Count
                                           drop     -           -             0

Created                                    2026-10-30T17:41:00+00:00
Server Authentication Verify Certificate   -
Server Authentication CA CRN               -
Client Authentication Certificate CRN      -
$ POOL=$(ibmcloud is load-balancer-pools vpct-shared-pp-nlb --vpc vpct-shared --output json | jq -r ".[] | select(.name == \"vpct-shared-pp-pool\") | .id")
$ ibmcloud is load-balancer-listener-create vpct-shared-pp-nlb --protocol tcp --port 80 --default-pool $POOL --vpc vpct-shared
Creating listener of load balancer r014-d-0000012b-0000-4000-8000-00000000012b under account <redacted> as user <redacted>...

ID                             r014-00000133-0000-4000-8000-000000000133
Certificate instance           -
Connection limit               -
Ports                          80
Idle connection timeout        -
Protocol                       tcp
Default pool                   r014-00000131-0000-4000-8000-000000000131
Accept proxy protocol          false
Provision status               create_pending
Created                        2026-10-30T17:42:24+00:00
Client Authentication CA CRN   -
Client Authentication CRL      -
$ ibmcloud is load-balancer vpct-shared-pp-nlb --vpc vpct-shared | grep -E ...
Family                             network
Provision status                   active
Operating status                   online
Is public                          false
Is private path                    true
Access mode                        private_path
$ ibmcloud is load-balancer-pool-members vpct-shared-pp-nlb vpct-shared-pp-pool --vpc vpct-shared
Listing members of load balancer pool vpct-shared-pp-pool
ID                                          Port   Target                                      Weight   Health   Created                     Provision status
r014-00000132-0000-4000-8000-000000000132   80     0757_00000134-0000-4000-8000-000000000134   -        ok       2026-10-30T17:41:00+00:00   active
```
<!-- ev: step2 -->

## Step 3: Create and publish the service

```sh
ibmcloud is private-path-service-gateway-create --load-balancer vpct-shared-pp-nlb --service-endpoints shared.vpct.internal --default-access-policy review --name vpct-shared-pps --zonal-affinity true --resource-group-name vpct-lab
ibmcloud is private-path-service-gateway-publish vpct-shared-pps
ibmcloud is private-path-service-gateway vpct-shared-pps
```

```text
$ ibmcloud is private-path-service-gateway-create --load-balancer vpct-shared-pp-nlb --service-endpoints shared.vpct.internal --default-access-policy review --name vpct-shared-pps --zonal-affinity true --resource-group-name vpct-lab
Creating private path service gateway vpct-shared-pps in resource group vpct-lab

ID                                             r014-00000135-0000-4000-8000-000000000135
Name                                           vpct-shared-pps
CRN                                            crn:v1:bluemix:public:is:us-east:a/<redacted>::private-path-service-gateway:r014-00000135-0000-4000-8000-000000000135
Published                                      false
Lifecycle state                                stable
Default access policy                          review
Endpoint gateway count                         0
Endpoint gateway binding auto delete           true
Endpoint gateway binding auto delete timeout   0
Zonal Affinity                                 true
Load balancer                                  ID                                            Name
                                               r014-d-0000012b-0000-4000-8000-00000000012b   vpct-shared-pp-nlb

Service Endpoints                              shared.vpct.internal
VPC                                            ID                                          Name
                                               r014-00000109-0000-4000-8000-000000000109   vpct-shared

Created at                                     2026-10-30T17:42:58.934+00:00
Resource group                                 vpct-lab
Resource type                                  private_path_service_gateway
$ ibmcloud is private-path-service-gateway-publish vpct-shared-pps
Publishing private path service gateway vpct-shared-pps
OK
The private path service gateway vpct-shared-pps published successfully.
$ ibmcloud is private-path-service-gateway vpct-shared-pps
Getting private path service gateway vpct-shared-pps

ID                                             r014-00000135-0000-4000-8000-000000000135
Name                                           vpct-shared-pps
CRN                                            crn:v1:bluemix:public:is:us-east:a/<redacted>::private-path-service-gateway:r014-00000135-0000-4000-8000-000000000135
Published                                      true
Lifecycle state                                stable
Default access policy                          review
Endpoint gateway count                         0
Endpoint gateway binding auto delete           true
Endpoint gateway binding auto delete timeout   0
Zonal Affinity                                 true
Load balancer                                  ID                                            Name
                                               r014-d-0000012b-0000-4000-8000-00000000012b   vpct-shared-pp-nlb

Service Endpoints                              shared.vpct.internal
VPC                                            ID                                          Name
                                               r014-00000109-0000-4000-8000-000000000109   vpct-shared

Created at                                     2026-10-30T17:42:58.934+00:00
Resource group                                 vpct-lab
Resource type                                  private_path_service_gateway
```
<!-- ev: step3 -->

The default policy `review` leaves each request for you to approve. IBM offers `permit` and `deny` as well. A policy for one account takes precedence over the default:

```sh
ACCT=$(ibmcloud account show --output json | jq -r .account_id)
ibmcloud is private-path-service-gateway-account-policy-create vpct-shared-pps --account-id $ACCT --access-policy review
```

```text
$ ACCT=$(ibmcloud account show --output json | jq -r .account_id)
$ ibmcloud is private-path-service-gateway-account-policy-create vpct-shared-pps --account-id $ACCT --access-policy review
Creating account policy for private path service gateway r014-00000135-0000-4000-8000-000000000135

ID              <redacted>
Account ID      <redacted>
Access Policy   review
Created at      2026-10-30T17:43:21.69+00:00
Resource type   private_path_service_gateway_account_policy
```
<!-- ev: step3b -->

## Step 4: Connect from the consumer

In `vpct-prod`, make a security group for the endpoint gateway, then the gateway with the service's CRN:

```sh
ibmcloud is security-group-create vpct-prod-vpe-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-prod-vpe-sg inbound tcp --port-min 80 --port-max 80 --remote vpct-prod-web-sg --vpc vpct-prod
PPS=$(ibmcloud is private-path-service-gateway vpct-shared-pps --output json | jq -r .crn)
ibmcloud is endpoint-gateway-create --target $PPS --target-type private_path_service_gateway --vpc vpct-prod --name vpct-prod-pps-vpe --sg vpct-prod-vpe-sg --resource-group-name vpct-lab
ibmcloud is endpoint-gateway vpct-prod-pps-vpe --vpc vpct-prod | grep -E '^(Lifecycle|Health|Service endpoints|Private IPs)'
```

```text
$ ibmcloud is security-group-create vpct-prod-vpe-sg vpct-prod --resource-group-name vpct-lab
Creating security group vpct-prod-vpe-sg in resource group vpct-lab
Name             vpct-prod-vpe-sg
VPC              ID                                          Name
$ ibmcloud is security-group-rule-add vpct-prod-vpe-sg inbound tcp --port-min 80 --port-max 80 --remote vpct-prod-web-sg --vpc vpct-prod
Creating rule for security group vpct-prod-vpe-sg

ID                     r014-00000136-0000-4000-8000-000000000136
Direction              inbound
IP version             ipv4
Protocol               tcp
Min destination port   80
Max destination port   80
$ ibmcloud is endpoint-gateway-create --target $PPS --target-type private_path_service_gateway --vpc vpct-prod --name vpct-prod-pps-vpe --sg vpct-prod-vpe-sg --resource-group-name vpct-lab
Creating endpoint gateway vpct-prod-pps-vpe in resource group vpct-lab

ID                            r014-00000137-0000-4000-8000-000000000137
Name                          vpct-prod-pps-vpe
CRN                           crn:v1:bluemix:public:is:us-east:a/<redacted>::endpoint-gateway:r014-00000137-0000-4000-8000-000000000137
Target                        Name              CRN                                                                                                                                           ID
                              vpct-shared-pps   crn:v1:bluemix:public:is:us-east:a/<redacted>::private-path-service-gateway:r014-00000135-0000-4000-8000-000000000135   r014-00000135-0000-4000-8000-000000000135

DNS resolution binding mode   primary
Target Type                   private_path_service_gateway
Target Remote                 ID                        Name   Resource type
                              No target remote found.

VPC                           ID                                          Name
                              r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Private IPs                   -
Service Endpoints             shared.vpct.internal
Lifecycle State               pending
Lifecycle Reasons             Code             Message                                                                                              More info
                              access_pending   The resource access request has not been processed. Contact the service provider for more details.   -

Health State                  ok
Security groups               ID                                          Name
                              r014-00000138-0000-4000-8000-000000000138   vpct-prod-vpe-sg

Created                       2026-10-30T17:43:36+00:00
Resource Group                vpct-lab
$ ibmcloud is endpoint-gateway vpct-prod-pps-vpe --vpc vpct-prod | grep ...
Target                        Name              CRN                                                                                                                                           ID
Target Type                   private_path_service_gateway
Target Remote                 ID                        Name   Resource type
Service Endpoints             shared.vpct.internal
Lifecycle State               pending
Lifecycle Reasons             Code             Message                                                                                              More info
Health State                  ok
Resource Group                vpct-lab
```
<!-- ev: step4 -->

## Step 5: Approve the connection

On the provider side, list the bindings and permit the new one:

```sh
ibmcloud is private-path-service-gateway-endpoint-gateway-bindings vpct-shared-pps
ibmcloud is private-path-service-gateway-endpoint-gateway-binding-permit vpct-shared-pps <binding-id> --set-account-policy false
```

```text
$ ibmcloud is private-path-service-gateway-endpoint-gateway-bindings vpct-shared-pps
ID                                          Account ID    Status    Lifecycle state
r014-00000139-0000-4000-8000-000000000139   <redacted>   pending   stable
$ ibmcloud is private-path-service-gateway-endpoint-gateway-binding-permit vpct-shared-pps <binding-id> --set-account-policy false
Permitting endpoint gateway binding r014-00000139-0000-4000-8000-000000000139 for private path service gateway r014-00000135-0000-4000-8000-000000000135
The private path service gateway endpoint gateway binding was permitted
$ ibmcloud is private-path-service-gateway-endpoint-gateway-bindings vpct-shared-pps   (after)
Listing endpoint gateway bindings for private path service gateway vpct-shared-pps
ID                                          Account ID                         Status      Lifecycle state
r014-00000139-0000-4000-8000-000000000139   <redacted>   permitted   stable
$ ibmcloud is endpoint-gateway vpct-prod-pps-vpe --vpc vpct-prod | grep ...
Private IPs                   -
Service Endpoints             shared.vpct.internal
Lifecycle State               stable
Health State                  ok
Security groups               ID                                          Name
                              r014-00000138-0000-4000-8000-000000000138   vpct-prod-vpe-sg
```
<!-- ev: step5 -->

## Step 6: Reach the service

A Private Path endpoint gateway has no private address until you bind one. Reserve an address in a `vpct-prod` subnet, name it, and bind it:

```sh
ibmcloud is subnet-reserved-ip-create vpct-prod-web-z1 --vpc vpct-prod --name vpct-prod-pps-vpe-ip0
ibmcloud is endpoint-gateway-reserved-ip-bind vpct-prod-pps-vpe --rip vpct-prod-pps-vpe-ip0 --subnet vpct-prod-web-z1 --vpc vpct-prod
```

From a server in `vpct-prod` that is a member of `vpct-prod-web-sg`, call the address:

```sh
ibmcloud is endpoint-gateway vpct-prod-pps-vpe --vpc vpct-prod --output json | jq -r '.ips[0].address'
curl -s -m 5 http://<endpoint-gateway-address>/
```

```text
$ ibmcloud is subnet-reserved-ip-create vpct-prod-web-z1 --vpc vpct-prod --name vpct-prod-pps-vpe-ip0
Creating reserved IP in subnet vpct-prod-web-z1

ID                0757-0000013a-0000-4000-8000-00000000013a
Name              vpct-prod-pps-vpe-ip0
Address           0.0.0.0
Auto delete       false
Owner             user
Created           2026-10-30T17:46:02+00:00
Lifecycle state   pending
Target            -
$ ibmcloud is endpoint-gateway-reserved-ip-bind vpct-prod-pps-vpe --rip vpct-prod-pps-vpe-ip0 --subnet vpct-prod-web-z1 --vpc vpct-prod
Bind reserved IP vpct-prod-pps-vpe-ip0 to endpoint gateway vpct-prod-pps-vpe

ID                0757-0000013a-0000-4000-8000-00000000013a
Name              vpct-prod-pps-vpe-ip0
Address           10.20.0.23
Auto delete       false
Owner             user
Created           2026-10-30T17:46:02+00:00
Lifecycle state   stable
Target            ID                                          Name                Resource type      CRN
                  r014-00000137-0000-4000-8000-000000000137   vpct-prod-pps-vpe   endpoint_gateway   crn:v1:bluemix:public:is:us-east:a/<redacted>::endpoint-gateway:r014-00000137-0000-4000-8000-000000000137

$ ibmcloud is endpoint-gateway vpct-prod-pps-vpe --vpc vpct-prod --output json | jq -r ".ips[0].address"
10.20.0.23
$ curl -s -m 5 http://10.20.0.23/   (on vpct-prod-client-z1-01, over SSH to its floating IP)
vpct-shared-svc-z1-01
 [curl exit 0]
```
<!-- ev: step6 -->

The call in this capture came from a temporary server, `vpct-prod-client-z1-01`, because the bastion had already been removed. The rule in `vpct-prod-vpe-sg` allows only members of `vpct-prod-web-sg`, so use a server in that group.

The page comes from the server in `vpct-shared`, although the two VPCs have no route between them. The consumer sees one private address in its own subnet.

## Step 7: Tag what the chapter made

The load balancer, the service gateway and the endpoint gateway all take the four tags. The commands for them have no tag option, so attach the tags by CRN:

```sh
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:5,chapter:56"
for r in "load-balancer vpct-shared-pp-nlb" "private-path-service-gateway vpct-shared-pps" "endpoint-gateway vpct-prod-pps-vpe"; do
  set -- $r
  CRN=$(ibmcloud is $1 $2 --output json | jq -r .crn)
  ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$CRN"
done
ibmcloud resource search 'tags:"chapter:56" AND tags:"project:vpc-tutorials"'
```

The search lists all three. In zsh, write `set -- ${=r}` so the pair splits into two words.

## Next steps

To remove what this chapter built, delete the endpoint gateway, then the service, the load balancer, and the groups.

```sh
ibmcloud is endpoint-gateway-delete vpct-prod-pps-vpe --vpc vpct-prod -f
ibmcloud is private-path-service-gateway-delete vpct-shared-pps -f
ibmcloud is load-balancer-delete vpct-shared-pp-nlb --vpc vpct-shared -f
ibmcloud is security-group-delete vpct-prod-vpe-sg --vpc vpct-prod -f
ibmcloud is subnet-reserved-ip-delete vpct-prod-web-z1 vpct-prod-pps-vpe-ip0 --vpc vpct-prod -f
```

The service gateway refuses to delete with "in use" for a few seconds after its endpoint gateway goes. Run `private-path-service-gateway-endpoint-gateway-bindings` until it lists none, then delete it. The load balancer deletes only after the service gateway is gone, and the security group only after the load balancer.

```text
$ ibmcloud is endpoint-gateway-delete vpct-prod-pps-vpe --vpc vpct-prod -f
Deleting endpoint gateway vpct-prod-pps-vpe
OK
Endpoint gateway vpct-prod-pps-vpe is deleted.
$ ibmcloud is private-path-service-gateway-delete vpct-shared-pps -f   (straight after: "Private Path Service Gateway is in use"; it succeeded once the binding list was empty)
Deleting private path service gateway vpct-shared-pps
OK
$ ibmcloud is load-balancer-delete vpct-shared-pp-nlb --vpc vpct-shared -f
Deleting load balancer vpct-shared-pp-nlb
OK
Deletion request for load balancer vpct-shared-pp-nlb has been accepted.
$ ibmcloud is security-group-delete vpct-prod-vpe-sg --vpc vpct-prod -f
Deleting security group vpct-prod-vpe-sg
OK
Security group vpct-prod-vpe-sg is deleted.
$ ibmcloud is subnet-reserved-ip-delete vpct-prod-web-z1 vpct-prod-pps-vpe-ip0 --vpc vpct-prod -f
Deleting reserved IP vpct-prod-pps-vpe-ip0
OK
Reserved IP vpct-prod-pps-vpe-ip0 is deleted.
```
<!-- ev: teardown -->

Next is chapter 57, a comparison of the DNS options.

## Where these come from

- [About Private Path services](https://cloud.ibm.com/docs/vpc?topic=vpc-private-path-service-intro): the process, account policies, the same account and region rule, use cases.
- [Load balancers for VPC overview](https://cloud.ibm.com/docs/vpc?topic=vpc-nlb-vs-elb): Private Path NLBs, no security groups, direct server return.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the Private Path and endpoint gateway commands.
