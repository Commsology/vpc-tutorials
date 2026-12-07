# Stopping, resizing and maintaining a VPC virtual server
<!-- evidence: executed -->
<!-- style: v1 -->

Stop, start and resize an app server, set its host failure policy, and read how maintenance and reservations affect virtual servers.

This is chapter 38 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter of series 3, Compute. It uses `vpct-prod-app-z1-01` from chapter 33. The maintenance and reservation sections are read-only: no maintenance event can be started, and a reservation is a one-year or three-year commitment.

By the end you can do five things:

- Stop and start a server and say what changes.
- Resize a server to another profile and back.
- Set what the server does after a host failure.
- Say what happens to a server during host maintenance.
- Say what a reservation is, and what it commits you to.

![In region us-east, the server vpct-prod-app-z1-01 with its profile bx2-2x8 and address 10.20.1.7 is stopped, resized to bx2-4x16 and started. Its address does not change.](images/38/resize-server.drawio.svg)

[Download the diagram](images/38/resize-server.drawio.svg) to open and edit it in draw.io.

The diagram shows the server this chapter changes. Bold labels are changed here.

1. The server `vpct-prod-app-z1-01` from chapter 33 is stopped, started and rebooted. Its host failure policy is set to `stop` and back to `restart`. Its private address, 10.20.1.7, stays the same.
2. The server is resized to `bx2-4x16` and then back to `bx2-2x8`: stop, update the profile, start. The address stays the same.

## Terms used in this tutorial

- **Resize**: changing a server's profile. The server must be stopped.
- **Host failure policy**: what the platform does with a server when its host fails: restart it, or stop it.
- **Live migration**: moving a running server to another host with a pause of about 10 seconds.
- **Reservation**: a commitment of one or three years to a number of servers of one profile in one zone, in exchange for a lower price and dedicated capacity.

## Before you begin

- Chapter 33 done, with `vpct-prod-app-z1-01` running. If you deleted it, make one with chapter 33's command.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## Step 1: Stop and start

Note the server's private address, then stop it:

```sh
ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.primary_network_attachment.primary_ip.address'
ibmcloud is instance-stop vpct-prod-app-z1-01 -f
until ibmcloud is instance vpct-prod-app-z1-01 | grep -q '^Status *stopped'; do sleep 5; done
ibmcloud is instance vpct-prod-app-z1-01 | grep -E '^Status'
```

`instance-stop` returns at once and the server is `stopping` for a short time, so the loop waits for `stopped`.

```text
10.20.1.7
Creating action stop for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...

Type      stop
Created   2026-10-29T22:28:52+00:00
Status                                stopped
```
<!-- ev: stop -->

Start it and read the address again:

```sh
ibmcloud is instance-start vpct-prod-app-z1-01
until ibmcloud is instance vpct-prod-app-z1-01 | grep -q '^Status *running'; do sleep 5; done
ibmcloud is instance vpct-prod-app-z1-01 --output json | jq -r '.status, .primary_network_attachment.primary_ip.address'
```

```text
Creating action start for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...

Type      start
Created   2026-10-29T22:29:05+00:00
running
10.20.1.7
```
<!-- ev: start -->

IBM says a server that is stopped and restarted gets a new private address unless it was created with a static address. This server's address is a named reserved IP from chapter 33.

IBM also says billing is suspended for a stopped virtual server, except on a dedicated host, and persistent storage keeps billing.

## Step 2: Reboot

```sh
ibmcloud is instance-reboot vpct-prod-app-z1-01 -f
```

```text
Creating action reboot for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...

Type      reboot
Created   2026-10-29T22:29:18+00:00
```
<!-- ev: reboot -->

## Step 3: Resize

IBM's rules for a resize: stop the server, update the profile, start it. Data on the boot volume and data volumes is kept. Memory (RAM) is wiped. The private IP, floating IP, interface and security groups stay. The name and location do not change. After the resize, billing uses the new profile.

```sh
ibmcloud is instance-stop vpct-prod-app-z1-01 -f
ibmcloud is instance-update vpct-prod-app-z1-01 --profile bx2-4x16
ibmcloud is instance-start vpct-prod-app-z1-01
ibmcloud is instance vpct-prod-app-z1-01 | grep -E '^(Status|Profile|vCPUs|Memory)'
```

```text
Creating action stop for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
Updating instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
Status                                stopping
Profile                               bx2-4x16
Creating action start for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
Status                                starting
Profile                               bx2-4x16

Status                                running
Profile                               bx2-4x16
vCPUs                                 4
Memory(GiB)                           16
```
<!-- ev: resize-c -->

