# Setting up Backup and Recovery with a VPC connector
<!-- evidence: executed -->
<!-- style: v1 -->

Order a Backup and Recovery instance in us-east, create a data source connection, and run the connector server in the app subnet of vpct-prod.

This is chapter 47 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 4, Storage and backup. It starts where chapter 46 ends. Chapter 48 uses the instance and connector to back up files on an app server.

By the end you can do five things:

- Order a Backup and Recovery instance and point the CLI plug-in at it.
- Create a data source connection.
- Open the one network port the connector needs and the app subnet's ACL does not allow.
- Create the connector server from IBM's catalog image.
- Claim the connector and check that it joined the connection.

![The connector server vpct-prod-brs-dsc-z1-01 and its security group in the app subnet of vpct-prod, and the Backup and Recovery instance vpct-brs reached through the connection vpct-brs-conn. Numbered 1 to 4 left to right: connector server, security group, connection, instance.](images/47/backup-and-recovery-setup.drawio.svg)

[Download the diagram](images/47/backup-and-recovery-setup.drawio.svg) to open and edit it in draw.io.

Bold labels are created in this chapter. The grey subnet was built in chapter 21.

1. The connector server in the app subnet.
2. The security group vpct-prod-brs-sg.
3. The data source connection vpct-brs-conn, which the connector claims. Ports 29991, 123 and 323 are open in the app ACL.
4. The Backup and Recovery instance vpct-brs.

## Terms used in this tutorial

- **Backup and Recovery**: IBM's managed backup service for workloads on IBM Cloud. IBM runs the service. You install agents and connectors. Its service name in IAM and the CLI is `backup-recovery`.
- **Instance**: one ordered copy of the service, in one region and resource group, with its own dashboard.
- **Data source connection**: a logical object in the instance that groups one or more connectors. IBM's docs call it a tunnel.
- **Data source connector**: a server in your network, here a virtual server in your VPC, that links your hosts to the service.
- **Backup agent**: software on each protected server.
- **Claim token**: a secret, valid for 24 hours, that ties a new connector to its connection.

## Before you begin

- Chapters 23, 24 and 27 done: `vpct-prod-app-sg`, the public gateway on `vpct-prod-app-z1`, and the bastion.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

- The plug-ins: `ibmcloud plugin install backup-recovery`. Use your own `IBMCLOUD_HOME`.

## What this chapter builds

| What | Name |
|---|---|
| Backup and Recovery instance | `vpct-brs` |
| Data source connection | `vpct-brs-conn` |
| Connector server | `vpct-prod-brs-dsc-z1-01` |
| Its security group | `vpct-prod-brs-sg` |

## What IBM says it needs

| Item | Value |
|---|---|
| Plan | `premium`, the only plan. It cannot be changed after the instance is created |
| Billing | Per GB-hour of backup stored. The connector server and other IBM Cloud resources are billed separately |
| Connector server | 4 vCPU, 16 GB memory, 171 GB disk, and an outbound internet connection |
| Number of connectors | One or more per connection |
| Place | The same location as the instance, and the same VPC as the workloads |
| Ports out of the connector | TCP 443 and 29991 to the service, TCP 443 to IBM Cloud Storage, UDP 123 and 323 for time, TCP and UDP 53 for DNS, TCP 50051 to the agents |

The app subnet's network ACL from chapter 22 allows outbound ports 80 and 443 only. Port 29991 needs a rule.

## Other options

How the connector reaches the service:

| Option | When to pick it | Notes |
|---|---|---|
| Public endpoint through the public gateway (this chapter) | A lab | IBM lists an outbound internet connection for the connector. In the lab a connector with no public gateway rejoined the connection after a reboot, see the end of Step 6. Backup data goes to Object Storage, which this chapter did not test without a gateway |
| Virtual private endpoint | Better performance | IBM's [instance setup page](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-instance-setup) says a VPE gateway provides better performance than the connector reaching the service without one. Optional |
| Connector Agent on the source host | One or few hosts | A small service on the host replaces the connector server. GA in all regions from 24 July 2026 |

## Step 1: Order the instance

```sh
ibmcloud resource service-instance-create vpct-brs backup-recovery premium us-east -g vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:4,chapter:47"
ibmcloud resource service-instance vpct-brs --output json | jq -r '.[0] | [.state, .guid] | @tsv'
```


The order timed out once and was accepted on the next try. The instance read `active` about 70 seconds after the order was accepted.

Read the instance ID and the tenant ID, then point the plug-in at the instance. The tenant ID needs a trailing slash:

