# Choosing a profile and a stock image for a VPC server
<!-- evidence: executed -->
<!-- style: v1 -->

Read how IBM names profiles and images, list those in us-east, check which profiles an image accepts, and choose a family and image for the web tier.

This is chapter 30 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It starts where chapter 28 ends. Chapter 25 chose `bx2-2x8` and an Ubuntu image without saying why. This chapter explains the choices. It creates nothing.

By the end you can do four things:

- Read a profile name and say its family, generation, size and whether it has instance storage.
- List the profiles and stock images available in a region.
- Check whether an image works with a profile.
- Say which family fits a web tier, an app tier and a database.

![A profile, bx2-2x8, and a stock image, ibm-ubuntu-22-04-5-minimal-amd64-20, together make the server vpct-prod-web-z1-01 in region us-east.](images/30/profile-and-image.drawio.svg)

[Download the diagram](images/30/profile-and-image.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows what a profile and an image each give a server.

1. The profile sets the vCPU, memory and storage of the server.
2. The image supplies the operating system.

## Terms used in this tutorial

- **Profile**: the size and capabilities of a virtual server: vCPUs, memory, network bandwidth and default volume bandwidth.
- **Profile family**: a group of profiles with the same ratio of vCPUs to memory, such as Balanced or Compute.
- **Stock image**: an operating system image that IBM provides. Its name starts with `ibm-`.
- **Custom image**: an image you import from Object Storage. Chapter 32 covers it.
- **Instance storage**: temporary solid-state disks on the host, available on profiles with a `d` in the name.
- **Allowed-use expression**: a rule on an image that limits which profiles it works with.

## Before you begin

- Chapter 25 done, or at least the CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## Profile families

IBM lists ten families for x86-64 virtual servers:

| Family | First letter | What IBM says it suits |
|---|---|---|
| Balanced | `b` | Midsize databases and common cloud applications with moderate traffic |
| Compute | `c` | Moderate to high web traffic, production batch processing and front-end web servers |
| Memory | `m` | Memory caching, intensive database applications and in-memory analytics |
| Very High Memory | `v` | 1 vCPU to 14 GiB of RAM, small to medium in-memory databases |
| Ultra High Memory | `u` | 1 vCPU to 28 GiB of RAM, large in-memory databases |
| GPU | `g` | AI, high-performance computing, data science and graphics |
| Storage Optimized | `o` | Storage-dense workloads, 300 GB of instance storage per vCPU |
| Confidential Computing | `bx3dc`, `cx3dc` | Processor-reserved memory that encrypts application data |
| Flex | `f` at the third character | A cost-effective option for mainstream capacity |
| High Frequency | `h` | Processors with a high clock frequency, in select availability |

## How to read a profile name

IBM's rules, with `bx2d-4x16` as the example:

| Part | Meaning | In the example |
|---|---|---|
| First character | Family | `b`, balanced |
| Second character | CPU architecture | `x`, x86-64 |
| Third character | Generation of the infrastructure. `f` means the profile can be provisioned on any generation | `2`, second generation |
| Fourth character `d` | A defined amount of instance storage comes with the server | `d`, instance storage |
| Last character `c` | The profile supports confidential computing | none |
| After the dash | vCPUs, then memory in GiB | 4 vCPUs, 16 GiB |

A 3rd generation profile can be resized to a 2nd generation profile, and the reverse.

## Other options

How to choose a family for the estate:

| Option | When to pick it | Notes |
|---|---|---|
| Balanced, `bx2-2x8` (chapter 25) | General servers whose load is not known yet | IBM's example profile in its create command |
| Compute | Front-end web servers | Fewer GiB of memory per vCPU than Balanced |
| Memory | Caches and databases | More GiB of memory per vCPU than Balanced |
| A profile with instance storage (`d`) | Scratch space and swap that can be lost | Instance storage is temporary |
| Flex | A cost-conscious option | No instance storage. Allows at most two network interfaces, depending on size |

## Step 1: List the profiles

```sh
ibmcloud is instance-profiles
```

```text
Listing instance profiles in region us-east under account <redacted> as user <redacted>...
Name                    Arch    Bandwidth(Mbps)   Vol bandwidth(Mbps)   GPUs   Storage(GB)   NICs   NACs   Status    Network Bandwidth Value   vCPU Pe
bx2-128x512             amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100    
bx2-16x64               amd64   32000             8000                  -      -             1-5    1-5    current   divided                   100    
bx2-2x8                 amd64   4000              1000                  -      -             1-5    1-5    current   divided                   100    
...
```
<!-- ev: profiles-head -->

Find the families in the first column. To see the second-generation Balanced, Compute and Memory profiles only:

```sh
ibmcloud is instance-profiles | grep -E '^(bx2|cx2|mx2)-'
```

```text
bx2-128x512             amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-16x64               amd64   32000             8000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-2x8                 amd64   4000              1000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-32x128              amd64   64000             16000                 -      -             1-10   1-10   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-48x192              amd64   80000             20000                 -      -             1-10   1-10   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-4x16                amd64   8000              2000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-64x256              amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-8x32                amd64   16000             4000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
bx2-96x384              amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-128x256             amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-16x32               amd64   32000             8000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-2x4                 amd64   4000              1000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-32x64               amd64   64000             16000                 -      -             1-10   1-10   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-48x96               amd64   80000             20000                 -      -             1-10   1-10   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-4x8                 amd64   8000              2000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-64x128              amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-8x16                amd64   16000             4000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
cx2-96x192              amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-128x1024            amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-16x128              amd64   32000             8000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-2x16                amd64   4000              1000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-32x256              amd64   64000             16000                 -      -             1-10   1-10   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-48x384              amd64   80000             20000                 -      -             1-10   1-10   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-4x32                amd64   8000              2000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-64x512              amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-8x64                amd64   16000             4000                  -      -             1-5    1-5    current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
mx2-96x768              amd64   80000             20000                 -      -             1-15   1-15   current   divided                   100               standard             us-east-1,us-east-2,us-east-3   2
```
<!-- ev: filtered -->

IBM's tables show the 4th generation profiles (`bx4`, `cx4`, `mx4`) in the Dallas region. us-east lists none of them: its Balanced, Compute and Memory profiles are second and third generation (`bx2`, `bx3`, `cx2`, `cx3`, `mx2`, `mx3`).

## Step 2: Read one profile

```sh
ibmcloud is instance-profile bx2-2x8
```

```text
Getting instance profile bx2-2x8 under account <redacted> as user <redacted>...

Name                               bx2-2x8
Architecture                       amd64
vCPU Manufacturer                  Type    Value
                                   fixed   intel

Family                             balanced
vCPUs                              2
Threads per core                   Default   Values
                                   2         2

Memory(GiB)                        8
GPU                                Model   Manufacturer   Count   Memory(GiB)
                                   -       -              -       -

Numa Count                         -
Bandwidth(Mbps)                    4000
Volume bandwidth(Mbps)             -
Instance Storage Disks             Quantity   Size   Supported interface types

Min NIC Count                      1
Max NIC Count                      5
Min NAC Count                      1
Max NAC Count                      5
Cluster Network Attachment Count   Model   Manufacturer   Count   Memory(GiB)
                                   -       -              -       -

Confidential Compute Mode          Default    Values
                                   disabled   disabled

Secure Boot Mode                   Default   Values
                                   false     false

Zones                              Name        Href
                                   us-east-1   https://us-east.iaas.cloud.ibm.com/v1/regions/us-east/us-east-1
                                   us-east-2   https://us-east.iaas.cloud.ibm.com/v1/regions/us-east/us-east-2
                                   us-east-3   https://us-east.iaas.cloud.ibm.com/v1/regions/us-east/us-east-3

Status                             current
Reservation Terms                  one_year,three_year
Volume bandwidth qos modes         Default    Type   Values
                                   weighted   enum   weighted

Network Bandwidth Mode             Type    Value
                                   fixed   divided

vCPU Burst Limit                   Type    Value
                                   fixed   100

vCPU Percentage                    Default   Type   Values
                                   100       enum   100

Availability Class                 Type   Values
                                   enum   standard
```
<!-- ev: detail -->

The output shows the bandwidth cap and the limits on network interfaces. The `Volume bandwidth` line shows `-` for this profile; the server's own output (chapter 25) shows the split. IBM's example for `bx2-2x8` splits its 4 Gbps into 1 Gbps for storage and 3 Gbps for the network. Both parts must be at least 500 MBps.

## Step 3: List the stock images

```sh
ibmcloud is images --visibility public | grep -i -E 'ubuntu|debian|rocky'
```

```text
r014-00000067-0000-4000-8000-000000000067   ibm-debian-12-14-minimal-amd64-1                    available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000068-0000-4000-8000-000000000068   ibm-debian-13-6-minimal-amd64-1                     available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000069-0000-4000-8000-000000000069   ibm-rocky-linux-10-2-minimal-amd64-2                available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-0000006a-0000-4000-8000-00000000006a   ibm-rocky-linux-8-10-minimal-amd64-13               available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-0000006b-0000-4000-8000-00000000006b   ibm-rocky-linux-9-7-minimal-amd64-6                 available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000045-0000-4000-8000-000000000045   ibm-ubuntu-22-04-5-minimal-amd64-20                 available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000046-0000-4000-8000-000000000046   ibm-ubuntu-24-04-5-minimal-amd64-2                  available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000047-0000-4000-8000-000000000047   ibm-ubuntu-26-04-1-minimal-amd64-2                  available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000048-0000-4000-8000-000000000048   ibm-ubuntu-22-04-5-minimal-s390x-9                  available   public       Default          cloud_init         000000000000e5a00000000000000001
r014-00000049-0000-4000-8000-000000000049   ibm-ubuntu-24-04-4-minimal-s390x-2                  available   public       Default          cloud_init         000000000000e5a00000000000000001
```
<!-- ev: images -->

IBM names stock images `ibm-<family>-<version>-<type>-<architecture>-<build>`. For two images with the same family, version and type, the one with the larger build number is newer. IBM says the naming convention can change and the names are not meant to be parsed in scripts. For scripts, use `ibmcloud is images --output json`.

Check the `STATUS` column. An image can be `deprecated`; IBM says deprecated images do not include the most current support.

## Step 4: Check that an image and a profile work together

Pick the image from Step 3 that chapter 25 used, then list the profiles it accepts:

```sh
ibmcloud is image-instance-profiles <image-name> | awk '{print $2}' | grep -E '^(bx2|cx2|mx2)-'
```

```text
bx2-128x512
bx2-16x64
bx2-2x8
bx2-32x128
bx2-48x192
bx2-4x16
bx2-64x256
bx2-8x32
bx2-96x384
cx2-128x256
cx2-16x32
cx2-2x4
cx2-32x64
cx2-48x96
cx2-4x8
cx2-64x128
cx2-8x16
cx2-96x192
mx2-128x1024
mx2-16x128
mx2-2x16
mx2-32x256
mx2-48x384
mx2-4x32
mx2-64x512
mx2-8x64
mx2-96x768
```
<!-- ev: accepted -->

A profile can be absent from the list for two reasons: the server has more network interfaces than the profile allows, or the image has an allowed-use expression that does not fit the profile.

## Step 5: Record the choice

For the estate, the series keeps `bx2-2x8` for the web and app servers and an Ubuntu stock image. This is a choice for the lab, not IBM's advice. IBM's pages say a Compute profile suits front-end web servers and a Balanced profile suits common applications.

## Next steps

Nothing to clean up: this chapter created nothing.

Next is chapter 31, user data, cloud-init and the metadata service.

## Where these come from

- [x86-64 instance profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-profiles): the ten families, the naming rules, bandwidth allocation, resizing between generations.
- [x86 virtual server images](https://cloud.ibm.com/docs/vpc?topic=vpc-about-images): stock image operating systems and naming, custom image requirements.
- [Creating virtual server instances](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-virtual-servers): `image-instance-profiles` and deprecated images.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): the commands and options used here.