Resize it back:

```sh
ibmcloud is instance-stop vpct-prod-app-z1-01 -f
ibmcloud is instance-update vpct-prod-app-z1-01 --profile bx2-2x8
ibmcloud is instance-start vpct-prod-app-z1-01
```

```text
Creating action stop for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
Updating instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...
Status                                stopping
Profile                               bx2-2x8
Creating action start for instance vpct-prod-app-z1-01 under account <redacted> as user <redacted>...

Status                                running
Profile                               bx2-2x8
vCPUs                                 2
Memory(GiB)                           8
```
<!-- ev: back-c -->

Other rules, from IBM's resize page:

- A server on a dedicated host resizes only to profiles the host supports.
- A server with instance storage loses that storage data when it stops.
- Resizing a member of an instance group removes it from the group, and the group replaces it with a server from its template.
- A template cannot be edited except for its name. To change a template's profile, make a new template.
- A server in a placement group is placed again by the group's strategy when it starts.
- A server attached to a reservation can resize only to the reservation's profile.

## Step 4: Set the host failure policy

By default the platform restarts a server after its host fails. Read the setting, then change it:

```sh
ibmcloud is instance vpct-prod-app-z1-01 | grep -i 'host failure'
ibmcloud is instance-update vpct-prod-app-z1-01 --host-failure-policy stop
ibmcloud is instance vpct-prod-app-z1-01 | grep -i 'host failure'
ibmcloud is instance-update vpct-prod-app-z1-01 --host-failure-policy restart
```

```text
Availability policy on host failure   restart
Availability policy on host failure   stop
Availability policy on host failure   stop
Availability policy on host failure   restart
```
<!-- ev: policy-c -->

## Host maintenance

IBM maintains the hosts under your servers all the time. The kinds of event, from IBM's maintenance page:

| Event | What you see | Your action |
|---|---|---|
| Most host updates | Nothing | None |
| Nondisruptive live migration | A pause of about 10 seconds, sometimes up to 30. The server is not restarted. No notice in advance | None |
| Disruptive migration | The server restarts. IBM gives advance notice | None, or power-cycle early |
| Scheduled maintenance | An email to the account owner | Power the server off and on before the window to move it to updated hardware. If you do nothing, it restarts in the window |

Instance storage data does not return after a restart. Copy it to Object Storage or a block volume first. Servers with a GPU profile are not live-migrated: they restart, with notice.

## Reservations

IBM's reservations give dedicated capacity in one zone for a one-year or three-year term. IBM says they save up to 60% against on-demand virtual server prices. A reservation covers one profile, a number of servers and one zone. You attach servers to it, and billing for a server changes only when it is attached.

| Setting | Values | Meaning |
|---|---|---|
| Term | `one_year`, `three_year` | How long you commit |
| Affinity policy | `automatic` | A matching server attaches itself. A stopped server releases its hold |
| | `restricted` | You attach servers by hand. A stopped server keeps its hold |
| Expiration policy | `release`, `renew` | What happens at the end of the term |

The reservation command is `ibmcloud is reservation-create --capacity N --term one_year --profile bx2-2x8 --profile-resource-type instance_profile --zone us-east-1`. This chapter does not run it, because a reservation is a commitment for its whole term.

## Next steps

Nothing to clean up: the server is back on its original profile. Series 4 starts with chapter 40, choosing block and file storage.

## Where these come from

- [Resizing a virtual server instance](https://cloud.ibm.com/docs/vpc?topic=vpc-resizing-an-instance): the resize rules and the `instance-update --profile` command.
- [Understanding cloud maintenance operations](https://cloud.ibm.com/docs/vpc?topic=vpc-about-cloud-maintenance): the kinds of maintenance and what each needs.
- [About Reservations for VPC](https://cloud.ibm.com/docs/vpc?topic=vpc-about-reserved-virtual-servers-vpc): terms, savings, attachment policies.
- [About bare metal servers](https://cloud.ibm.com/docs/vpc?topic=vpc-about-bare-metal-servers): billing when a server is stopped.
- [x86-64 instance profiles](https://cloud.ibm.com/docs/vpc?topic=vpc-profiles): GPU profiles restart during maintenance.
- [VPC CLI reference](https://cloud.ibm.com/docs/vpc?topic=vpc-vpc-reference): `instance-stop`, `instance-start`, `instance-reboot`, `instance-update`, `reservation-create`.
