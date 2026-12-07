# Monitoring VPC servers with IBM Cloud Monitoring
<!-- evidence: executed -->
<!-- style: v1 -->

Create an IBM Cloud Monitoring instance, install the monitoring agent on one vpct-prod server, and find the server and its metrics in the dashboard.

This is chapter 64 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 6, Private access and security. It starts after chapter 25. The server is `vpct-prod-app-z1-01`. IBM Cloud Monitoring is the service that holds the metrics.

By the end you can do five things:

- Create a Monitoring instance in us-east that receives platform metrics.
- Install the monitoring agent on a server.
- Find the server and its CPU and memory metrics.
- Say what the agent collects and what platform metrics add.
- Say which other agent shares the same install, and why one agent is enough.

![The VPC vpct-prod in region us-east. The monitoring agent on the server vpct-prod-app-z1-01 sends host metrics to the IBM Cloud Monitoring instance vpct-monitoring in the account-wide services row.](images/64/monitoring-agent.drawio.svg)

[Download the diagram](images/64/monitoring-agent.drawio.svg) to open and edit it in draw.io.

The diagram shows what this chapter builds. Grey labels were built in earlier chapters; bold labels are created here.

1. The Monitoring instance `vpct-monitoring` is created in us-east, with the platform metrics switch off.
2. The service key `vpct-monitoring-key` holds the access key and the collector endpoint.
3. The agent is installed on `vpct-prod-app-z1-01`, with the tags `role:app` and `location:us-east`.
4. The agent sends host metrics to the collector on TCP port 6443.

## Terms used in this tutorial

- **IBM Cloud Monitoring**: IBM's metrics service. IBM's pages and some commands still use the names Sysdig and `dragent` for the same agent.
- **Platform metrics**: metrics that IBM Cloud services send to a Monitoring instance in the same region, without an agent.
- **Monitoring agent**: software on a server that collects host metrics and sends them to an instance.
- **Access key**: the secret the agent uses to authenticate to the instance.
- **Collector endpoint**: the address in the region where the agent sends metrics.

## Before you begin

- A server in `vpct-prod` that you can log in to, with a route to the internet (a floating IP or the public gateway of chapter 24), or follow the section "Alternative: a server with no route to the internet" after step 4.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Monitoring instance | `vpct-monitoring` in us-east |
| Agent | on `vpct-prod-app-z1-01` |

## What IBM says about the agent

- The agent authenticates with an access key and collects core infrastructure and network metrics by default.
- IBM lists the types it collects: host (CPU, memory, storage), file and file system, process and network metrics.
- IBM Cloud uses a single unified agent for both Monitoring and Workload Protection. IBM says not to install more than one agent on a host. One agent can collect both kinds of data if the two instances are connected.
- An instance can connect to only one Workload Protection instance, and both must be in the same region.
- A Linux server needs kernel headers for the install. IBM gives the install commands for Debian and Ubuntu and for Red Hat.

## Other options

How to get metrics from a server:

| Option | When to pick it | Notes |
|---|---|---|
| Platform metrics only | A view of the VPC resources without software on the server | No host detail |
| Agent on the server (this chapter) | CPU, memory, disk and process detail | Needs internet access or a route to the collector |
| Agent shared with Workload Protection | Security data as well | Chapter 66 |

## Step 1: Create the instance

The `--parameters` setting turns the platform metrics switch off. The switch is on by default for the whole region of the account. In this shared account other teams' services in us-east would then send their metrics to this instance:

```sh
ibmcloud resource service-instance-create vpct-monitoring sysdig-monitor lite us-east -g vpct-lab \
  --tags "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:64" -p '{"default_receiver": false}'
```

```text
$ ibmcloud resource service-instance-create vpct-monitoring sysdig-monitor lite us-east -g vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:64" -p {"default_receiver": false}
Creating service instance vpct-monitoring in resource group vpct-lab of account <redacted> as <redacted>...
OK
Service instance vpct-monitoring was created.

Name:                   vpct-monitoring
ID:                     crn:v1:bluemix:public:sysdig-monitor:us-east:a/<redacted>:0000015d-0000-4000-8000-00000000015d::
GUID:                   0000015d-0000-4000-8000-00000000015d
Location:               us-east
State:                  active
Type:                   service_instance
Sub Type:
Allow Cleanup:          false
Locked:                 false
One-time credentials:   false
Created at:             2026-10-31T07:11:09Z
Updated at:             2026-10-31T07:11:13Z
Last Operation:
                        Status    create succeeded
                        Message   Completed create instance operation
```
<!-- ev: instance -->

