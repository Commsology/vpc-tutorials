# Sharing DNS across VPCs through a DNS hub in IBM Cloud
<!-- evidence: executed -->
<!-- style: v1 -->

Make vpct-shared the DNS hub, bind vpct-prod and vpct-dev to it, delegate their resolvers, and resolve a private zone name from a spoke.

This is chapter 78 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 7, Connecting VPCs and sites. It starts after chapters 54, 55, 73 and 77. The custom resolver `vpct-shared-resolver` runs in `vpct-shared` and forwards `onprem.vpct.internal`. This chapter makes the other VPCs use it. Chapter 57 compared the options and listed IBM's wrong commands.

By the end you can do six things:

- Enable `vpct-shared` as a DNS hub.
- Authorize the bindings.
- Create a DNS resolution binding from `vpct-prod` and one from `vpct-dev`.
- Set each spoke's resolver type to delegated.
- Resolve `app.vpct.internal` from a prod server and a dev server.
- Say why the on-premises name is not resolved yet.

![Region us-east with the hub VPC vpct-shared, which runs the custom resolver vpct-shared-resolver, and the spoke VPCs vpct-prod and vpct-dev. A DNS resolution binding in each spoke links it to the hub. A server in each spoke sends its DNS queries to the hub's resolver.](images/78/dns-sharing.drawio.svg)

[Download the diagram](images/78/dns-sharing.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The VPC `vpct-shared` is enabled as a DNS hub.
2. The bindings `vpct-prod-dns-binding` and `vpct-dev-dns-binding` link the two spokes to the hub. Both spokes have the resolver type delegated.
3. Authorizations give each spoke the role `DNSBindingConnector` on the hub VPC.
4. A server in a spoke resolves a name in the private zone through the hub's resolver.

## Terms used in this tutorial

- **DNS hub**: a VPC that other VPCs share their DNS with. It runs the custom resolver.
- **DNS resolution binding**: the link from a spoke VPC to its hub.
- **Delegated resolver**: a resolver type that gives a spoke the hub's resolver addresses.
- **Spoke**: a VPC with a binding to the hub. IBM calls it a DNS-shared VPC.

## Before you begin

- Chapter 55 done: `vpct-shared-resolver` is enabled and healthy in `vpct-shared`. Chapter 54 done: the zone `vpct.internal`, permitted for `vpct-prod` and `vpct-shared`.
- Chapter 73 done: `vpct-prod`, `vpct-dev` and `vpct-shared` are on a Transit Gateway. IBM says it does not manage or check connectivity between the hub and the spokes.
- A server in `vpct-prod` with a public address to log in to, and `vpct-dev-app-z1-01` from chapter 73.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| DNS hub | `vpct-shared` |
| Bindings | `vpct-prod-dns-binding`, `vpct-dev-dns-binding` |
| Authorization | VPC to the hub VPC, role `DNSBindingConnector` |

## What IBM says about DNS sharing

- The hub and the spokes must be in the same region. A spoke has one binding, so one hub.
- A hub has no binding of its own. You cannot disable it or delete it while it has bindings.
- For a spoke to use the hub's DNS servers, the hub must run a custom resolver.
- The hub's resolver type must be `system` or `manual` before you enable it as a hub.
- The hub administrator creates an authorization that gives the spoke the `DNSBindingConnector` role on the hub VPC. IBM requires it in the same account and across accounts.
- Only the spoke can start the binding.
- A spoke whose resolver type is delegated cannot delete its binding. Change the type first.
- Binding operations that finish in under 5 minutes can fail. IBM says to make them take longer than 6 minutes.

## Other options

How other VPCs resolve names in a hub's private zone:

| Option | When to pick it | Notes |
|---|---|---|
| DNS sharing (this chapter) | Many VPCs use one hub's resolver | Chapter 57 compares |
| Permit each VPC on the zone (chapter 54) | A few VPCs, one zone | Each VPC resolves the zone itself |
| A custom resolver in each VPC | Different rules per VPC | More resolvers |

## Step 1: Enable the hub

```sh
ibmcloud is vpc-update vpct-shared --dns-enable-hub true
ibmcloud is vpc vpct-shared --output json | jq '.dns'
```

```text
$ ibmcloud is vpc-update vpct-shared --dns-enable-hub true
$ ibmcloud is vpc vpct-shared --output json | jq ".dns"
{
  "enable_hub": true,
  "resolution_binding_count": 0,
  "resolver": {
    "servers": [
      {
        "address": "10.40.0.13",
        "zone_affinity": {
          "href": "https://us-east.iaas.cloud.ibm.com/v1/regions/us-east/zone/us-east-1",
          "name": "us-east-1"
        }
      },
      {
        "address": "10.40.64.5",
        "zone_affinity": {
          "href": "https://us-east.iaas.cloud.ibm.com/v1/regions/us-east/zone/us-east-2",
          "name": "us-east-2"
        }
      },
      {
        "address": "10.40.0.13",
        "zone_affinity": {
          "href": "https://us-east.iaas.cloud.ibm.com/v1/regions/us-east/zone/us-east-3",
          "name": "us-east-3"
        }
      }
    ],
    "type": "system",
    "configuration": "custom_resolver"
  }
}
```
<!-- ev: s1 -->

The hub's resolver type is `system` and its configuration is `custom_resolver`, which meets IBM's rule. The servers listed are the two locations of the resolver from chapter 55. IBM's page uses `vpc-create` for this step; `vpc-update` is the command for a VPC that exists.

## Step 2: Authorize the bindings

Give each spoke the `DNSBindingConnector` role on the hub. The console can only name all VPCs as the source. To name one VPC, write a policy file and pass it to the CLI. This is the shape for `vpct-prod`; the IDs are VPC IDs from `ibmcloud is vpc`, and the account ID is the same on both sides:

```json
{
  "type": "authorization",
  "subjects": [{"attributes": [
    {"name": "accountId", "value": "<account-id>"},
    {"name": "serviceName", "value": "is"},
    {"name": "resourceType", "value": "vpc"},
    {"name": "resource", "value": "<vpct-prod-id>"}]}],
  "roles": [{"role_id": "crn:v1:bluemix:public:is::::serviceRole:DNSBindingConnector"}],
  "resources": [{"attributes": [
    {"name": "accountId", "value": "<account-id>"},
    {"name": "serviceName", "value": "is"},
    {"name": "vpcId", "value": "<vpct-shared-id>"}]}]
}
```

```sh
ibmcloud iam authorization-policy-create --file policy-prod.json
ibmcloud iam authorization-policy-create --file policy-dev.json
```

```text
$ ibmcloud iam authorization-policy-create --file pol-prod.json   (spoke vpct-prod, hub vpct-shared)
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 0000018a-0000-4000-8000-00000000018a was created.
ID:                        0000018a-0000-4000-8000-00000000018a
Source service name:       is
Source service instance:   All instances
Source resource type:      vpc
Source resource:           r014-0000006d-0000-4000-8000-00000000006d
Target service name:       is
Target service instance:   All instances
Roles:                     DNS Binding Connector
$ ibmcloud iam authorization-policy-create --file pol-dev.json   (spoke vpct-dev, hub vpct-shared)
Creating authorization policy under account <redacted> as <redacted>...
OK
Authorization policy 0000018b-0000-4000-8000-00000000018b was created.
ID:                        0000018b-0000-4000-8000-00000000018b
Source service name:       is
Source service instance:   All instances
Source resource type:      vpc
Source resource:           r014-0000018c-0000-4000-8000-00000000018c
Target service name:       is
Target service instance:   All instances
Roles:                     DNS Binding Connector
```
<!-- ev: s2 -->

The account had no policy with this role before. Policies take no tags, so list them with `ibmcloud iam authorization-policies` to clean up.

## Step 3: Create the bindings

Each spoke starts its own binding:

```sh
ibmcloud is vpc-dns-resolution-binding-create vpct-prod --target-vpc vpct-shared --name vpct-prod-dns-binding
ibmcloud is vpc-dns-resolution-binding-create vpct-dev --target-vpc vpct-shared --name vpct-dev-dns-binding
ibmcloud is vpc-dns-resolution-bindings vpct-prod
```

```text
$ ibmcloud is vpc-dns-resolution-binding-create vpct-prod --target-vpc vpct-shared --name vpct-prod-dns-binding
Creating DNS resolution binding vpct-prod-dns-binding for vpc vpct-prod under account <redacted> as user <redacted>...
Name                vpct-prod-dns-binding
Created             2026-10-31T18:18:16+00:00
ID                  r014-0000018d-0000-4000-8000-00000000018d
Href                https://us-east.iaas.cloud.ibm.com/v1/vpcs/r014-0000006d-0000-4000-8000-00000000006d/dns_resolution_bindings/r014-0000018d-0000-4000-8000-00000000018d
Target VPC          Name          CRN                                                                                                                  Remote Account   Remote Region
                    vpct-shared   crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000109-0000-4000-8000-000000000109   -                -
Lifecycle State     pending
Endpoint Gateways   -
Health reason       -
Health state        inapplicable
$ ibmcloud is vpc-dns-resolution-binding-create vpct-dev --target-vpc vpct-shared --name vpct-dev-dns-binding
Creating DNS resolution binding vpct-dev-dns-binding for vpc vpct-dev under account <redacted> as user <redacted>...
Name                vpct-dev-dns-binding
Created             2026-10-31T18:18:20+00:00
ID                  r014-0000018e-0000-4000-8000-00000000018e
Href                https://us-east.iaas.cloud.ibm.com/v1/vpcs/r014-0000018c-0000-4000-8000-00000000018c/dns_resolution_bindings/r014-0000018e-0000-4000-8000-00000000018e
Target VPC          Name          CRN                                                                                                                  Remote Account   Remote Region
                    vpct-shared   crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-00000109-0000-4000-8000-000000000109   -                -
Lifecycle State     pending
Endpoint Gateways   -
Health reason       -
Health state        inapplicable
$ ibmcloud is vpc-dns-resolution-bindings vpct-prod
ID                                          Name                    Lifecycle State   Target VPC    Endpoint Gateways   Created                     Health state
r014-0000018d-0000-4000-8000-00000000018d   vpct-prod-dns-binding   stable            vpct-shared   -                   2026-10-31T18:18:16+00:00   ok
```
<!-- ev: s3 -->

Both bindings were `stable` within seconds, and neither failed. IBM's warning about operations that take under 5 minutes did not apply to these two.

## Step 4: Delegate the spokes

```sh
ibmcloud is vpc-update vpct-prod --dns-resolver-type delegated --delegate-to-vpc vpct-shared
ibmcloud is vpc-update vpct-dev --dns-resolver-type delegated --delegate-to-vpc vpct-shared
```

```text
$ ibmcloud is vpc-update vpct-prod --dns-resolver-type delegated --delegate-to-vpc vpct-shared
DNS Hub                                        false
DNS Resolution Binding Count                   1
DNS Resolver Servers                           Address      Zone
                                               10.40.0.13   us-east-1
                                               10.40.64.5   us-east-2
                                               10.40.0.13   us-east-3
DNS Resolver Type                              delegated
DNS Resolver VPC                               ID                                          Name
$ ibmcloud is vpc-update vpct-dev --dns-resolver-type delegated --delegate-to-vpc vpct-shared
DNS Hub                                        false
DNS Resolution Binding Count                   1
DNS Resolver Servers                           Address      Zone
                                               10.40.0.13   us-east-1
                                               10.40.64.5   us-east-2
                                               10.40.0.13   us-east-3
DNS Resolver Type                              delegated
DNS Resolver VPC                               ID                                          Name
```
<!-- ev: s4 -->

Each spoke now lists the hub's resolver addresses and has `DNS Hub` false.

## Step 5: Resolve a name from a spoke

Chapter 54's record points at a load balancer that no longer exists, so add a record that answers. Use a new name: a resolver keeps a "no such name" answer for the zone's minimum time, which is an hour here, and a name asked for before it existed fails until that passes.

The hub's resolver sits in `vpct-shared`, so each spoke needs a path to it. The prod subnet's network ACL needs UDP 53 out to `10.40.0.0/16` and the replies back in. The dev server's security group needs the same outbound rule. Add them with names (`allow-hubdns-out`, `allow-hubdns-replies-in`, `dev-hubdns-out`).

Renew the lease on a prod server, then on the dev server through it (the dev server has no public address), and look up the name:

```sh
ibmcloud dns resource-record-create <zone-id> --type A --name hub-check --ipv4 10.40.0.12 --ttl 60
ssh ubuntu@<prod-server> 'sudo dhclient -r && sudo dhclient; resolvectl status | grep "DNS Servers"; dig +short hub-check.vpct.internal'
ssh -J ubuntu@<prod-server> ubuntu@10.30.0.4 'sudo dhclient -r && sudo dhclient; resolvectl status | grep "DNS Servers"; dig +short hub-check.vpct.internal'
```

```text
$ ibmcloud dns resource-record-create $ZONE --type A --name hub-check --ipv4 10.40.0.12 --ttl 60
ID            A:0000018f-0000-4000-8000-00000000018f
Name          hub-check.vpct.internal
Type          A
TTL           60
    ip        10.40.0.12
```
<!-- ev: s5 -->

Both spokes use the hub's resolver. The dev VPC is not permitted on the zone, and it resolves the name through the hub.

## What does not resolve yet

The hub's resolver forwards `onprem.vpct.internal` to `192.168.0.10`. Chapter 71's tunnel joins `vpct-prod` and `vpct-onprem`. The hub resolver sits in `vpct-shared`, which has no route to `192.168.0.0/24`: the VPN's route is in prod's table and the Transit Gateway does not advertise it. The lookup of `files.onprem.vpct.internal` from a spoke timed out in the lab (the last capture in step 5). Chapter 82 adds the routes, including the on-premises VPC's route back to the estate, and the lookup then returns `192.168.0.10`.

## What can go wrong

- A name asked for before its record existed keeps failing for up to an hour. Look up a new name, or wait.
- The lookup times out. The spoke's network ACL or security group does not allow UDP 53 to the hub's resolver addresses.
- A binding fails when it finishes too quickly. IBM says to wait longer than 6 minutes between binding changes. None failed here.
- A spoke keeps its old resolver. Renew the lease, or restart the network service.
- Deleting the hub's resolver. IBM says you cannot disable or delete it while it is in use.

## Next steps

Series 8 builds routing and firewalls. To undo this chapter, in this order:

```sh
ibmcloud is vpc-update vpct-prod --dns-resolver-type system
ibmcloud is vpc-update vpct-dev --dns-resolver-type system
ibmcloud is vpc-dns-resolution-binding-delete vpct-prod vpct-prod-dns-binding -f
ibmcloud is vpc-dns-resolution-binding-delete vpct-dev vpct-dev-dns-binding -f
ibmcloud is vpc-update vpct-shared --dns-enable-hub false
ibmcloud iam authorization-policy-delete <policy-id> -f
```

```text
$ ibmcloud is vpc-update vpct-prod --dns-resolver-type system
DNS Resolver Type                              system
$ ibmcloud is vpc-update vpct-dev --dns-resolver-type system
DNS Resolver Type                              system
$ ibmcloud is vpc-dns-resolution-binding-delete vpct-prod vpct-prod-dns-binding -f
Deleting DNS resolution binding vpct-prod-dns-binding from vpc vpct-prod under account <redacted> as user <redacted>...
OK
DNS resolution binding vpct-prod-dns-binding is deleted.
$ ibmcloud is vpc-dns-resolution-binding-delete vpct-dev vpct-dev-dns-binding -f
Deleting DNS resolution binding vpct-dev-dns-binding from vpc vpct-dev under account <redacted> as user <redacted>...
OK
DNS resolution binding vpct-dev-dns-binding is deleted.
(bindings gone after 14s)
$ ibmcloud is vpc-update vpct-shared --dns-enable-hub false
DNS Hub                                        false
$ ibmcloud iam authorization-policy-delete <policy-id> -f   (twice)
Deleting authorization policy 0000018a-0000-4000-8000-00000000018a under account <redacted>...
OK
Authorization policy 0000018a-0000-4000-8000-00000000018a is deleted successfully
Deleting authorization policy 0000018b-0000-4000-8000-00000000018b under account <redacted>...
OK
Authorization policy 0000018b-0000-4000-8000-00000000018b is deleted successfully
```
<!-- ev: s6 -->

The bindings were gone about 14 seconds after the deletes, and the hub switch went off straight after. Also delete the record, and remove the ACL and security group rules you added.

## Where these come from

- [DNS sharing planning considerations](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-planning-considerations): the limits and the authorization.
- [Establishing service-to-service authorization](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-s2s-auth): the authorization policy and the policy file for one VPC.
- [Creating and deleting a DNS resolution binding](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-resolution-bindings): the binding command.
- [Setting the DNS resolver type](https://cloud.ibm.com/docs/vpc?topic=vpc-configure-dns-resolver) and [Enabling a VPC as a DNS hub](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-configure-hub): IBM's pages whose CLI example uses the wrong command (chapter 57).
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `vpc-update` with `--dns-enable-hub`, `--dns-resolver-type delegated` and `--delegate-to-vpc`.
