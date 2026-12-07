# Collecting server logs with the IBM Cloud Logs agent
<!-- evidence: executed -->
<!-- style: v1 -->

Create an IBM Cloud Logs instance, install the logging agent on one vpct-prod server, write a test log line, and find it in the instance.

This is chapter 65 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 6, Private access and security. It starts after chapters 63 and 64. The server is `vpct-prod-app-z1-01`. The agent sends the files under `/var/log` to the instance.

By the end you can do five things:

- Create an IBM Cloud Logs instance in us-east.
- Create a trusted profile that may only send logs, and link it to a server.
- Install the logging agent and set its application and subsystem names.
- Write a test line and find it in the instance.
- Say which of IBM's pages for the agent is wrong.

![The VPC vpct-prod in region us-east. The logging agent on the server vpct-prod-app-z1-01 sends log lines to the IBM Cloud Logs instance vpct-logs in the account-wide services row. The trusted profile vpct-logs-profile is linked to the server.](images/65/logging-agent.drawio.svg)

[Download the diagram](images/65/logging-agent.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The Logs instance `vpct-logs` is created in us-east.
2. The trusted profile `vpct-logs-profile` has the role Sender on that instance only. It is linked to the server when the server is created.
3. The logging agent on `vpct-prod-app-z1-01` has the application name `vpct-prod` and the subsystem name `app`.
4. The agent sends the lines of the log files to the private ingress address of the instance, on port 3443.

## Terms used in this tutorial

- **IBM Cloud Logs**: IBM's log service. It stores, searches and alerts on logs.
- **Logging agent**: software on a server, based on Fluent Bit, that reads log files and sends them to an instance.
- **Application name and subsystem name**: two fields each log line must carry. The agent sets defaults. The application name defaults to the host name and the subsystem name to `not-found`.
- **Sender**: the IAM role the agent needs to send logs.
- **Service ID**: an identity for software, with its own API keys.
- **Trusted profile**: an identity that a virtual server can use without a key. It needs the metadata service on and a link made when the server is created.

## Before you begin

- An Ubuntu 24 server in `vpct-prod` that you can log in to through a jump host. The private path needs no route to the internet. The "Alternative" section needs one.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Logs instance | `vpct-logs` in us-east |
| Trusted profile | `vpct-logs-profile` |
| Agent | on `vpct-prod-app-z1-01`, application `vpct-prod`, subsystem `app` |

## What IBM says about the agent

- The agent runs as a Linux daemon under systemd and is managed with `systemctl`. The service is `fluent-bit`.
- Supported Linux systems: Red Hat 8 and 9, Ubuntu 22 and 24, Debian 12.
- The default input reads files that match `/var/log/**/*.log`. A file such as `/var/log/syslog` does not match.
- The agent authenticates with a service ID API key or a trusted profile. A trusted profile needs the metadata service on the server and the profile linked when the server is created.
- The role for sending is `Sender`.
- The configuration script sets the target host, the port 443, the authorization mode and the key.

## Other options

Where logs from a VPC can go:

| Option | When to pick it | Notes |
|---|---|---|
| Agent on the server (this chapter) | Application and system log files | Needs a route and an identity |
| Platform logs through Logs Routing | Logs that VPC itself produces | IBM's VPC logging page; not built here |
| Flow logs | Network traffic | Object Storage only; chapter 62 |

## Step 1: Create the instance

```sh
ibmcloud resource service-instance-create vpct-logs logs standard us-east -g vpct-lab \
  --tags "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:65"
GUID=$(ibmcloud resource service-instance vpct-logs --output json | jq -r '.[0].guid')
ibmcloud resource service-instance vpct-logs --output json | jq -c '.[0].extensions | {external_ingress, external_ingress_private}'
```

```text
$ ibmcloud resource service-instance-create vpct-logs logs standard us-east -g vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:65"
Creating service instance vpct-logs in resource group vpct-lab of account <redacted> as <redacted>...
OK
Service instance vpct-logs was created.

Name:                   vpct-logs
ID:                     crn:v1:bluemix:public:logs:us-east:a/<redacted>:<instance-guid>::
GUID:                   <instance-guid>
Location:               us-east
State:                  provisioning
Type:                   service_instance
Sub Type:
Allow Cleanup:          false
Locked:                 false
One-time credentials:   false
Created at:             2026-10-31T08:00:50Z
Updated at:             2026-10-31T08:00:53Z
Last Operation:
                        Status    create in progress
                        Message   Started create instance operation

$ ibmcloud resource service-instance vpct-logs --output json | jq -r ".[0].extensions | {external_ingress, external_ingress_private, external_api}"
{"external_ingress":"<instance-guid>.ingress.us-east.logs.cloud.ibm.com","external_ingress_private":"<instance-guid>.ingress.private.us-east.logs.cloud.ibm.com"}
```
<!-- ev: c1 -->

The plan is `standard`. The create call returns while the state is `provisioning`; wait until it is `active`. The public ingress endpoint is `<GUID>.ingress.us-east.logs.cloud.ibm.com`.

## Step 2: Make a trusted profile that can only send

A server that is linked to a trusted profile gets its token from the metadata service. No key is stored on it. Create the profile and give it the role `Sender` on this instance only:

```sh
ibmcloud iam trusted-profile-create vpct-logs-profile --description "lets vpct servers send logs to vpct-logs"
ibmcloud iam trusted-profile-policy-create vpct-logs-profile --roles Sender --service-name logs --service-instance $GUID
```

```text
$ ibmcloud iam trusted-profile-create vpct-logs-profile --description "lets vpct servers send logs to vpct-logs"
Creating trusted profile vpct-logs-profile
OK

Trusted Profile vpct-logs-profile is successfully created

Name:          vpct-logs-profile
ID:            Profile-<id>
Description:   lets vpct servers send logs to vpct-logs
CRN:           crn:v1:bluemix:public:iam-identity::a/<redacted>::profile:Profile-<id>

$ ibmcloud iam trusted-profile-policy-create vpct-logs-profile --roles Sender --service-name logs --service-instance $GUID
Creating policy
OK
Trusted profile policy is successfully created


Policy ID:   00000162-0000-4000-8000-000000000162
Version:     1-000000000000e5a0000000000000000a
Subject:     iam-Profile-<id>
Roles:       Sender
Resources:
             Service Name       logs
             Service Instance   <instance-guid>
```
<!-- ev: out1 -->

Create the server with the metadata service on and the profile linked. IBM says the link must be made when the server is created:

```sh
ibmcloud is instance-create vpct-prod-app-z1-01 vpct-prod us-east-1 bx2-2x8 vpct-prod-app-z1 --image <image-name> --keys vpct-lab-key \
  --metadata-service true --default-trusted-profile vpct-logs-profile --default-trusted-profile-auto-link true \
  <the other options from chapter 25>
ibmcloud iam trusted-profile-links vpct-logs-profile
```

```text
$ ibmcloud iam trusted-profile-links vpct-logs-profile
Getting all links to compute resources of trusted profile ID Profile-<id> under <redacted> as <redacted>...
OK

ID:        ClaimRule-<id>
CR Type:   VSI
```
<!-- ev: out2 -->

The server needs three outbound rules in its security group: 443 for the private IAM endpoint, 53 for DNS, and TCP 80 to `169.254.169.254` for the metadata service. Without the last one the agent logs `Failed to obtain token ... dial tcp 169.254.169.254:80: i/o timeout`:

```sh
ibmcloud is security-group-rule-add <server-group> outbound tcp --port-min 80 --port-max 80 --remote 169.254.169.254/32 --name private-metadata-out --vpc vpct-prod
```

```text
$ ibmcloud is security-group-rule-add vpct-prod-private-sg outbound tcp --port-min 80 --port-max 80 --remote 169.254.169.254/32 --name private-metadata-out --vpc vpct-prod
Creating rule for security group vpct-prod-private-sg

ID                     r014-00000163-0000-4000-8000-000000000163
Direction              outbound
IP version             ipv4
Protocol               tcp
Min destination port   80
Max destination port   80
Local                  0.0.0.0/0
Name                   private-metadata-out
```
<!-- ev: out3 -->

## Step 3: Install the agent over the private network

The server has no floating IP and no public gateway, so it has no route to the internet:

```text
$ ssh ubuntu@<server> "curl -s -m 5 -o /dev/null -w %{http_code} https://example.com || echo no-internet"   (the server has no public route)
000
no internet (curl exit 28)
$ scp -o ProxyJump=ubuntu@<jump-host> logs-router-agent-ubuntu24-1.9.1.deb ubuntu@<server>:/tmp/
$ sudo dpkg -i /tmp/logs-router-agent-ubuntu24-1.9.1.deb
Unpacking logs-router-agent (1.9.1) ...
Setting up logs-router-agent (1.9.1) ...
logs-router-agent 1.9.1
```

The package comes from IBM's release notes page (IBM's `logs-router-agent-ubuntu24-1.9.1.deb`, with its `.sha256` file). Download it and check it on your laptop as in "Alternative: API key and public endpoints", then copy it through a jump host (`ssh -J`, or `scp -o ProxyJump=...`). The checksum comes from the same bucket as the package, so it detects a damaged download, not a replaced one.