```sh
J=$(ibmcloud resource service-instance vpct-brs --output json)
GUID=$(echo "$J" | jq -r '.[0].guid')
T=$(echo "$J" | jq -r '.[0].extensions."tenant-id"')/
ibmcloud backup-recovery config set service-url https://$GUID.us-east.backup-recovery.cloud.ibm.com/v2
ibmcloud backup-recovery config set connector-service-url https://$GUID.us-east.backup-recovery.cloud.ibm.com
ibmcloud backup-recovery data-source-connection list --xibm-tenant-id $T --output json
```

```text
OK
OK
{}
```
<!-- ev: config -->

A new instance has four protection policies: Gold, Silver, Bronze and Basic.

## Step 2: Create the connection

```sh
ibmcloud backup-recovery data-source-connection create --connection-name vpct-brs-conn --xibm-tenant-id $T --output json
```

```text
{
  "connectionId": "4498667159532518598",
  "connectionName": "vpct-brs-conn",
  "registrationToken": "<token>",
  "tenantId": "9bugixc0r0/"
}
```
<!-- ev: conn -->

Save the connection ID. Make a claim token whenever you need one:

```sh
ibmcloud backup-recovery data-source-connection registration-token-generate --connection-id <connection-id> --xibm-tenant-id $T --output json | jq -r . > claim-token.txt
```

## Step 3: Open ports 29991, 123 and 323 in the app ACL

Add an outbound rule for the service's data port, and the matching reply rule, before the final deny rules of `vpct-prod-app-acl`. The connector also needs time service on UDP 123 and 323, and the ACL allows only DNS on UDP:

```sh
ibmcloud is network-acl-rule-add vpct-prod-app-acl allow outbound tcp 10.20.0.0/16 0.0.0.0/0 --destination-port-min 29991 --destination-port-max 29991 --name allow-brs-out --before-rule deny-all-out --vpc vpct-prod
ibmcloud is network-acl-rule-add vpct-prod-app-acl allow inbound tcp 0.0.0.0/0 10.20.0.0/16 --source-port-min 29991 --source-port-max 29991 --name allow-brs-replies-in --before-rule deny-all-in --vpc vpct-prod
for p in 123 323; do
  ibmcloud is network-acl-rule-add vpct-prod-app-acl allow outbound udp 10.20.0.0/16 0.0.0.0/0 --destination-port-min $p --destination-port-max $p --name allow-ntp-$p-out --before-rule deny-all-out --vpc vpct-prod
  ibmcloud is network-acl-rule-add vpct-prod-app-acl allow inbound udp 0.0.0.0/0 10.20.0.0/16 --source-port-min $p --source-port-max $p --name allow-ntp-$p-replies-in --before-rule deny-all-in --vpc vpct-prod
done
```

```text
Adding rule for network ACL r014-000000d2-0000-4000-8000-0000000000d2 under account <redacted> as user <redacted>...

ID                     000000d3-0000-4000-8000-0000000000d3
Name                   allow-brs-out
Direction              outbound
Action                 allow
IP version             ipv4
Source                 10.20.0.0/16
Destination            0.0.0.0/0
Protocol               tcp
Min source port        1
Max source port        65535
Min destination port   29991
Max destination port   29991
Created                2026-10-30T10:42:37+00:00
Adding rule for network ACL r014-000000d2-0000-4000-8000-0000000000d2 under account <redacted> as user <redacted>...

ID                     000000d4-0000-4000-8000-0000000000d4
Name                   allow-brs-replies-in
Direction              inbound
Action                 allow
IP version             ipv4
Source                 0.0.0.0/0
Destination            10.20.0.0/16
Protocol               tcp
Min source port        29991
Max source port        29991
Min destination port   1
Max destination port   65535
Created                2026-10-30T10:42:40+00:00
allow-vpc-in	inbound	allow	icmp_tcp_udp
allow-web-replies-in-80	inbound	allow	tcp
allow-web-replies-in-443	inbound	allow	tcp
allow-dns-replies-in	inbound	allow	udp
allow-brs-replies-in	inbound	allow	tcp
deny-all-in	inbound	deny	any
allow-vpc-out	outbound	allow	icmp_tcp_udp
allow-web-out-80	outbound	allow	tcp
allow-web-out-443	outbound	allow	tcp
allow-dns-out	outbound	allow	udp
allow-brs-out	outbound	allow	tcp
deny-all-out	outbound	deny	any

$ ibmcloud is network-acl-rules vpct-prod-app-acl  (after the time-service rules)
allow-vpc-in	inbound	allow	icmp_tcp_udp
allow-web-replies-in-80	inbound	allow	tcp
allow-web-replies-in-443	inbound	allow	tcp
allow-dns-replies-in	inbound	allow	udp
allow-brs-replies-in	inbound	allow	tcp
allow-ntp-123-replies-in	inbound	allow	udp
allow-ntp-323-replies-in	inbound	allow	udp
deny-all-in	inbound	deny	any
allow-vpc-out	outbound	allow	icmp_tcp_udp
allow-web-out-80	outbound	allow	tcp
allow-web-out-443	outbound	allow	tcp
allow-dns-out	outbound	allow	udp
allow-brs-out	outbound	allow	tcp
allow-ntp-123-out	outbound	allow	udp
allow-ntp-323-out	outbound	allow	udp
deny-all-out	outbound	deny	any
```
<!-- ev: acl -->

