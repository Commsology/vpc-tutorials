# Configuring a VPC server at first boot with user data
<!-- evidence: executed -->
<!-- style: v1 -->

Pass cloud-init user data to a new server, check that it configured itself at first boot, and read the same data back from the metadata service.

This is chapter 31 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 3, Compute. It starts where chapter 30 ends: you can choose a profile and an image. Here a second web server, `vpct-prod-web-z1-02`, is created in `vpct-prod-web-z1` and sets itself up with no one logged in.

By the end you can do five things:

- Write cloud-init user data and pass it to a new server.
- Check that cloud-init ran.
- Turn on the metadata service and get an identity token from inside a server.
- Read the server's user data and instance details from the metadata service.
- Say what must not go in user data.

![The VPC vpct-prod in region us-east. A new server, vpct-prod-web-z1-02, in the web subnet of zone us-east-1 configures itself at first boot from user data. A new floating IP lets the internet reach it.](images/31/first-boot-user-data.drawio.svg)

[Download the diagram](images/31/first-boot-user-data.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. The server `vpct-prod-web-z1-02` is created in the subnet `vpct-prod-web-z1` with the address 10.20.0.5. Its cloud-init user data writes a web page and starts a web server at first boot.
2. The floating IP `vpct-prod-web-z1-02-fip` lets you reach the server from the internet. `curl` on port 80 reads the page that cloud-init wrote.

## Terms used in this tutorial

- **Cloud-init**: the software on a cloud image that configures a server at first boot from data the cloud supplies.
- **User data**: text you give to a server when you create it. Cloud-init reads it. The limit is 64 KB.
- **Cloud-config**: a YAML format for user data that begins with `#cloud-config`.
- **Metadata service**: a service inside every server, at `api.metadata.cloud.ibm.com`, that returns facts about that server. Access is off by default.
- **Identity access token**: a token the metadata service issues to a process on the server. Calls to the metadata service need it. It expires after 5 minutes unless you ask for longer.

## Before you begin

- Chapter 25 done: `vpct-lab-key`, `vpct-prod-web-sg` and the image name you used there.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Server | `vpct-prod-web-z1-02` |
| Boot volume | `vpct-prod-web-z1-02-boot` |
| Virtual network interface | `vpct-prod-web-z1-02-vni0` |
| Reserved IP | `vpct-prod-web-z1-02-ip0` |
| Floating IP | `vpct-prod-web-z1-02-fip` |

The web subnet has no public gateway, so the server cannot download packages. The user data therefore needs no internet: it writes a page and starts Python's built-in web server.

## Other options

Where a server gets its configuration:

| Option | When to pick it | Notes |
|---|---|---|
| Cloud-config user data (this chapter) | A server that configures itself at first boot | Runs once, on the first boot. Works on images that are cloud-init enabled |
| A shell script as user data | You prefer a script | `#!/bin/bash` must be the first characters of the file |
| Configuring after boot over SSH or with a tool | Changes to a running server | Chapter 27's bastion path |
| A custom image | The same set-up on many servers, built once | Chapter 32 |

IBM's stock images are cloud-init enabled. Fedora CoreOS takes its user data in Ignition format, and Windows servers use Cloudbase-init.

## Step 1: Write the user data

Save this as `web-userdata.yaml`:

```yaml
#cloud-config
write_files:
  - path: /srv/web/index.html
    content: |
      configured by cloud-init on vpct-prod-web-z1-02
runcmd:
  - [ sh, -c, "cd /srv/web && nohup python3 -m http.server 80 >/var/log/web.log 2>&1 &" ]
```

The `write_files` key writes the page. The `runcmd` key runs a command at first boot. Cloud-init runs this once. A rebooted server does not start the web server again.

```text
$ curl -m 5 http://$FIP/   (after a reboot)
curl: (7) Failed to connect to 203.0.113.23 port 80 after 99 ms: Could not connect to server
```
<!-- ev: reboot -->

## Step 2: Create the server

```sh
ibmcloud is instance-create vpct-prod-web-z1-02 vpct-prod us-east-1 bx2-2x8 vpct-prod-web-z1 \
  --image <image-name> \
  --keys vpct-lab-key \
  --user-data @web-userdata.yaml \
  --metadata-service true \
  --boot-volume '{"name": "vpct-prod-web-z1-02-boot", "volume": {"name": "vpct-prod-web-z1-02-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:3", "chapter:31"]}}' \
  --pnac-name vpct-prod-web-z1-02-nic0 \
  --pnac-vni-name vpct-prod-web-z1-02-vni0 \
  --pnac-vni-ais false \
  --pnac-vni-ein true \
  --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-prod-web-z1-02-ip0 \
  --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-prod-web-sg \
  --resource-group-name vpct-lab
```

```text
Creating instance vpct-prod-web-z1-02 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_0000006c-0000-4000-8000-00000000006c
Name                                  vpct-prod-web-z1-02
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_0000006c-0000-4000-8000-00000000006c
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
                                      true      http       1

Image                                 ID                                          Name
                                      r014-00000047-0000-4000-8000-000000000047   ibm-ubuntu-26-04-1-minimal-amd64-2

Numa Count                            -
VPC                                   ID                                          Name
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-29T18:14:08+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z1-02-nic0   0757-0000006e-0000-4000-8000-00000000006e   vpct-prod-web-z1   0757-0000006f-0000-4000-8000-00000000006f   -             0757-00000070-0000-4000-8000-000000000070   10.20.0.5

Boot volume                           ID   Name   Attachment ID                               Attachment name
```
<!-- ev: instance -->

Reserve and tag a floating IP, as in chapter 25:

```sh
ibmcloud is floating-ip-reserve vpct-prod-web-z1-02-fip --vni vpct-prod-web-z1-02-vni0 --resource-group-name vpct-lab
TAGS="project:vpc-tutorials,owner:<your-user-name>,series:3,chapter:31"
tag() { ibmcloud resource tag-attach --tag-names "$TAGS" --resource-id "$(ibmcloud is "$1" "$2" --output json | jq -r .crn)"; }
tag instance vpct-prod-web-z1-02
tag floating-ip vpct-prod-web-z1-02-fip
tag virtual-network-interface vpct-prod-web-z1-02-vni0
FIP=$(ibmcloud is floating-ip vpct-prod-web-z1-02-fip --output json | jq -r .address)
```

```text
Creating floating IP vpct-prod-web-z1-02-fip in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-00000071-0000-4000-8000-000000000071
Address          203.0.113.23
Name             vpct-prod-web-z1-02-fip
CRN              crn:v1:bluemix:public:is:us-east-1:a/<redacted>::floating-ip:r014-00000071-0000-4000-8000-000000000071
Status           pending
Zone             us-east-1
Created          2026-10-29T18:14:30+00:00
Target           ID                                          Target type                 Name
                 0757-00000070-0000-4000-8000-000000000070   virtual_network_interface   vpct-prod-web-z1-02-vni0

Resource group   vpct-lab
The tags were attached
The tags were attached
The tags were attached
```
<!-- ev: fip -->

## Step 3: Check that the server configured itself

From your machine, with no login:

```sh
curl -m 5 http://$FIP/
```

```text
configured by cloud-init on vpct-prod-web-z1-02
```
<!-- ev: curl -->

The page text from the user data prints. Then log in and ask cloud-init:

```sh
ssh -i ~/.ssh/id_ed25519 ubuntu@$FIP
cloud-init status --long
```

```text
Warning: Permanently added '203.0.113.23' (ED25519) to the list of known hosts.
status: done
extended_status: degraded done
boot_status_code: enabled-by-generator
last_update: Thu, 01 Jan 1970 00:00:48 +0000
detail: DataSourceNoCloud [seed=/dev/vdb]
errors: []
recoverable_errors:
WARNING:
	- Not unlocking password for user ubuntu. 'lock_passwd: false' present in user-data but no 'passwd'/'plain_text_passwd'/'hashed_passwd' provided in user-data
	- Not unlocking password for user ubuntu. 'lock_passwd: false' present in user-data but no 'passwd'/'plain_text_passwd'/'hashed_passwd' provided in user-data
/usr/bin/jq
/usr/bin/curl
/usr/bin/python3
```
<!-- ev: cloudinit -->

The status is `done`. `extended_status` reads `degraded done`, with a warning that `lock_passwd` is set for `ubuntu` and no password is given. Cloud-init ran; the warning is about the default user's password, which the user data does not set.

## Step 4: Get an identity token

On the server, request an identity access token:

```sh
identity_token=$(curl -s -X PUT "http://api.metadata.cloud.ibm.com/identity/v1/token?version=2025-08-26" \
  -H "Metadata-Flavor: ibm" -d '{"expires_in": 3600}' | jq -r .access_token)
echo ${#identity_token}
```

```text
# service on (step 4)
1836

# service off (after step 6): the request gets no answer and curl gives up (exit 28)
rc=28
```
<!-- ev: token-both -->

The image already has `jq`. The web subnet has no public gateway, so the server could not install it. The token is valid for one hour here. IBM's default is 5 minutes.

## Step 5: Read the user data and instance details

```sh
curl -s -H "Authorization: Bearer $identity_token" \
  "http://api.metadata.cloud.ibm.com/metadata/v1/instance/initialization?version=2024-11-12" | jq .
curl -s -H "Authorization: Bearer $identity_token" \
  "http://api.metadata.cloud.ibm.com/metadata/v1/instance?version=2025-04-22" | jq '{name, profile, zone, vpc}'
```

```text
1836
{
  "keys": [
    {
      "crn": "crn:v1:bluemix:public:is:us-east:a/<redacted>::key:r014-00000072-0000-4000-8000-000000000072",
      "fingerprint": "SHA256:7Xldys4P8fgqBkbOXTNm5H4hbkDXvTQaYhwknAQfATQ",
      "id": "r014-00000072-0000-4000-8000-000000000072",
      "name": "vpct-lab-key"
    }
  ],
  "user_data": "#cloud-config\nwrite_files:\n  - path: /srv/web/index.html\n    content: |\n      configured by cloud-init on vpct-prod-web-z1-02\nruncmd:\n  - [ sh, -c, \"cd /srv/web && nohup python3 -m http.server 80 >/var/log/web.log 2>&1 &\" ]\n"
}
{
  "name": "vpct-prod-web-z1-02",
  "profile": {
    "name": "bx2-2x8",
    "resource_type": "instance_profile"
  },
  "zone": {
    "name": "us-east-1"
  },
  "vpc": {
    "crn": "crn:v1:bluemix:public:is:us-east:a/<redacted>::vpc:r014-0000006d-0000-4000-8000-00000000006d",
    "id": "r014-0000006d-0000-4000-8000-00000000006d",
    "name": "vpct-prod",
    "resource_type": "vpc"
  }
}
```
<!-- ev: reads -->

The first call returns the user data given at creation and the SSH key. The second returns the server's name, profile, zone and VPC. The service answers only from inside the server. Exit the session.

!!! warning "Do not put secrets in user data"
    IBM says metadata is not encrypted and any process on the server can read it. Do not store passwords or customer encryption keys in user data.

## Step 6: Turn the metadata service off

The service is on only because Step 2 turned it on. Turn it off again:

```sh
ibmcloud is instance-update vpct-prod-web-z1-02 --metadata-service false
ibmcloud is instance vpct-prod-web-z1-02 | grep -A1 'Metadata service'
```

```text
Updating instance vpct-prod-web-z1-02 under account <redacted> as user <redacted>...

ID                                    0757_0000006c-0000-4000-8000-00000000006c
Name                                  vpct-prod-web-z1-02
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_0000006c-0000-4000-8000-00000000006c
Status                                running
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
Lifecycle Reasons                     Code   Message
                                      -      -

Lifecycle State                       stable
Metadata service                      Enabled   Protocol   Response hop limit
                                      false     http       1

Image                                 ID                                          Name
                                      r014-00000047-0000-4000-8000-000000000047   ibm-ubuntu-26-04-1-minimal-amd64-2

Numa Count                            1
VPC                                   ID                                          Name
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-29T18:14:08+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP    VNI                                         Reserved IP
                                      Primary     vpct-prod-web-z1-02-nic0   0757-0000006e-0000-4000-8000-00000000006e   vpct-prod-web-z1   0757-0000006f-0000-4000-8000-00000000006f   203.0.113.23   0757-00000070-0000-4000-8000-000000000070   10.20.0.5

Boot volume                           ID                                          Name                           Attachment ID                               Attachment name
                                      r014-00000073-0000-4000-8000-000000000073   vpct-prod-web-z1-02-boot-vol   0757-00000074-0000-4000-8000-000000000074   vpct-prod-web-z1-02-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Threads per core                      2
Metadata service                      Enabled   Protocol   Response hop limit
                                      false     http       1
```
<!-- ev: off -->

## Next steps

To remove what this chapter built, delete the server, which deletes its boot volume, interface and reserved IP, and release the floating IP.

```sh
ibmcloud is instance-delete vpct-prod-web-z1-02 -f
ibmcloud is floating-ip-release vpct-prod-web-z1-02-fip -f
```

```text
Deleting instance vpct-prod-web-z1-02 under account <redacted> as user <redacted>...
OK
Deletion request for instance vpct-prod-web-z1-02 has been accepted.
Deleting floating IP vpct-prod-web-z1-02-fip under account <redacted> as user <redacted>...
OK
Floating IP vpct-prod-web-z1-02-fip is deleted.
--- volumes, interfaces and floating IPs that name vpct-prod-web-z1-02
(none)
```
<!-- ev: teardown -->

Next is chapter 32, custom images.

## Where these come from

- [User data](https://cloud.ibm.com/docs/vpc?topic=vpc-user-data): cloud-init, formats, the 64 KB limit, the `@file` form.
- [About the VPC metadata service](https://cloud.ibm.com/docs/vpc?topic=vpc-imd-about): what it returns, access off by default, why not to store secrets.
- [Identity operations](https://cloud.ibm.com/docs/vpc?topic=vpc-imd-identity-operations): the identity token request.
- [Retrieving metadata from an instance](https://cloud.ibm.com/docs/vpc?topic=vpc-imd-access-instance-metadata): enabling the service and the initialization and instance calls.
- [x86 virtual server images](https://cloud.ibm.com/docs/vpc?topic=vpc-about-images): stock images are cloud-init enabled.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `--user-data` and `--metadata-service`.
