# Adding and growing data volumes on VPC servers
<!-- evidence: executed -->
<!-- style: v1 -->

Create a data volume for each app server, attach it, format and mount it in the guest, then grow the volume while the server keeps running.

This is chapter 41 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 40 ends. The two app servers `vpct-prod-app-z1-01` and `vpct-prod-app-z1-02` from chapter 33 each get one 10 GB data volume with the `general-purpose` profile.

By the end you can do five things:

- Create a Block Storage volume in a named resource group.
- Attach it to a running server.
- Format and mount it in the guest.
- Increase its capacity without stopping the server.
- Detach and delete it.

![The VPC vpct-prod in region us-east, zone us-east-1. The app server vpct-prod-app-z1-01 gets a new data volume, vpct-prod-app-z1-01-data1, grown to 20 GB. The app server vpct-prod-app-z1-02 has no data volume at the end of the chapter.](images/41/data-volume.drawio.svg)

[Download the diagram](images/41/data-volume.drawio.svg) to open and edit it in draw.io.

The diagram shows `vpct-prod` at the end of this chapter. Grey labels were built in earlier chapters; bold labels are created here.

1. The data volume `vpct-prod-app-z1-01-data1` is created with 10 GB and grown to 20 GB while the server runs.
2. The attachment `vpct-prod-app-z1-01-data1-att` joins the volume to `vpct-prod-app-z1-01`. Its auto-delete setting is true, so deleting the server deletes the volume. Server `vpct-prod-app-z1-02` gets a volume only for Step 7, which detaches and deletes it.

## Terms used in this tutorial

- **Data volume**: a block volume attached to a server in addition to its boot volume.
- **Volume attachment**: the link between a volume and a server. It has its own name and an auto-delete setting.
- **Auto-delete**: when true, deleting the server also deletes the volume.
- **File system**: the structure the guest writes onto a volume so that it can store files. A new volume has none.

## Before you begin

- Chapter 33 done, with both app servers running, and chapter 27 done, with the bastion running and `vpct-prod-maint-sg` in place.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Data volume, server 01 | `vpct-prod-app-z1-01-data1` |
| Its attachment | `vpct-prod-app-z1-01-data1-att` |
| Data volume, server 02 | `vpct-prod-app-z1-02-data1` |
| Its attachment | `vpct-prod-app-z1-02-data1-att` |

## Other options

Which volume profile for a data disk (chapter 40 has the table):

| Option | When to pick it | Notes |
|---|---|---|
| `general-purpose` (this chapter) | Balanced servers such as `bx2-2x8` | 3 IOPS per GB. Open to every customer. The 10 GB and the 20 GB volume of this chapter both show 3000 IOPS |
| `5iops-tier`, `10iops-tier` | Compute or memory servers | 5 and 10 IOPS per GB |
| `custom` | A set IOPS that no tier gives | IOPS limited by size |
| `sdp` | Capacity and IOPS set apart from each other | Allowlisted accounts only |

## Step 1: Create the volumes

```sh
for n in 01 02; do
  ibmcloud is volume-create vpct-prod-app-z1-$n-data1 general-purpose us-east-1 --capacity 10 \
    --resource-group-name vpct-lab \
    --tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:41"
done
```