IBM lists the time rules as required. In a run on 3 November 2026 a connector claimed and stayed connected for at least 25 minutes with no time rules in its security group or in the ACL, so the lab did not show what fails without them. They stay in the steps because IBM lists them.

## Step 4: Create the security group and the connector server

A new security group allows no traffic in either direction. Create it with the claim page open to your address only, and with the outbound ports from the table in "What IBM says it needs":

```sh
MYIP=$(curl -s https://api.ipify.org)/32
ibmcloud is security-group-create vpct-prod-brs-sg vpct-prod --resource-group-name vpct-lab
ibmcloud is security-group-rule-add vpct-prod-brs-sg inbound tcp --port-min 443 --port-max 443 --remote $MYIP --name claim-https-in --vpc vpct-prod
for r in "tcp 443 0.0.0.0/0 out-https" "tcp 29991 0.0.0.0/0 out-brs-data" "tcp 53 0.0.0.0/0 out-dns-tcp" "udp 53 0.0.0.0/0 out-dns-udp" "udp 123 0.0.0.0/0 out-ntp" "udp 323 0.0.0.0/0 out-ntp-chrony" "tcp 50051 10.20.0.0/16 out-agents"; do
  set -- ${=r}
  ibmcloud is security-group-rule-add vpct-prod-brs-sg outbound $1 --port-min $2 --port-max $2 --remote $3 --name $4 --vpc vpct-prod
done
```

Without the outbound rules the claim in Step 5 fails with a DNS `i/o timeout`.

IBM publishes the connector as a catalog image offering. List it, and read its version and plan:

```sh
ibmcloud is catalog-image-offerings
ibmcloud is catalog-image-offering <catalog-id> <offering-id> --output JSON | jq -c '.kinds[0].versions[] | {version, state: .state.current}'
ibmcloud is catalog-image-offering <catalog-id> <offering-id> --output JSON | jq -r '.kinds[0].versions[] | select(.version == "7.3.13") | .crn'
ibmcloud is catalog-image-offering <catalog-id> <offering-id> --output JSON | jq -r '.plans[0].crn'
```

```text
{"version":"7.2.17","state":"consumable"}
{"version":"7.2.18","state":"consumable"}
{"version":"7.3.13","state":"consumable"}
{"version":"7.3.12","state":"consumable"}
```
<!-- ev: catalog -->

The second and third commands print the version's CRN and the plan's CRN. Pass them to the next command.

Create the server with the newest version and the plan. IBM says it needs the plan:

```sh
ibmcloud is instance-create vpct-prod-brs-dsc-z1-01 vpct-prod us-east-1 bx2-4x16 vpct-prod-app-z1 \
  --catalog-offering-version <version-crn> --catalog-offering-plan <plan-crn> \
  --keys vpct-lab-key \
  --boot-volume '{"name": "vpct-prod-brs-dsc-z1-01-boot", "volume": {"name": "vpct-prod-brs-dsc-z1-01-boot-vol", "profile": {"name": "general-purpose"}, "user_tags": ["project:vpc-tutorials", "owner:<your-user-name>", "series:4", "chapter:47"]}}' \
  --pnac-name vpct-prod-brs-dsc-z1-01-nac0 --pnac-vni-name vpct-prod-brs-dsc-z1-01-vni0 --pnac-vni-ais false --pnac-vni-ein true --pnac-vni-auto-delete true \
  --pnac-vni-rip-name vpct-prod-brs-dsc-z1-01-ip0 --pnac-vni-rip-auto-delete true \
  --pnac-vni-sgs vpct-prod-brs-sg \
  --resource-group-name vpct-lab
ibmcloud is floating-ip-reserve vpct-prod-brs-dsc-z1-01-fip --vni vpct-prod-brs-dsc-z1-01-vni0 --resource-group-name vpct-lab
```