Run IBM's configuration script. Use the private ingress address, the private IAM endpoint (`-i PrivateProduction`) and the trusted profile:

```sh
ING=$(ibmcloud resource service-instance vpct-logs --output json | jq -r '.[0].extensions.external_ingress_private')
ssh ubuntu@<server-address> "sudo /opt/fluent-bit/bin/post-config.sh -h $ING -p 3443 -a VSITrustedProfile -d <trusted-profile-id> -i PrivateProduction --application-name vpct-prod --subsystem-name app"
ssh ubuntu@<server-address> 'sudo systemctl daemon-reload && sudo systemctl restart fluent-bit && systemctl is-active fluent-bit'
```

**The port is 3443, not 443.** IBM's ingress page says port 443 is for a VPE gateway and 3443 for a service endpoint, and the server reaches the private address `166.9.0.0/16` over the service endpoint. With 443 the TLS handshake was closed by the server and the agent logged `target is not reachable ... EOF`. Port 3443 must also be open in the security group and in the subnet's network ACL:

```sh
ibmcloud is security-group-rule-add <server-group> outbound tcp --port-min 3443 --port-max 3443 --remote 166.9.0.0/16 --name private-logs-out-3443 --vpc vpct-prod
ibmcloud is network-acl-rule-add <acl> allow outbound tcp 10.20.0.0/16 166.9.0.0/16 --destination-port-min 3443 --destination-port-max 3443 --name allow-logs-out-3443 --before-rule-id <deny-all-out-id> --vpc vpct-prod
ibmcloud is network-acl-rule-add <acl> allow inbound tcp 166.9.0.0/16 10.20.0.0/16 --source-port-min 3443 --source-port-max 3443 --name allow-logs-replies-in-3443 --before-rule-id <deny-all-in-id> --vpc vpct-prod
```