```text
Creating volume vpct-prod-app-z1-01-data1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                     r014-000000a2-0000-4000-8000-0000000000a2
Name                                   vpct-prod-app-z1-01-data1
CRN                                    crn:v1:bluemix:public:is:us-east-1:a/<redacted>::volume:r014-000000a2-0000-4000-8000-0000000000a2
Status                                 pending
Attachment state                       unattached
Capacity                               10
IOPS                                   3000
Bandwidth(Mbps)                        393
Profile                                general-purpose
Encryption key                         -
Encryption                             provider_managed
Resource group                         vpct-lab
Created                                2026-10-30T07:56:35+00:00
Zone                                   us-east-1
Health State                           inapplicable
Volume Attachment Instance Reference   -
Active                                 false
Adjustable IOPS                        false
Adjustable Capacity States             attached
Busy                                   false
Tags                                   chapter:41,owner:<your-user-name>,project:vpc-tutorials,series:4
Storage Generation                     1
Creating volume vpct-prod-app-z1-02-data1 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                     r014-000000a3-0000-4000-8000-0000000000a3
Name                                   vpct-prod-app-z1-02-data1
CRN                                    crn:v1:bluemix:public:is:us-east-1:a/<redacted>::volume:r014-000000a3-0000-4000-8000-0000000000a3
Status                                 pending
Attachment state                       unattached
Capacity                               10
IOPS                                   3000
Bandwidth(Mbps)                        393
Profile                                general-purpose
Encryption key                         -
Encryption                             provider_managed
Resource group                         vpct-lab
Created                                2026-10-30T07:56:44+00:00
Zone                                   us-east-1
Health State                           inapplicable
Volume Attachment Instance Reference   -
Active                                 false
Adjustable IOPS                        false
Adjustable Capacity States             attached
Busy                                   false
Tags                                   chapter:41,owner:<your-user-name>,project:vpc-tutorials,series:4
Storage Generation                     1
```
<!-- ev: vol -->

## Step 2: Attach them

```sh
for n in 01 02; do
  ibmcloud is instance-volume-attachment-add vpct-prod-app-z1-$n-data1-att vpct-prod-app-z1-$n vpct-prod-app-z1-$n-data1 --auto-delete true
done
ibmcloud is instance-volume-attachments vpct-prod-app-z1-01
```

```text
Creating volume attachment vpct-prod-app-z1-01-data1-att for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...

ID                0757-000000a4-0000-4000-8000-0000000000a4
Name              vpct-prod-app-z1-01-data1-att
Volume            ID                                          Name
                  r014-000000a2-0000-4000-8000-0000000000a2   vpct-prod-app-z1-01-data1

Status            attaching
Bandwidth(Mbps)   393
Type              data
Device            -
Auto delete       true
Created           2026-10-30T07:56:52+00:00
Creating volume attachment vpct-prod-app-z1-02-data1-att for instance vpct-prod-app-z1-02 under account <redacted> as user <redacted>...

ID                0757-000000a5-0000-4000-8000-0000000000a5
Name              vpct-prod-app-z1-02-data1-att
Volume            ID                                          Name
                  r014-000000a3-0000-4000-8000-0000000000a3   vpct-prod-app-z1-02-data1

Status            attaching
Bandwidth(Mbps)   393
Type              data
Device            -
Auto delete       true
Created           2026-10-30T07:56:54+00:00
Listing volume attachments of instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
ID                                          Name                            Volume                         Status     Type   Device                                            Auto delete
0757-000000a4-0000-4000-8000-0000000000a4   vpct-prod-app-z1-01-data1-att   vpct-prod-app-z1-01-data1      attached   data   0757-000000a4-0000-4000-8000-0000000000a4-9t8b6   true
0757-000000a6-0000-4000-8000-0000000000a6   vpct-prod-app-z1-01-boot        vpct-prod-app-z1-01-boot-vol   attached   boot   0757-000000a6-0000-4000-8000-0000000000a6-x8tkv   true
```
<!-- ev: attach -->

The volume and the server must be in the same zone. Both are in us-east-1.

## Step 3: Open the maintenance path

The app servers have no public address. Join server 01 to the maintenance group from chapter 27 and connect through the bastion:

```sh
ibmcloud is security-group-target-add vpct-prod-maint-sg vpct-prod-app-z1-01-vni0 --trt virtual_network_interface --vpc vpct-prod
BASTION=$(ibmcloud is floating-ip vpct-prod-bastion-z1-01-fip --output json | jq -r .address)
APP1=$(ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address')
ssh -J ubuntu@$BASTION ubuntu@$APP1
```

