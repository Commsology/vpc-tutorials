# Choosing block and file storage profiles in IBM VPC
<!-- evidence: cited -->
<!-- style: v1 -->

Compare the Block Storage and File Storage profiles in IBM Cloud VPC, see which are retired or restricted, and choose storage for the estate's app tier.

This is chapter 40 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the first chapter of series 4, Storage and backup. It has no steps. Chapters 41 to 46 build block volumes, encryption, snapshots, backups, file shares and Object Storage. This chapter says which profile each of them uses and why.

![Two servers in one zone of vpct-prod. A Block Storage volume attaches to one server, and a File Storage share is mounted by both.](images/40/block-and-file-storage.drawio.svg)

[Download the diagram](images/40/block-and-file-storage.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows how the two storage types attach to servers.

1. A Block Storage volume attaches to one server.
2. A File Storage share is mounted by many servers.
3. The profile of each sets its IOPS and throughput.

## Terms used in this tutorial

- **Block Storage volume**: a disk that attaches to one server. A boot volume holds the operating system. A data volume holds data.
- **Volume profile**: the performance class of a volume: how its IOPS and throughput are set.
- **IOPS**: input and output operations per second.
- **File share**: a shared folder reached over NFS by many servers at once.
- **Share profile**: the performance class of a file share. `dp2` is the current zonal profile.
- **Mount target**: a network endpoint in the VPC through which servers mount a file share.
- **Access mode**: how a mount target decides who may use it. The current mode is security groups.

## Block Storage profiles

IBM groups volume profiles in three families:

| Family | Profile | Capacity (GB) | IOPS | Max throughput | Who can use it |
|---|---|---|---|---|---|
| Tiered | `general-purpose` | 10 to 16,000 | 3 per GB | 670 MBps | Every customer, every region |
| Tiered | `5iops-tier` | 10 to 9,600 | 5 per GB | 768 MBps | Every customer, every region |
| Tiered | `10iops-tier` | 10 to 4,800 | 10 per GB | 1,024 MBps | Every customer, every region |
| Custom | `custom` | 10 to 16,000 | 100 to 48,000, set by you within a range for the size | 1,024 MBps | Every customer, every region |
| Defined performance | `sdp` | 1 to 32,000 | up to 64,000, set independently of size | 1,024 MBps | Allowlisted accounts only |

Tiered volumes start at 3,000 IOPS and scale up with capacity to 48,000. IBM says you cannot set the IOPS of a tiered volume, but you can change the volume to another tiered profile. `sdp` is the second generation. The tiered and custom profiles are the first generation.

IBM says `sdp` is for allowlisted accounts. To see whether yours can use it, run `ibmcloud is volume-profiles`, which lists the profiles the account sees, and try to create a small volume with `ibmcloud is volume-create <name> sdp <zone> --capacity 10`. Delete the volume afterwards.

A 10 GB `sdp` data volume was attached to a running `bx2-2x8` server. The attachment reached `attached`, and the volume showed `Storage Generation 2`, 3,000 IOPS and 1,000 MBps. A snapshot of the volume was created and also showed `Storage Generation 2`. A new `sdp` volume was created from that snapshot, in the same zone and in another zone. These operations were refused:

| Operation | Result |
|---|---|
| Create a `general-purpose` volume from an `sdp` snapshot | `volume_not_implemented` |
| Create an `sdp` volume from a snapshot of a first-generation boot volume | `volume_not_implemented` |
| Create a snapshot consistency group of an `sdp` volume and a first-generation boot volume | `snapshot_consistency_groups_different_profile_not_supported` |

A snapshot consistency group of one `sdp` volume was created. A data volume attached with auto-delete on was deleted with the server.

Which volume profile suits which server profile, from IBM:

| Volume profile | Server profile family |
|---|---|
| 3 IOPS per GB | Balanced, for common workloads |
| 5 IOPS per GB | Compute, for intensive CPU demands |
| 10 IOPS per GB | Memory, for memory-intensive workloads |

What can change on a live volume:

| | Tiered | Custom | `sdp` |
|---|---|---|---|
| Capacity | While attached to a running server | While attached to a running server | Attached or unattached |
| IOPS | Change the tier | While attached to a running server | Attached or unattached |
| Throughput | Not adjustable | Not adjustable | Adjustable |

Boot volumes are created with `general-purpose` at 100 GB by default from the CLI or API. A boot volume can grow to 250 GB on first-generation profiles and to 32,000 GB on `sdp`. Boot volume IOPS are never reduced to less than 3,000. Secure boot is not supported for boot volumes on `sdp`.

To exceed 48,000 IOPS, attach the volume to a server with a 3rd generation instance profile.

## File Storage profiles and access

| | Zonal share | Regional share |
|---|---|---|
| Profile | `dp2` | `rfs` |
| Availability | In one zone | In all zones of the region |
| Who can use it | No special access needed | Customers with special access (preview) |
| Minimum capacity | 10 GB | 1 GB |
| Largest capacity | 32,000 GB | 32,000 GB |
| Performance you set | IOPS, up or down | Bandwidth |
| Largest file | No limit | 1 TB |
| Replication | To another zone, or another region in the same account | None yet across regions. Not needed across zones |
| Encryption in transit | IPsec | stunnel (TLS) |

Other facts about both:

- Servers mount a share over NFS version 4.1 or higher. Windows is not supported.
- A share is encrypted at rest with IBM-managed keys by default. A customer root key can replace them when the share is created. The choice cannot change afterwards.
- You cannot change a share's profile after creation. You cannot convert a zonal share to a regional one, or the reverse.
- A mount target needs a virtual network interface and a security group. The security group must allow inbound NFS (TCP) from the servers that mount the share.
- Snapshots work only on shares in security group access mode. You cannot snapshot a replica.
- At most 256 hosts per zone per VPC can mount one share. A region holds at most 300 shares.

## What is being retired

| What | Date | What to do |
|---|---|---|
| File share profiles `general-purpose`, `5-iops`, `10-iops` and `custom` (from the zonal beta) | End of support 6 May 2027 | Switch to `dp2` |
| The `vpc` access mode of a mount target | End of support 6 May 2027 | Update to the security group mode |
| Hyper Protect Crypto Services keys | Existing instances usable until 20 March 2027 | Migrate keys to a Dedicated Key Protect instance |

As of 6 June 2026, security groups is the only access mode IBM offers for a new mount target. Cross-zone mounting, sharing with other accounts and snapshots do not work on a share in the older `vpc` mode.

## Other options

Which storage for the estate:

| Need | Choice in this series | Chapter |
|---|---|---|
| App server data disk | `general-purpose` volume (the `sdp` profile needs an allowlisted account) | 41 |
| Encrypted volumes | A volume encrypted with a key you own | 42 |
| Consistent copies of several volumes | Snapshots and consistency groups | 43 |
| Scheduled backups by tag | VPC Backup | 44 |
| Shared files for the app tier | A zonal `dp2` file share with a replica in us-south | 45 |
| Backups and logs outside the VPC | Object Storage | 46 |

## Where IBM's pages disagree

- **The `sdp` IOPS floor.** The profile table on IBM's Block Storage profiles page gives `sdp` IOPS as 100 to 64,000. The detailed table on the same page gives a minimum of 3,000 IOPS at every size.
- **The `sdp` boot capacity.** The page's CLI example gives a boot capacity of 1 to 32,000 GB and the boot volume section gives up to 32,000 GB. The API section of the same page says the `sdp` boot capacity range is 10 GB to 250 GB.

## Next steps

Nothing to clean up: this chapter built nothing.

Next is chapter 41, block volumes.

## Where these come from

- [Block Storage for VPC profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-block-storage-profiles): profile families and tables, boot volumes, the server profile relationship.
- [About File Storage for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-file-storage-vpc-about): file share profiles, access mode, limits, retirement dates.
