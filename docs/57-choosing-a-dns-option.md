# Choosing a DNS option for IBM Cloud VPC servers
<!-- evidence: cited -->
<!-- style: v1 -->

Compare Cloud Internet Services, DNS Services, custom resolvers and DNS sharing to pick a DNS option, and see which IBM examples use a wrong command.

This is chapter 57 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter of series 5, Load balancing and DNS. It has no steps. Chapters 54 and 55 built a private zone and a custom resolver. Chapter 78 builds DNS sharing. This chapter puts all four beside each other.

![Cloud Internet Services answers for public domains. In a VPC, a server's queries go to a custom resolver and DNS Services holds the private zone. DNS sharing lets a second VPC use that zone.](images/57/dns-options.drawio.svg)

[Download the diagram](images/57/dns-options.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows where each of the four DNS options answers.

1. Cloud Internet Services answers for public domains.
2. DNS Services holds private zones that resolve only on IBM Cloud.
3. A custom resolver forwards the queries a VPC sends.
4. DNS sharing lets a second VPC use the first VPC's zone and resolver.

## Terms used in this tutorial

- **Cloud Internet Services (CIS)**: IBM's public, global service for internet-facing domains. IBM describes it as a reverse proxy with DNS, global load balancing, a web application firewall and a content delivery network.
- **DNS Services**: IBM Cloud's private DNS. Its zones resolve only on IBM Cloud, and only from permitted networks.
- **Custom resolver**: a resolver that DNS Services runs in your VPC subnets. It forwards queries to and from resolvers outside IBM Cloud.
- **DNS hub**: a VPC that other VPCs share their DNS with.
- **DNS-shared VPC**: a VPC with a DNS resolution binding to a hub. This chapter calls it a spoke.
- **DNS resolution binding**: the link from a spoke to its hub.
- **Resolver type**: the setting on a VPC that says where its servers get DNS server addresses. The values are `system`, `manual` and `delegated`.

## The four options

How the four compare:

| | Cloud Internet Services | DNS Services private zone | Custom resolver | DNS sharing |
|---|---|---|---|---|
| Who can resolve the name | Anyone on the internet | Servers in permitted VPCs | Servers in the VPC, and on-premises resolvers that forward to it | Spokes, through the hub's custom resolver |
| What it holds | Your public domain's records | Private records you create | Forwarding rules, no records | A binding and a resolver type |
| Where it runs | Public, multitenant, global | IBM Cloud only | Subnets in your VPC | Same region only |
| Chapter | Not built | 54 | 55 | 78 |

Cloud Internet Services is not built in this series. The lab has no public domain.

## Which option answers which question

- **A name the internet must resolve, with protection in front of it**: Cloud Internet Services. IBM lists DDoS protection, a web application firewall, rate limiting, a content delivery network and global load balancing.
- **A name only your VPCs must resolve**: a DNS Services private zone, with each VPC added as a permitted network.
- **A name on an on-premises resolver that servers in a VPC must resolve**: a custom resolver with a forwarding rule.
- **A name in your VPC that on-premises servers must resolve**: a custom resolver, which IBM says also lets on-premises resolvers resolve VPC names.
- **Many VPCs that must use one resolver**: DNS sharing. The spokes use the hub's custom resolver.

## Cloud Internet Services and DNS Services

The two services answer different audiences.

Cloud Internet Services is public. IBM describes it as "a public, global, multitenant service offered in partnership with Cloudflare". Proxied traffic goes to Cloudflare's network, not to your origin directly. Setup starts with a domain you own at a registrar. In a full setup the registrar's name servers point to Cloud Internet Services. In a partial setup you keep your DNS provider and route chosen subdomains with CNAME records.

DNS Services is private. IBM says its private zones "are resolvable only on IBM Cloud, and only from explicitly permitted networks in an account". Its resolvers also answer public names that are not in a private zone. When DHCP is on, a server receives the resolvers `161.26.0.7` and `161.26.0.8`.

## What DNS sharing does

DNS sharing makes one VPC, the hub, the place where other VPCs get their DNS from. IBM's pages describe it for virtual private endpoint gateways and also for resolution through a custom resolver. The order is:

1. Enable the hub on one VPC. Its resolver type must be `system` or `manual`.
2. Run a custom resolver in the hub. IBM says the spoke needs it to use the hub's DNS servers.
3. Create an IAM service-to-service authorization that gives the spoke the `DNSBindingConnector` role on the hub VPC. IBM's binding page requires it in the same account and across accounts. IBM's hub page mentions it only for DNS sharing across accounts.
4. Create a DNS resolution binding from each spoke. Only the spoke can start it.
5. Set each spoke's resolver type to `delegated`, pointing at the hub. The spoke's own hub setting must be off.

The limits IBM states:

- The hub and the spokes must be in the same region.
- A spoke can have one binding, so it has one hub.
- A hub cannot have a binding of its own. You cannot disable the hub, or delete it, while it has bindings.
- A spoke whose resolver type is `delegated` cannot delete its binding. Set the type to `system` or `manual` first.
- IBM does not manage or check connectivity between the hub and the spokes.
- Binding operations that finish in under 5 minutes can fail. IBM says to make them take longer than 6 minutes.

If the custom resolver in the hub changes its addresses, IBM says the change reaches the delegated spokes automatically.

## Where IBM's pages use the wrong command

IBM's pages and IBM's VPC CLI reference disagree. This chapter follows the reference.

| IBM page | What the page shows | What the CLI reference says |
|---|---|---|
| [Setting the DNS resolver type](https://cloud.ibm.com/docs/vpc?topic=vpc-configure-dns-resolver) | `ibmcloud is vpc-create my-cli-vpc ... --dns-resolver-type delegate` | `vpc-create` accepts `manual` and `system`. `vpc-update` accepts `delegated`, with `--delegate-to-vpc` required. |
| [Enabling a VPC as a DNS hub](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-configure-hub) | `ibmcloud is vpc-create my-cli-vpc --dns-enable-hub true` to enable an existing VPC | `vpc-create` makes a new VPC. `vpc-update VPC --dns-enable-hub true` changes an existing one. |

The first page also contradicts itself. Its later examples use `--dns-resolver-type delegated` with `--delegate-to-vpc`, and its API example uses `delegated`. Only its `vpc-create` example says `delegate`.

The commands the reference gives:

```sh
ibmcloud is vpc-update HUB_VPC --dns-enable-hub true
ibmcloud is vpc-dns-resolution-binding-create SPOKE_VPC --target-vpc HUB_VPC
ibmcloud is vpc-update SPOKE_VPC --dns-resolver-type delegated --delegate-to-vpc HUB_VPC
```

Chapter 78 runs them.

## Next steps

Nothing to clean up. Series 5 is complete. Next is series 6, Private access and security, which starts with chapter 60, virtual private endpoints.

## Where these come from

- [Getting started with IBM Cloud Internet Services](https://cloud.ibm.com/docs/cis?topic=cis-getting-started): the three benefits, full and partial setup.
- [Learning about CIS architecture and workload isolation](https://cloud.ibm.com/docs/cis?topic=cis-compute-isolation): public, global, multitenant, Cloudflare.
- [Getting started with IBM Cloud DNS Services](https://cloud.ibm.com/docs/dns-svcs?topic=dns-svcs-getting-started): private zones, permitted networks, the resolver addresses.
- [Working with custom resolvers](https://cloud.ibm.com/docs/dns-svcs?topic=dns-svcs-custom-resolver): forwarding both ways, high availability by default.
- [DNS sharing planning considerations](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-planning-considerations): the limits, the authorization, the timing rule.
- [Creating and deleting a DNS resolution binding](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-resolution-bindings): the prerequisites and the binding command.
- [Setting the DNS resolver type](https://cloud.ibm.com/docs/vpc?topic=vpc-configure-dns-resolver) and [Enabling a VPC as a DNS hub](https://cloud.ibm.com/docs/vpc?topic=vpc-vpe-dns-sharing-configure-hub): the two pages with the wrong command.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `vpc-create`, `vpc-update` and the binding commands.