```text
$ ibmcloud is security-group-target-add vpct-prod-maint-sg vpct-prod-app-z1-01-vni0 --trt virtual_network_interface --vpc vpct-prod
Adding target vpct-prod-app-z1-01-vni0 for security group vpct-prod-maint-sg under account <redacted> as user <redacted>...
Name            vpct-prod-app-z1-01-vni0
Resource type   virtual_network_interface
$ ssh -J ubuntu@$BASTION ubuntu@$APP1 hostname
vpct-prod-app-z1-01
```
<!-- ev: maint -->

## Step 4: Format and mount the volume

On the server, find the new disk. It is the disk with no partitions and 10 GB of size:

```sh
lsblk
```

```text
$ lsblk
NAME    MAJ:MIN RM  SIZE RO TYPE MOUNTPOINTS
vda     253:0    0  100G  0 disk 
├─vda1  253:1    0 98.9G  0 part /
├─vda13 253:13   0 1023M  0 part /boot
├─vda14 253:14   0    4M  0 part 
└─vda15 253:15   0  106M  0 part /boot/efi
vdb     253:16   0  366K  0 disk 
vdc     253:32   0   44K  0 disk 
vdd     253:48   0   10G  0 disk 
```
<!-- ev: lsblk -->

The data disk is the one that is 10 GB with no partitions. Do not take the first disk after the boot disk: on this image `vdb` and `vdc` are small configuration disks (366K and 44K), and the 10 GB data disk is `vdd`. Formatting a configuration disk would overwrite it. Set `DEV` to the data disk's device name, then create a file system, mount the disk and write a file:

```sh
DEV=/dev/vdd
sudo mkfs.ext4 $DEV
sudo mkdir /data
sudo mount $DEV /data
echo "vpct-prod-app-z1-01 data1" | sudo tee /data/hello.txt
df -h /data
```

```text
$ DEV=/dev/vdd
$ sudo mkfs.ext4 $DEV
$ sudo mkdir /data
$ sudo mount $DEV /data
$ echo "vpct-prod-app-z1-01 data1" | sudo tee /data/hello.txt
$ df -h /data
Discarding device blocks:       0/2621440               done                            
Creating filesystem with 2621440 4k blocks and 655360 inodes
Filesystem UUID: 000000a7-0000-4000-8000-0000000000a7
Superblock backups stored on blocks: 
	32768, 98304, 163840, 229376, 294912, 819200, 884736, 1605632

Allocating group tables:  0/80     done                            
mke2fs 1.47.2 (1-Jan-2025)
Writing inode tables:  0/80     done                            
Creating journal (16384 blocks): done
Writing superblocks and filesystem accounting information:  0/80     done

vpct-prod-app-z1-01 data1
Filesystem      Size  Used Avail Use% Mounted on
/dev/vdd        9.8G  2.1M  9.3G   1% /data
```
<!-- ev: mkfs -->

A mount made this way does not survive a reboot. To keep it, add the volume's UUID (from `sudo blkid $DEV`) to `/etc/fstab` with the `nofail` option.

## Step 5: Grow the volume while the server runs

Leave the session open and, from your machine, raise the capacity to 20 GB:

```sh
ibmcloud is volume-update vpct-prod-app-z1-01-data1 --capacity 20
ibmcloud is volume vpct-prod-app-z1-01-data1 | grep -E '^(Capacity|IOPS|Status)'
```