```text
$ sudo /opt/fluent-bit/bin/post-config.sh -h <instance-guid>.ingress.private.us-east.logs.cloud.ibm.com -p 443 -a VSITrustedProfile -d <trusted-profile-id> -i PrivateProduction --application-name vpct-prod --subsystem-name app
Target Path: /logs/v1/singles
Authentication Mode: VSITrustedProfile
IAM Environment: PrivateProduction
Using Trusted Profile for authentication: Profile-<id>
VSI Secure Access: vsi_secure_access_enabled false
Subsystem Name: app
Application Name: vpct-prod
Generating outputs.conf ...
Created outputs.conf at /etc/fluent-bit/outputs.conf
Generating env.conf ...
Created env.conf at /etc/fluent-bit/env.conf
Restarting Fluent Bit service
Created symlink /etc/systemd/system/multi-user.target.wants/fluent-bit.service → /usr/lib/systemd/system/fluent-bit.service.
IBM Cloud Logs agent is active and running!
$ sudo systemctl daemon-reload && sudo systemctl restart fluent-bit && systemctl is-active fluent-bit
active
$ sudo ... post-config.sh -h <private-ingress> -p 3443 -a VSITrustedProfile -d <trusted-profile-id> -i PrivateProduction --application-name vpct-prod --subsystem-name app
Generating env.conf ...
Created env.conf at /etc/fluent-bit/env.conf
Restarting Fluent Bit service
IBM Cloud Logs agent is active and running!
$ sudo systemctl daemon-reload && sudo systemctl restart fluent-bit && systemctl is-active fluent-bit
active
$ ibmcloud is security-group-rule-add vpct-prod-private-sg outbound tcp --port-min 3443 --port-max 3443 --remote 166.9.0.0/16 --name private-logs-out-3443 --vpc vpct-prod
Min destination port   3443
Max destination port   3443
Name                   private-logs-out-3443
Remote                 166.9.0.0/16
$ ibmcloud is network-acl-rule-add vpct-prod-app-acl allow outbound tcp 10.20.0.0/16 166.9.0.0/16 --destination-port-min 3443 --destination-port-max 3443 --name allow-logs-out-3443 --before-rule-id <deny-all-out-id> --vpc vpct-prod
ID                     00000164-0000-4000-8000-000000000164
Name                   allow-logs-out-3443
$ ibmcloud is network-acl-rule-add vpct-prod-app-acl allow inbound tcp 166.9.0.0/16 10.20.0.0/16 --source-port-min 3443 --source-port-max 3443 --name allow-logs-replies-in-3443 --before-rule-id <deny-all-in-id> --vpc vpct-prod
ID                     00000165-0000-4000-8000-000000000165
Name                   allow-logs-replies-in-3443
```
<!-- ev: out4 -->