```text
Creating instance vpct-prod-brs-dsc-z1-01 in resource group vpct-lab under account <redacted> as user <redacted>...

ID                                    0757_000000d5-0000-4000-8000-0000000000d5
Name                                  vpct-prod-brs-dsc-z1-01
CRN                                   crn:v1:bluemix:public:is:us-east-1:a/<redacted>::instance:0757_000000d5-0000-4000-8000-0000000000d5
Status                                pending
Availability Class                    standard
Availability policy on host failure   restart
Availability policy on preemption     stop
Confidential Compute Mode             disabled
Enable Secure Boot                    false
Startable                             true
Profile                               bx2-4x16
Architecture                          amd64
vCPU Manufacturer                     intel
vCPUs                                 4
vCPU Burst Limit                      -
vCPU Percentage                       100
Memory(GiB)                           16
Bandwidth(Mbps)                       8000
Volume bandwidth(Mbps)                2000
Network bandwidth(Mbps)               6000
Lifecycle Reasons                     Code                   Message
                                      pending_registration   The registration for the instance is in progress.

Lifecycle State                       pending
Metadata service                      Enabled   Protocol   Response hop limit
                                      false     http       1

Image                                 ID                                          Name
                                      r014-000000d6-0000-4000-8000-0000000000d6   brs-release-7-3-13-respin-data-connector-vpc

Catalog Offering Version              crn:v1:bluemix:public:globalcatalog-collection:global::000000d7-0000-4000-8000-0000000000d7:version:000000d8-0000-4000-8000-0000000000d8-global/000000d9-0000-4000-8000-0000000000d9-global
Catalog Offering Plan                 crn:v1:bluemix:public:globalcatalog-collection:global::000000d7-0000-4000-8000-0000000000d7:plan:sw.000000d7-0000-4000-8000-0000000000d7.000000da-0000-4000-8000-0000000000da-global
Numa Count                            -
VPC                                   ID                                          Name
                                      r014-0000006d-0000-4000-8000-00000000006d   vpct-prod

Zone                                  us-east-1
Resource group                        ID                                 Name
                                      0123456789abcdef0123456789abcdef   vpct-lab

Created                               2026-10-30T10:44:31+00:00
Network Attachments                   Interface   Name                       ID                                          Subnet             Subnet ID                                   Floating IP   VNI                                         Reserved IP
                                      Primary     paprika-roof-wish-fedora   0757-000000db-0000-4000-8000-0000000000db   vpct-prod-app-z1   0757-00000081-0000-4000-8000-000000000081   -             0757-000000dc-0000-4000-8000-0000000000dc   10.20.1.18

Boot volume                           ID   Name   Attachment ID                               Attachment name
                                      -    -      0757-000000dd-0000-4000-8000-0000000000dd   vpct-prod-brs-dsc-z1-01-boot

Reservation Affinity Policy           automatic
Reservation Affinity Pool             -
Reservation                           -
Health State                          ok
Volume bandwidth qos mode             weighted
Software Attachments                  ID                                          Name                         Resource type                  More Info
                                      0757-000000de-0000-4000-8000-0000000000de   value-puzzle-skater-sector   instance_software_attachment   -

Threads per core                      2
Creating floating IP vpct-prod-brs-dsc-z1-01-fip in resource group vpct-lab under account <redacted> as user <redacted>...

ID               r014-000000df-0000-4000-8000-0000000000df
Address          <floating-ip>
Name             vpct-prod-brs-dsc-z1-01-fip
CRN              crn:v1:bluemix:public:is:us-east-1:a/<redacted>::floating-ip:r014-000000df-0000-4000-8000-0000000000df
Status           pending
Zone             us-east-1
Created          2026-10-30T10:44:36+00:00
Target           ID                                          Target type                 Name
                 0757-000000dc-0000-4000-8000-0000000000dc   virtual_network_interface   vpct-prod-brs-dsc-z1-01-vni0

Resource group   vpct-lab
```
<!-- ev: server -->

IBM says the account administrator may first need to accept an invitation for the catalog image at `cloud.ibm.com/notifications`. The floating IP is temporary: Step 5 needs it, and Step 6 removes it. Tag the floating IP and the server as in chapter 25.

## Step 5: Claim the connector

The claim page is on port 443 of the connector. The app ACL is stateless and denies inbound 443 from the internet, so add two temporary rules for your address:

```sh
ibmcloud is network-acl-rule-add vpct-prod-app-acl allow inbound tcp $MYIP 10.20.0.0/16 --destination-port-min 443 --destination-port-max 443 --name allow-brs-claim-in --before-rule deny-all-in --vpc vpct-prod
ibmcloud is network-acl-rule-add vpct-prod-app-acl allow outbound tcp 10.20.0.0/16 $MYIP --source-port-min 443 --source-port-max 443 --name allow-brs-claim-out --before-rule deny-all-out --vpc vpct-prod
```

