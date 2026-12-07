# Choosing a bare metal server instead of a virtual server
<!-- evidence: cited -->
<!-- style: v1 -->

Compare bare metal servers with virtual servers in IBM Cloud VPC, see how their network interfaces differ, and decide which one a workload needs.

This is chapter 35 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It has no steps. Every server so far has been a virtual server. A bare metal server is a whole physical machine in the same VPC, with its own interface types and its own lifecycle rules.

![A virtual server connects through a virtual network interface and a bare metal server connects through a PCI interface with VLAN interfaces, both in one subnet of one VPC zone.](images/35/bare-metal-or-virtual.drawio.svg)

[Download the diagram](images/35/bare-metal-or-virtual.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows how the network interfaces of the two server types differ.

1. A virtual server runs on a hypervisor IBM manages and uses a virtual network interface.
2. A bare metal server is a whole physical machine and uses a PCI interface, with VLAN interfaces on top.

## Terms used in this tutorial

- **Bare metal server**: a physical server provisioned in a VPC and used by one account. It has no hypervisor from IBM.
- **PCI interface**: a physical network interface on a bare metal server.
- **VLAN interface**: a virtual interface tied to a PCI interface by a VLAN ID. It tags the traffic that leaves through it.
- **Floatable**: a setting on a VLAN interface that lets it move between bare metal servers, for VMware vMotion.
- **Virtual IP (VIP)**: a secondary address that can move between interfaces for active-passive high availability.

## Bare metal or virtual

How the two compare, from IBM's pages:

| | Virtual server | Bare metal server |
|---|---|---|
| What you get | A virtual machine on a hypervisor IBM manages | A whole physical server |
| Resources shared with other accounts | CPU, memory and processes can be shared across IBM's hypervisor | Not shared |
| Pick it for | Most workloads | Installing a hypervisor, real-time workloads that use physical cores, full memory bandwidth or local storage |
| Power off | Stop and start. Billing is suspended, except for servers on dedicated hosts. Storage keeps billing | Power off and on. The data stays, and billing continues. Suspending billing is not supported |
| Network speed | Profile bandwidth cap | 10 to 200 Gbps, shared across interfaces. 200 Gbps only on Intel Sapphire Rapids profiles |
| Number of servers | Account quotas | At most 25 per account |
| Your duty | The operating system | The operating system, including patches. IBM says servers with a floating IP are internet-facing |

IBM says a bare metal server is provisioned in 10 minutes or less when resources are available. Bare metal profiles come in balanced, memory and compute families, with or without secondary NVMe drives.

## How the network differs

Bare metal servers use the same VPC networking: subnets, security groups, network ACLs and floating IPs. The differences are in the interfaces.

| | Virtual server | Bare metal server |
|---|---|---|
| Interface types | Network attachment with a virtual network interface (chapter 25) | PCI and VLAN interfaces |
| How many | Up to five on 2 to 16 vCPUs | Up to 8 PCI interfaces. At most 25 interfaces in total, 128 through the CLI or API |
| Add or remove an interface | While running | PCI interfaces only while the server is stopped |
| Security groups | On the interface | On both PCI and VLAN interfaces. A VLAN interface can have rules that differ from its PCI interface |
| Floating IPs per interface | One | More than one, when IP spoofing and infrastructure NAT are both off |
| MAC address | IBM's. MAC spoofing is dropped | IBM learns a custom MAC address |

Each bare metal interface is backed by two physical ports on the top-of-rack switch, and IBM manages the aggregation, so you do not need two interfaces for redundancy. DHCP does not work with a custom MAC address, so use a static IP. On Linux you create a VLAN interface in the guest with a `macvlan` or equivalent.

On a bare metal server in a VMware environment, a PCI interface is an uplink on a vSwitch and a VLAN interface is a virtual network adapter. Traffic between VLAN interfaces with the same VLAN ID on the same server is switched inside the server and never reaches the VPC, so security group rules do not apply to it. To apply rules, use different VLAN IDs.

Two roles matter: `Bare Metal Advanced Network Operator` changes IP spoofing and infrastructure NAT on bare metal interfaces, and `Bare Metal Console Administrator` opens the ESXi console.

## Other options

Which compute to use:

| Option | When to pick it |
|---|---|
| Virtual server on shared hosts (chapters 25 to 33) | Most workloads |
| Virtual server on a dedicated host (chapter 34) | A single-tenant host, with virtual servers on it |
| Bare metal server (this chapter) | A hypervisor of your own, or hardware-level control |
| VMware or OpenShift Virtualization | Other series of this curriculum cover virtual machines on bare metal |

## Where IBM's pages disagree

- **Multiple floating IPs.** IBM's bare metal networking page says to associate several floating IPs with an interface "make sure that both Allow IP spoofing and Enable infrastructure NAT are disabled". IBM's virtual network interface page says an interface "that allows IP spoofing and has infrastructure NAT disabled" can have multiple floating IPs. The first requires IP spoofing off; the second requires it on. The same networking page also says IP spoofing "must be turned off if Enable infrastructure NAT is turned off".

## Next steps

Nothing to clean up: this chapter built nothing.

Next is chapter 36, instance templates.

## Where these come from

- [About Bare Metal Servers for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-about-bare-metal-servers): when to choose bare metal, lifecycle and billing differences, key features.
- [Planning for Bare Metal Servers on VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-planning-for-bare-metal-servers): the 25-server limit, bandwidth, roles.
- [Networking overview for Bare Metal Servers on VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-bare-metal-servers-network): PCI and VLAN interfaces, limits, MAC learning, floating IPs.
- [About virtual network interfaces](https://cloud.ibm.com/docs/vpc?topic=vpc-vni-about): the floating IP rule for virtual network interfaces.
- [Why can't I add more than 5 network interfaces to my virtual server instance?](https://cloud.ibm.com/docs/vpc?topic=vpc-error-above-5-network-interfaces): the five-interface limit and the 17 vCPU exception.