## Step 4: Write a test line and find it

The default input is `/var/log/**/*.log`. **That matches files in subdirectories of `/var/log` only.** Write to a subdirectory, then query the instance from the command line. The plug-in needs the instance's API address:

```sh
ssh ubuntu@<server-address> 'sudo mkdir -p /var/log/vpct && echo "vpct chapter 65 test line $(date -u +%FT%TZ)" | sudo tee -a /var/log/vpct/test.log'
ibmcloud logs config set service-url "https://$GUID.api.us-east.logs.cloud.ibm.com"
ibmcloud logs query --query "source logs | filter \$d.applicationName == 'vpct-prod'" --since 30m --output json
```

```text
vpct chapter 65 test line 2026-10-31T11:48:19Z
$ ibmcloud logs query --query "source logs | filter $d.applicationName == 'vpct-prod'" --since 30m --output json
(34 seconds after the line was written, once port 3443 was open)
timestamp: 2026-10-31T11:48:19.778728165
user_data: {"applicationName":"vpct-prod","file":"/var/log/vpct/test.log","log":"vpct chapter 65 test line 2026-10-31T11:43:25Z","meta":{"hostname":"vpct-prod-app-z1-01"},"subsystemName":"app","tag":"host.var.log.vpct.test.log"}
```
<!-- ev: out5 -->

The record has `applicationName` `vpct-prod`, `subsystemName` `app`, the file name, `meta.hostname` and the line in `log`. The query ran from the laptop, which reads the instance over its public API address. The dashboard shows the same record.

## Alternative: API key and public endpoints

Use this for a server that was created without the profile link, or that has a route to the internet. The steps use a server in the web subnet with a floating IP. The public ingress address is `<GUID>.ingress.us-east.logs.cloud.ibm.com`, port 443, and the public IAM endpoint is the default.

### Identity: a service ID and a key

Create a service ID, give it the role `Sender` on this instance only, and make an API key:

```sh
ibmcloud iam service-id-create vpct-logs-sender --description "sends logs to vpct-logs"
ibmcloud iam service-policy-create vpct-logs-sender --roles Sender --service-name logs --service-instance $GUID
ibmcloud iam service-api-key-create vpct-logs-sender-key vpct-logs-sender --file key.json
```

```text
$ ibmcloud iam service-id-create vpct-logs-sender --description "sends logs to vpct-logs"
Creating service ID vpct-logs-sender bound to current account as <redacted>...
OK
Service ID vpct-logs-sender is created successfully

ID            ServiceId-<id>
Name          vpct-logs-sender
Description   sends logs to vpct-logs
CRN           crn:v1:bluemix:public:iam-identity::a/<redacted>::serviceid:ServiceId-<id>
Version       1-000000000000e5a0000000000000000b
Locked        false
$ ibmcloud iam service-policy-create vpct-logs-sender --roles Sender --service-name logs --service-instance $GUID
Creating policy under current account for service ID vpct-logs-sender as <redacted>...
OK
Service policy is successfully created

Policy ID:   00000166-0000-4000-8000-000000000166
Version:     1-000000000000e5a0000000000000000c
Subject:     iam-ServiceId-<id>
Roles:       Sender
Resources:
             Service Name       logs
             Service Instance   <instance-guid>

$ ibmcloud iam service-api-key-create vpct-logs-sender-key vpct-logs-sender --file key.json   (key not shown)
OK
```
<!-- ev: c2 -->

Delete `key.json` after the install.

### Install and configure with the key

IBM's release notes page for the agent lists the packages. The page does not say that Ubuntu 26.04, the image the series uses elsewhere, is not on IBM's list; use an Ubuntu 24 server. Download the `.deb` and its `.sha256` file from IBM's bucket, check the checksum, copy the package to the server and install it. The checksum comes from the same bucket as the package, so it detects a damaged download, not a replaced one:

```sh
B=https://logs-router-agent-install-packages.s3.us.cloud-object-storage.appdomain.cloud
curl -sfO $B/logs-router-agent-ubuntu24-1.9.1.deb
curl -sfO $B/logs-router-agent-ubuntu24-1.9.1.deb.sha256
sha256sum -c logs-router-agent-ubuntu24-1.9.1.deb.sha256
scp logs-router-agent-ubuntu24-1.9.1.deb ubuntu@<server-address>:/tmp/
ssh ubuntu@<server-address> 'sudo dpkg -i /tmp/logs-router-agent-ubuntu24-1.9.1.deb'
```

```text
$ curl -sO https://logs-router-agent-install-packages.s3.us.cloud-object-storage.appdomain.cloud/logs-router-agent-ubuntu24-1.9.1.deb  (and the .sha256 file)
128 .
320 ..
41089078 logs-router-agent-ubuntu24-1.9.1.deb
103 logs-router-agent-ubuntu24-1.9.1.deb.sha256
$ cat logs-router-agent-ubuntu24-1.9.1.deb.sha256
9c4cd882493a69dc09e500cd567d35ba0e95a05e40469ddaf3f22400fb5068d1  logs-router-agent-ubuntu24-1.9.1.deb
$ sha256sum -c logs-router-agent-ubuntu24-1.9.1.deb.sha256
logs-router-agent-ubuntu24-1.9.1.deb: OK
$ scp logs-router-agent-ubuntu24-1.9.1.deb ubuntu@<server>:/tmp/
$ sudo dpkg -i /tmp/logs-router-agent-ubuntu24-1.9.1.deb
Selecting previously unselected package logs-router-agent.
(Reading database ... 77580 files and directories currently installed.)
Preparing to unpack .../logs-router-agent-ubuntu24-1.9.1.deb ...
Unpacking logs-router-agent (1.9.1) ...
Setting up logs-router-agent (1.9.1) ...
-rwxr-xr-x 1 root root 4571 Aug 10 20:04 /opt/fluent-bit/bin/post-config.sh
logs-router-agent 1.9.1
```
<!-- ev: c3 -->

Run IBM's configuration script with the public ingress address and the public IAM endpoint. The key goes in on standard input, so it does not appear in the process list:

```sh
ING=$(ibmcloud resource service-instance vpct-logs --output json | jq -r '.[0].extensions.external_ingress')
KEY=$(jq -r '.apikey' key.json)
ssh ubuntu@<server-address> "read -r K; sudo /opt/fluent-bit/bin/post-config.sh -h $ING -p 443 -a IAMAPIKey -k \$K --application-name vpct-prod --subsystem-name app" <<< "$KEY"
ssh ubuntu@<server-address> 'sudo systemctl daemon-reload && sudo systemctl restart fluent-bit && systemctl is-active fluent-bit'
```

```text
$ sudo /opt/fluent-bit/bin/post-config.sh -h <instance-guid>.ingress.us-east.logs.cloud.ibm.com -p 443 -a IAMAPIKey -k <api-key> --application-name vpct-prod --subsystem-name app
IAM Environment: Production
Using IAM API Key for authentication
VSI Secure Access: vsi_secure_access_enabled false
Subsystem Name: app
Application Name: vpct-prod
Generating outputs.conf ...
Created outputs.conf at /etc/fluent-bit/outputs.conf
Generating env.conf ...
Created env.conf at /etc/fluent-bit/env.conf
Restarting Fluent Bit service
Created symlink /etc/systemd/system/multi-user.target.wants/fluent-bit.service → /usr/lib/systemd/system/fluent-bit.service.
IBM Cloud Logs agent is active and running!
$ sudo systemctl daemon-reload && sudo systemctl restart fluent-bit && systemctl is-active fluent-bit
active
```
<!-- ev: c4 -->

### Test line with the key

The default input is `/var/log/**/*.log`. **That matches files in subdirectories of `/var/log` only.** The agent watched `/var/log/landscape/sysinfo.log` and `/var/log/unattended-upgrades/unattended-upgrades-shutdown.log`, and did not watch `/var/log/vpct-test.log`, `/var/log/auth.log` or `/var/log/dpkg.log`. A line written to `/var/log/vpct-test.log` never arrived. Write to a subdirectory:

```sh
ssh ubuntu@<server-address> 'sudo mkdir -p /var/log/vpct && echo "vpct chapter 65 test line $(date -u +%FT%TZ)" | sudo tee -a /var/log/vpct/test.log'
```