The plan is `lite`. The same commands take `graduated-tier`.

## Step 2: Get the access key and the collector endpoint

A service key holds both:

```sh
ibmcloud resource service-key-create vpct-monitoring-key Manager --instance-name vpct-monitoring --output json > key.json
jq -r '.credentials | keys[]' key.json | grep -i sysdig
jq -r '.credentials["Sysdig Collector Endpoint"]' key.json
```

```text
$ ibmcloud resource service-key-create vpct-monitoring-key Manager --instance-name vpct-monitoring --output json > key.json
$ jq -r '.credentials | keys[]' key.json | grep -i sysdig
Sysdig Access Key
Sysdig Collector Endpoint
Sysdig Customer Id
Sysdig Endpoint
$ jq -r '.credentials["Sysdig Collector Endpoint"]' key.json
ingest.us-east.monitoring.cloud.ibm.com
```
<!-- ev: keyfields -->

Keep `key.json` private and delete it after the install.

## Step 3: Install the agent

IBM's command runs a script from `ibm.biz` as root. Read the script first: it adds the Sysdig package repository, installs the kernel headers and `build-essential`, then installs `draios-agent`. The server needs a route to the internet. The access key goes in on standard input, so it does not appear in the process list:

```sh
KEY=$(jq -r '.credentials["Sysdig Access Key"]' key.json)
COL=$(jq -r '.credentials["Sysdig Collector Endpoint"]' key.json)
ssh ubuntu@<server-address> "read -r K; curl -sL https://ibm.biz/install-sysdig-agent | sudo bash -s -- --access_key \$K --collector $COL --collector_port 6443 --secure true --tags role:app,location:us-east --additional_conf 'sysdig_capture_enabled: false'" <<< "$KEY"
```

```text
$ curl -sL https://ibm.biz/install-sysdig-agent | sudo bash -s -- --access_key <access-key> --collector ingest.us-east.monitoring.cloud.ibm.com --collector_port 6443 --secure true --tags role:app,location:us-east --additional_conf "sysdig_capture_enabled: false"
Setting up draios-agent (14.8.3) ...
Setting up g++ (4:15.2.0-5ubuntu1) ...
update-alternatives: using /usr/bin/g++ to provide /usr/bin/c++ (c++) in auto mode
Setting up build-essential (12.12ubuntu2.26.04.2) ...
Processing triggers for man-db (2.13.1-1build1) ...
Processing triggers for libc-bin (2.43-2ubuntu2.4) ...

Running kernel seems to be up-to-date.

No services need to be restarted.

No containers need to be restarted.

No user sessions are running outdated binaries.

No VM guests are running outdated hypervisor (qemu) binaries on this host.
* Setting access key
* Setting tags
* Setting collector endpoint
* Setting collector port
* Setting connection security
* Adding additional configuration to dragent.yaml
* Restarting the agent
* Enabling the agent
Created symlink '/etc/systemd/system/multi-user.target.wants/dragent.service' → '/usr/lib/systemd/system/dragent.service'.
(took 89s)
```
<!-- ev: install -->

The agent connects to the collector on TCP port 6443. The network ACL of the server's subnet must allow it. The server `vpct-prod-app-z1-01` is in an app subnet, so its ACL is `vpct-prod-app-acl`. The captured run used a temporary test server in a web subnet, so the commands and output in this step name `vpct-prod-web-acl`. Replace the ACL name with `vpct-prod-app-acl` for your server. The web ACL from chapter 22 allows only ports 80 and 443 out, so the agent timed out until these two rules were added, before the deny rules:

```sh
ibmcloud is network-acl-rule-add vpct-prod-web-acl allow outbound tcp 10.20.0.0/16 0.0.0.0/0 --destination-port-min 6443 --destination-port-max 6443 --name allow-monitoring-out-6443 --before-rule-id <deny-all-out-id> --vpc vpct-prod
ibmcloud is network-acl-rule-add vpct-prod-web-acl allow inbound tcp 0.0.0.0/0 10.20.0.0/16 --source-port-min 6443 --source-port-max 6443 --name allow-monitoring-replies-in-6443 --before-rule-id <deny-all-in-id> --vpc vpct-prod
```

```text
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow outbound tcp 10.20.0.0/16 0.0.0.0/0 --destination-port-min 6443 --destination-port-max 6443 --name allow-monitoring-out-6443 --before-rule-name deny-all-out --vpc vpct-prod
Deprecated: '--before-rule-id' option is deprecated, use '--before-rule' option instead.
Adding rule for network ACL r014-0000015e-0000-4000-8000-00000000015e

ID                     0000015f-0000-4000-8000-00000000015f
Name                   allow-monitoring-out-6443
Direction              outbound
Action                 allow
IP version             ipv4
Source                 10.20.0.0/16
Destination            0.0.0.0/0
Protocol               tcp
Min source port        1
$ ibmcloud is network-acl-rule-add vpct-prod-web-acl allow inbound tcp 0.0.0.0/0 10.20.0.0/16 --source-port-min 6443 --source-port-max 6443 --name allow-monitoring-replies-in-6443 --before-rule-name deny-all-in --vpc vpct-prod
Deprecated: '--before-rule-id' option is deprecated, use '--before-rule' option instead.
Adding rule for network ACL r014-0000015e-0000-4000-8000-00000000015e

ID                     00000160-0000-4000-8000-000000000160
Name                   allow-monitoring-replies-in-6443
Direction              inbound
Action                 allow
IP version             ipv4
Source                 0.0.0.0/0
Destination            10.20.0.0/16
Protocol               tcp
Min source port        6443
```
<!-- ev: acl -->

The app subnet's ACL also blocked port 6443 until rules to and from `166.9.0.0/16` were added; see "Alternative: a server with no route to the internet".

IBM's example also sets `--check_certificate false`. This chapter leaves it out, and the install worked.

IBM adds one setting for a Linux server that is not orchestrated: `feature: mode: monitor_light` in `/opt/draios/etc/dragent.yaml`. **This chapter does not use it.** With the setting, the agent connected and then lost the connection every three minutes, and no metrics arrived in seven minutes. Without it, the first metrics arrived 32 seconds after the restart:

```text
$ printf "feature:\n  mode: monitor_light\n" | sudo tee -a /opt/draios/etc/dragent.yaml; sudo systemctl restart dragent
$ sudo grep -E "Lost connection|Connected to collector" /opt/draios/logs/draios.log | tail -3
2026-10-31 07:47:10.775, Information, endpoint:cm_collector_endpoint:857: Connected to collector at host ingest.us-east.monitoring.cloud.ibm.com
2026-10-31 07:50:10.961, Error, cm_socket_endpoint:95: Lost connection (reading header)
2026-10-31 07:50:10.983, Information, endpoint:cm_collector_endpoint:857: Connected to collector at host ingest.us-east.monitoring.cloud.ibm.com
$ curl ... --data-urlencode query=sysdig_host_cpu_used_percent   (7 minutes after the restart)
[]
```
<!-- ev: light -->

Check that the agent runs:

```sh
ssh ubuntu@<server-address> 'sudo systemctl status dragent | head -8'
```

```text
$ sudo cat /opt/draios/etc/dragent.yaml   (access key hidden)
customerid: <access-key>
tags: role:app,location:us-east
collector: ingest.us-east.monitoring.cloud.ibm.com
collector_port: 6443
ssl: true
# BEGIN_ADDITIONAL_CONF
sysdig_capture_enabled: false
# END_ADDITIONAL_CONF
$ sudo systemctl is-active dragent   (after the restart without monitor_light)
active
```
<!-- ev: agent2 -->

## Step 4: Find the server and its metrics