A new connector has the login `admin` with the password `admin`, and that password has expired. Open `https://<floating-ip>` in a browser from your machine, change the password, enter a domain name, and paste the claim token. The Save button stays disabled until the domain name has a value.

![The connector's configuration page, status Not Configured. Primary Network shows the connector's address 10.20.1.5, subnet mask 255.255.255.0, gateway 10.20.1.1, two DNS servers and the NTP server time.google.com. The Domain Names field is empty, Connector Name reads Data-Source-Connector, and the Description and Connection Claim Token fields are empty above the Save button.](images/47/claim-page.png)
<!-- ev: claim -->


IBM's page gives `cloud.ibm.com` as an example domain name.

Check that the connector joined:

```sh
ibmcloud backup-recovery data-source-connector list --xibm-tenant-id $T --connection-id <connection-id>
```

```text
{
  "connectors": [
    {
      "clusterSideIp": "10.20.1.18",
      "connectionId": "4498667159532518598",
      "connectivityStatus": {
        "isConnected": true,
        "lastConnectedTimestampSecs": 1793359052
      },
      "connectorId": "5278466666044524",
      "connectorName": "Data-Source-Connector",
      "connectorType": "kIBMRigelVSI",
      "softwareVersion": "7.3.13_release-20261002_46146703",
      "tenantSideIp": "10.20.1.18"
    }
  ]
}
```
<!-- ev: connector -->

## Step 6: Remove the temporary address and rules

```sh
ibmcloud is floating-ip-release vpct-prod-brs-dsc-z1-01-fip -f
for n in allow-brs-claim-in allow-brs-claim-out; do
  ibmcloud is network-acl-rule-delete vpct-prod-app-acl $n -f --vpc vpct-prod
done
ibmcloud is security-group-rule-delete vpct-prod-brs-sg $(ibmcloud is security-group-rules vpct-prod-brs-sg --output json | jq -r '.[] | select(.name=="claim-https-in") | .id') -f --vpc vpct-prod
```

The connector's `isConnected` field can read `false` for a short time after the claim and after these changes. It read `true` again within a few minutes and stayed there.

IBM's [connector page](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-deploy_data_source_connector) says a data source connection consists of one or more connectors, and that the Kubernetes install deploys 2 replicas by default. A second server created with the same command and claimed with the same token joined the same connection, and both read `isConnected` true. This chapter builds one connector, because chapter 48 needs one.

IBM's [instance setup page](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-instance-setup) recommends a virtual private endpoint for the connector. In the lab, with the public gateway detached from the app subnet, a connector that was rebooted rejoined the connection after about 5 minutes. It did so with a private endpoint for the instance in the subnet, and again after the endpoint was deleted. So the link from the connector to the service did not need the public gateway or the endpoint. The test did not cover the connector's traffic to Object Storage, which only starts when data is backed up.

## Next steps

Keep the instance, the connection and the connector for chapter 48. Everything here bills while it exists: the connector server, and backup storage once data is stored. To remove it all, follow chapter 48's last section. Then remove what this chapter added to the network. Chapter 48 added a rule to `vpct-prod-app-sg` that names the connector's security group, and IBM refuses to delete a group that another group names (`conflict_field`), so delete that rule first. The rule delete command takes the rule's ID:

```sh
RULE=$(ibmcloud is security-group-rules vpct-prod-app-sg --output json | jq -r '.[] | select(.name == "brs-agent-in") | .id')
ibmcloud is security-group-rule-delete vpct-prod-app-sg "$RULE" -f --vpc vpct-prod
ibmcloud is security-group-delete vpct-prod-brs-sg -f --vpc vpct-prod
for n in allow-brs-out allow-brs-replies-in allow-ntp-123-out allow-ntp-123-replies-in allow-ntp-323-out allow-ntp-323-replies-in; do
  ibmcloud is network-acl-rule-delete vpct-prod-app-acl $n -f --vpc vpct-prod
done
```

Next is chapter 48, protecting servers and a database.

## Where these come from

- [Deploying a Data Source Connector](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-deploy_data_source_connector): the connector, its size and the ports.
- [Setting up the instance](https://cloud.ibm.com/docs/backup-recovery?topic=backup-recovery-instance-setup): the location of the connector and the instance.
- [Creating virtual server instances](https://cloud.ibm.com/docs/vpc?topic=vpc-creating-virtual-servers): `instance-create`.