```text
$ sudo journalctl -u fluent-bit | grep inotify_fs_add | sed ... | awk {print $NF}   (files the agent watches)
/var/log/landscape/sysinfo.log
/var/log/unattended-upgrades/unattended-upgrades-shutdown.log
$ sudo mkdir -p /var/log/vpct && echo "vpct chapter 65 test line $(date -u +%FT%TZ)" | sudo tee -a /var/log/vpct/test.log
vpct chapter 65 test line 2026-10-31T08:14:01Z
```
<!-- ev: c5 -->

Query the instance from the command line. The plug-in needs the instance's API address:

```sh
ibmcloud logs config set service-url "https://$GUID.api.us-east.logs.cloud.ibm.com"
ibmcloud logs query --query "source logs | filter \$d.applicationName == 'vpct-prod'" --since 30m --output json
```

```text
$ ibmcloud logs query --query "source logs | filter \$d.applicationName == 'vpct-prod'" --since 30m --output json
(34 seconds after the line was written)
timestamp: 2026-10-31T08:14:04.486177758
user_data: {"applicationName":"vpct-prod","file":"/var/log/vpct/test.log","log":"vpct chapter 65 test line 2026-10-31T08:14:01Z","meta":{"hostname":"vpct-prod-client-z1-01"},"subsystemName":"app","tag":"host.var.log.vpct.test.log"}
```
<!-- ev: c6 -->

The record has `applicationName` `vpct-prod`, `subsystemName` `app`, the file name, `meta.hostname` and the line in `log`. It was in the instance 3 seconds after it was written, and the query found it 34 seconds later. The dashboard shows the same record.

## Where IBM's page is wrong

IBM's page on deploying the logging agent for Linux ends with "Uninstalling the agent". It gives `sudo apt-get remove draios-agent` and `sudo yum erase draios-agent`. `draios-agent` is the monitoring agent of chapter 64. The logging agent's package is `logs-router-agent`, and its service is `fluent-bit`. The release notes page also links the RHEL 8 checksum file with 1.9.1 in the link text and 1.0.1 in the address.

## What can go wrong

- No lines arrive. Check that the file is in a subdirectory of `/var/log` and its name ends in `.log`, that `fluent-bit` is active, and that the server can reach the ingress endpoint.
- The agent logs `Failed to obtain token ... 169.254.169.254:80: i/o timeout`. The server's security group blocks the metadata service.
- The agent logs `target is not reachable ... EOF` on the private ingress address. The port is 443 where the agent needs 3443, or 3443 is blocked by the security group or the network ACL.
- IAM authentication fails. A server with no public internet must use `-i PrivateProduction`; the private IAM endpoint worked on this server.
- Two agents on one host. The logging agent and the monitoring agent are different programs and can share a server.

## Next steps

Remove the agent, the trusted profile and the instance, and the three network rules:

```sh
ssh ubuntu@<server-address> 'sudo systemctl stop fluent-bit && sudo systemctl disable fluent-bit; sudo apt-get -y remove logs-router-agent'
ibmcloud iam trusted-profile-delete vpct-logs-profile -f
ibmcloud resource service-instance-delete vpct-logs -f
```

For the alternative, also delete the key and the service ID:

```sh
ibmcloud iam service-api-key-delete vpct-logs-sender-key vpct-logs-sender -f
ibmcloud iam service-id-delete vpct-logs-sender -f
```

```text
$ sudo systemctl stop fluent-bit && sudo systemctl disable fluent-bit; sudo apt-get -y remove logs-router-agent
Removed "/etc/systemd/system/multi-user.target.wants/fluent-bit.service".
Removing logs-router-agent (1.9.1) ...
(the package is removed; its configuration files stay until it is purged)
$ ibmcloud iam service-api-key-delete vpct-logs-sender-key vpct-logs-sender -f
Service ID API key vpct-logs-sender-key ApiKey-00000167-0000-4000-8000-000000000167 is deleted
$ ibmcloud iam service-id-delete vpct-logs-sender -f
Service ID vpct-logs-sender is deleted
$ ibmcloud resource service-instance-delete vpct-logs -f
OK
Service instance vpct-logs with ID crn:v1:bluemix:public:logs:us-east:a/<redacted>:<instance-guid>:: is deleted successfully
```
<!-- ev: c7 -->

Chapter 66 scans the estate with Security and Compliance Center.

## Where these come from

- [The Logging agent](https://cloud.ibm.com/docs/cloud-logs?topic=cloud-logs-agent-about): what the agent is, supported systems, authorization methods.
- [Deploying the Logging agent for Linux](https://cloud.ibm.com/docs/cloud-logs?topic=cloud-logs-agent-linux): the install, the configuration script, the default input.