The console shows the same data under **Observability**, then **Monitoring**, then **Open dashboard**. From the command line, ask the instance which agents are connected, then query two host metrics:

```sh
GUID=$(ibmcloud resource service-instance vpct-monitoring --output json | jq -r '.[0].guid')
TOK=$(ibmcloud iam oauth-tokens --output json | jq -r '.iam_token')
curl -s -H "Authorization: $TOK" -H "IBMInstanceID: $GUID" https://us-east.monitoring.cloud.ibm.com/api/agents/connected
curl -s -H "Authorization: $TOK" -H "IBMInstanceID: $GUID" -G --data-urlencode 'query=sysdig_host_cpu_used_percent' https://us-east.monitoring.cloud.ibm.com/prometheus/api/v1/query
curl -s -H "Authorization: $TOK" -H "IBMInstanceID: $GUID" -G --data-urlencode 'query=sysdig_host_memory_used_percent' https://us-east.monitoring.cloud.ibm.com/prometheus/api/v1/query
```

```text
$ curl -s -H "Authorization: $TOK" -H "IBMInstanceID: $GUID" https://us-east.monitoring.cloud.ibm.com/api/agents/connected | jq -c "{total, agents: [.agents[] | {hostName}]}"
{"total":1,"agents":[{"hostName":"vpct-prod-client-z1-01"}]}
$ curl -s -H ... -G --data-urlencode query=sysdig_host_cpu_used_percent https://us-east.monitoring.cloud.ibm.com/prometheus/api/v1/query | jq -c '.data.result[] | {host: .metric.host_hostname, value: .value[1]}'
{"host":"vpct-prod-client-z1-01","value":"0.758"}
$ curl -s -H ... -G --data-urlencode query=sysdig_host_memory_used_percent https://us-east.monitoring.cloud.ibm.com/prometheus/api/v1/query | jq -c '.data.result[] | {host: .metric.host_hostname, value: .value[1]}'
```
<!-- ev: metrics -->

The instance shows the server by its host name, with the tags `role:app` and `location:us-east`.

## Alternative: a server with no route to the internet

The install in Step 3 needs the internet twice: IBM's script adds a package repository, and the default driver downloads a probe. A server in a private subnet has neither. It can still send metrics to the private collector, `ingest.private.us-east.monitoring.cloud.ibm.com`. The name resolves to three addresses in `166.9.0.0/16`, the service endpoints of IBM Cloud, on port 6443.

1. **Get the slim package on a machine that has internet.** The default package, `draios-agent`, depends on `dkms` and the kernel-module driver. The slim package, `draios-agent-slim`, has no dependencies and works with the Universal eBPF driver, which needs kernel 5.8 or later. The package is 330 MB. IBM's install script takes it from `https://download.sysdig.com/stable/deb/stable-amd64/`. Copy it to the server through the jump host:

```sh
curl -sLO https://download.sysdig.com/stable/deb/stable-amd64/draios-14.8.3-x86_64-agent-slim.deb
scp -o ProxyCommand="ssh -W %h:%p ubuntu@<jump-host-address>" draios-14.8.3-x86_64-agent-slim.deb ubuntu@<server-address>:/tmp/slim.deb
```

2. **Open port 6443 to the service endpoints in the subnet's network ACL.** The server's security group already allowed all outbound traffic. Add two rules before the deny rules, limited to `166.9.0.0/16`:

```sh
ibmcloud is network-acl-rule-add vpct-prod-app-acl allow outbound tcp 10.20.0.0/16 166.9.0.0/16 --destination-port-min 6443 --destination-port-max 6443 --name allow-monitoring-out-6443 --before-rule deny-all-out
ibmcloud is network-acl-rule-add vpct-prod-app-acl allow inbound tcp 166.9.0.0/16 10.20.0.0/16 --source-port-min 6443 --source-port-max 6443 --name allow-monitoring-replies-in-6443 --before-rule deny-all-in
```

3. **Install the package and write the settings that IBM's script would write.** The access key goes in on standard input, as in step 3. In `/etc/default/dragent` the driver line must not start with `export`: systemd ignores such a line, and the agent then falls back to the kernel-module driver and tries to download a probe.