```text
Updating volume vpct-prod-app-z1-01-data1 under account <redacted> as user <redacted>...

ID                                     r014-000000a2-0000-4000-8000-0000000000a2
Name                                   vpct-prod-app-z1-01-data1
CRN                                    crn:v1:bluemix:public:is:us-east-1:a/<redacted>::volume:r014-000000a2-0000-4000-8000-0000000000a2
Status                                 updating
Attachment state                       attached
Capacity                               10
IOPS                                   3000
Bandwidth(Mbps)                        393
Profile                                general-purpose
Encryption key                         -
Encryption                             provider_managed
Resource group                         vpct-lab
Created                                2026-10-30T07:56:35+00:00
Zone                                   us-east-1
Health State                           ok
Volume Attachment Instance Reference   Attachment type   Instance ID                                 Instance name         Auto delete   Attachment ID                               Attachment name
                                       data              0757_000000a8-0000-4000-8000-0000000000a8   vpct-prod-app-z1-01   true          0757-000000a4-0000-4000-8000-0000000000a4   vpct-prod-app-z1-01-data1-att

Active                                 true
Adjustable IOPS                        false
Adjustable Capacity States             attached
Busy                                   false
Tags                                   chapter:41,owner:<your-user-name>,project:vpc-tutorials,series:4
Storage Generation                     1
Status                                 available
Capacity                               20
IOPS                                   3000
```
<!-- ev: update -->

Back on the server, grow the file system into the new space:

```sh
DEV=/dev/vdd
lsblk $DEV
sudo resize2fs $DEV
df -h /data
cat /data/hello.txt
```

```text
$ DEV=/dev/vdd
$ lsblk $DEV
$ sudo resize2fs $DEV
$ df -h /data
$ cat /data/hello.txt
NAME MAJ:MIN RM SIZE RO TYPE MOUNTPOINTS
vdd  253:48   0  20G  0 disk /data
resize2fs 1.47.2 (1-Jan-2025)
Filesystem at /dev/vdd is mounted on /data; on-line resizing required
old_desc_blocks = 2, new_desc_blocks = 3
The filesystem on /dev/vdd is now 5242880 (4k) blocks long.

Filesystem      Size  Used Avail Use% Mounted on
/dev/vdd         20G  2.1M   19G   1% /data
vpct-prod-app-z1-01 data1
```
<!-- ev: resize -->

IBM says capacity of a tiered volume can be increased only while the volume is attached to a running server, and that capacity can only grow.

## Step 6: Close the maintenance path

```sh
exit
ibmcloud is security-group-target-remove vpct-prod-maint-sg vpct-prod-app-z1-01-vni0 --trt virtual_network_interface --vpc vpct-prod -f
```

## Step 7: Detach and delete

Server 02 shows the removal. Detach the volume from it without mounting it, then delete the volume:

```sh
ibmcloud is instance-volume-attachment-detach vpct-prod-app-z1-02 vpct-prod-app-z1-02-data1-att -f
ibmcloud is volume vpct-prod-app-z1-02-data1 | grep -E '^(Status|Attachment)'
ibmcloud is volume-delete vpct-prod-app-z1-02-data1 -f
```

```text
Deleting volume attachment vpct-prod-app-z1-02-data1-att from instance vpct-prod-app-z1-02 under account <redacted> as user <redacted>...
OK
Volume attachment vpct-prod-app-z1-02-data1-att is deleted.
Status                                 available
Attachment state                       unattached
Deleting volume vpct-prod-app-z1-02-data1 under account <redacted> as user <redacted>...
OK
Volume vpct-prod-app-z1-02-data1 is deleted.
```
<!-- ev: detach -->

## Next steps

Server 01 keeps its data volume for chapters 42 to 44. Server 02's volume is gone; chapter 42 attaches a new, encrypted one to it. To remove everything, delete the server, which deletes its volume because auto-delete is true:

```sh
ibmcloud is instance-delete vpct-prod-app-z1-01 -f
```

```text
$ ibmcloud is instance-delete vpct-prod-app-z1-01 -f
Deleting instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-app-z1-01 has been accepted.
$ ibmcloud is volumes
vpct-prod-app-z1-02-boot-vol	available	100
vpct-prod-app-z1-02-data1	available	10
vpct-prod-bastion-z1-01-boot-vol	available	100
```
<!-- ev: delete -->

Next is chapter 42, encryption with Key Protect.

## Where these come from

- [Block Storage for VPC profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-block-storage-profiles): profiles, IOPS per GB, what can change on a live volume.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `volume-create`, `volume-update`, `instance-volume-attachment-add`, `instance-volume-attachment-detach`, `volume-delete`.
