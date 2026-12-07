# Mapping VMware vSphere and NSX terms to IBM Cloud VPC
<!-- evidence: none -->
<!-- style: v1 -->

Find the IBM Cloud VPC term that is closest to each vSphere and NSX term, and see where the two models differ enough that the closest term misleads.

This is the third introductory chapter of the series on building a hub-and-spoke IBM Cloud VPC estate. The readers are VMware administrators. This chapter is an approximate mapping, for orientation. It is not an IBM comparison. IBM's own VMware migration pages are the source for any decision.

![Four VMware vSphere and NSX terms, each joined to the IBM Cloud VPC term that is closest to it.](images/02/vmware-to-vpc.drawio.svg)

[Download the diagram](images/02/vmware-to-vpc.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows four of the mappings in the table, as an approximate mapping for orientation.

1. A virtual machine maps to a virtual server instance.
2. An NSX distributed firewall maps to a security group.
3. A port group or VLAN maps to a subnet.
4. A datastore or vSAN maps to a block storage volume.

## Terms used in this tutorial

- **vSphere**: VMware's server virtualization platform.
- **NSX**: VMware's network virtualization and security platform.
- **VPC**: IBM Cloud's virtual private cloud, a software-defined network in one region.
- **Zone**: a separate data centre inside an IBM Cloud region.

## The map

Closest term, with the difference that matters. The mapping is approximate:

| VMware term | IBM Cloud VPC term | The difference |
|---|---|---|
| Datacenter or cluster | Region and zone | A VPC spans the zones of one region. Zones are separate data centres. |
| Virtual machine | Virtual server instance (server) | A server is made from an image and a profile (chapters 25 and 30) |
| VM template | Image and instance template | Chapters 32 and 36 |
| Resource pool, cluster | Instance group, placement group | An instance group repairs and scales (chapters 33 and 37) |
| vMotion | Live migration, run by IBM | IBM moves a running server during host maintenance, with a pause of about 10 seconds and no notice. It needs no action from you (chapter 38) |
| DRS, HA | Instance group, host failure policy | Chapters 37 and 38 |
| Datastore, vSAN | Block storage volume, file share | A volume is a network disk of a profile (chapter 41) |
| VMDK | Boot and data volumes | Chapter 41 |
| Snapshot | Snapshot, and Backup for VPC | A VPC snapshot is of one volume. A consistency group takes several volumes of one server together (chapter 43) |
| Content library | Custom images in Object Storage | Chapter 32 |
| Port group, VLAN | Subnet | A subnet lives in one zone (chapter 21) |
| Distributed switch, NSX segment | VPC and its subnets | Chapter 20 and chapter 21 |
| NSX Tier-0 or Tier-1 router | Route table, Transit Gateway | Custom routes and ingress tables (chapters 80 to 82) |
| NSX distributed firewall | Security group | Applied to a network interface (chapter 23) |
| NSX gateway firewall | Network ACL, and a virtual firewall | An ACL applies to a subnet and has no state; a FortiGate does inspection (chapter 83) |
| NSX load balancer | Load balancer for VPC | Application and network, chapters 50 to 53 |
| NAT | Public gateway, floating IP | Chapter 28 |
| VPN | VPN gateway | Chapters 71 and 72 |
| DNS service | DNS Services | Chapters 54 and 55 |
| vCenter tags | Tags and access tags | User tags and access tags do different jobs (chapter 11) |
| vCenter roles and permissions | IAM access groups and policies | Chapters 11 and 12 |
| vRealize, Aria Automation | Terraform and Schematics | Chapters 14 and 15 |
| Site Recovery Manager | Snapshots, replicas, Backup and Recovery, a recovery region | Series 4 and chapters 91 to 94 |

## Where the closest term misleads

The chapters named give the sources:

- **A security group is attached to an interface. A network ACL is attached to a subnet.** They are not one firewall (chapters 22 and 23).
- **A server's primary address is a reserved IP**, and you can fix it (chapter 26).
- **A snapshot, an image and a file share are regional objects.** Moving one to another region takes a copy (chapters 32, 43 and 45).
- **A virtual firewall routes traffic with the help of routes and IP spoofing** (chapters 85 and 88).

## Next steps

Chapter 10 starts the build with the CLI and API keys.

## Where these come from

This chapter is a mapping for orientation, written for readers who know vSphere. The IBM chapters it points to give the sources for each VPC statement. IBM's pages on migrating VMware workloads are the place to check a decision.