```sh
ssh ubuntu@<server-address> 'sudo dpkg -i /tmp/slim.deb'
printf 'customerid: %s\ntags: role:app,location:us-east\ncollector: ingest.private.us-east.monitoring.cloud.ibm.com\ncollector_port: 6443\nssl: true\nsysdig_capture_enabled: false\n' "$KEY" | ssh ubuntu@<server-address> 'sudo tee -a /opt/draios/etc/dragent.yaml >/dev/null; echo SYSDIG_AGENT_DRIVER=universal_ebpf | sudo tee -a /etc/default/dragent >/dev/null; sudo systemctl restart dragent'
```

4. **Check.** The log names the private collector, and step 4's query lists the server:

```text
$ sudo grep "Sent msgtype=1" /opt/draios/logs/draios.log | tail -1
... Sent msgtype=1 (METRICS) len=11010 to collector at host=ingest.private.us-east.monitoring.cloud.ibm.com port=6443
$ curl ... /api/agents/connected
{"total":1,"agents":["vpct-prod-app-z1-01"]}
```
<!-- ev: private -->

## What can go wrong

- The host never appears. Check that the server can reach the collector on port 6443: the route to the internet, the network ACL, the access key and the endpoint region.
- Two agents on one host. IBM says not to install more than one.
- The platform metrics switch is on in a shared account. Other teams' metrics reach this instance.
- The `monitor_light` setting: the agent connected but sent no metrics here.
- A network ACL that does not allow port 6443. The agent logs `connect timed out`.

## Next steps

Chapter 65 sends server logs to IBM Cloud Logs. Chapter 66 can reuse this agent for Workload Protection.

To remove the agent, the key and the instance, and then the two ACL rules (`<acl-name>` is the ACL you added them to):

```sh
ssh ubuntu@<server-address> 'sudo service dragent stop; sudo apt-get -y remove draios-agent'
ibmcloud resource service-key-delete vpct-monitoring-key -f
ibmcloud resource service-instance-delete vpct-monitoring -f
ibmcloud is network-acl-rule-delete <acl-name> <rule-id> --vpc vpct-prod -f
```

```text
$ sudo service dragent stop; sudo apt-get -y remove draios-agent
After this operation, 17.4 kB disk space will be freed.
(Reading database ... 
(Reading database ... 5%
(Reading database ... 10%
(Reading database ... 15%
(Reading database ... 20%
(Reading database ... 25%
(Reading database ... 30%
(Reading database ... 35%
(Reading database ... 40%
(Reading database ... 45%
(Reading database ... 50%
(Reading database ... 55%
(Reading database ... 60%
(Reading database ... 65%
(Reading database ... 70%
(Reading database ... 75%
(Reading database ... 80%
(Reading database ... 85%
(Reading database ... 90%
(Reading database ... 95%
(Reading database ... 100%
(Reading database ... 94481 files and directories currently installed.)
Removing draios-agent (14.8.3) ...
inactive
$ ibmcloud resource service-key-delete vpct-monitoring-key -f
OK
Service key vpct-monitoring-key with ID crn:v1:bluemix:public:sysdig-monitor:us-east:a/<redacted>:0000015d-0000-4000-8000-00000000015d:resource-key:00000161-0000-4000-8000-000000000161 is deleted successfully
$ ibmcloud resource service-instance-delete vpct-monitoring -f
OK
Service instance vpct-monitoring with ID crn:v1:bluemix:public:sysdig-monitor:us-east:a/<redacted>:0000015d-0000-4000-8000-00000000015d:: is deleted successfully
$ ibmcloud resource service-instances --service-name sysdig-monitor   (afterwards, reclamation)
```
<!-- ev: teardown -->

## Where these come from

- [Monitoring an Ubuntu Linux VPC server instance](https://cloud.ibm.com/docs/monitoring?topic=monitoring-ubuntu): the install command, the kernel headers, `monitor_light`, the dashboard.
- [Designing observability for IBM Cloud VPC virtual servers](https://cloud.ibm.com/docs/virtualization-solutions?topic=virtualization-solutions-virt-sol-vpc-observability-design-overview): the unified agent and its limits.
