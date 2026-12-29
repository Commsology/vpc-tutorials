# Scanning the estate with Security and Compliance Center
<!-- evidence: executed -->
<!-- style: v1 -->

Create a Workload Protection instance with compliance scanning on, read the account's results, and fix one failed control on a vpct resource.

This is chapter 66 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 6, Private access and security. It starts after chapter 64. The scan reads the account's resources. It needs no agent on a server.

By the end you can do four things:

- Create a Workload Protection instance with compliance scanning on.
- Open the dashboard and find the compliance results for the account.
- Pick one failed control that names a vpct resource.
- Fix it and check it again.

## Terms used in this tutorial

- **Security and Compliance Center Workload Protection**: IBM's service for workload security and compliance. IBM says it uses functionality from Sysdig Secure.
- **CSPM**: cloud security posture management. The part that scans an account and its resources for compliance.
- **Control**: one check in a compliance policy.
- **Finding**: a control that a resource fails.
- **Posture**: the compliance state of the account's resources, shown as results by policy and control.

## Before you begin

- The lab account is shared. The scan reads every team's resources. You fix only resources whose names start with `vpct-`.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Name |
|---|---|
| Workload Protection instance | `vpct-scc` in us-east |
| App Configuration instance | `vpct-appconfig` in us-east |
| Trusted profile | `vpct-scc-aggregator-reader` |

![The account's resources are collected by the configuration aggregator in App Configuration, which Workload Protection reads. Two IAM trusted profiles give the read access.](images/66/compliance-scan-components.drawio.svg)

The diagram ([editable file](images/66/compliance-scan-components.drawio.svg)) shows four parts, left to right:

1. Your account's resources, in every region.
2. App Configuration, `vpct-appconfig`. Its configuration aggregator collects the settings of those resources. A trusted profile that **Define an aggregation** creates gives it read access to all services.
3. Workload Protection, `vpct-scc`. It reads the collected settings through a second trusted profile, `vpct-scc-aggregator-reader`, and checks them against policies.
4. You, in the dashboard of `vpct-scc`.

## What IBM says about the service

- The instance is created from the catalog tile `Security and Compliance Center Workload Protection`, with a location and a plan, in a resource group.
- CSPM is on by default. With it on, Workload Protection scans your IBM Cloud account and resources for compliance. You can turn it off. IBM's CSPM page says the scan depends on an App Configuration instance with its configuration aggregator, and on a trusted profile that links the two. It says results appear 5 to 10 minutes after provisioning.
- The agent is optional for this chapter. It adds intrusion detection, vulnerability scanning and posture data from hosts. IBM uses one agent for Monitoring and Workload Protection, and says not to install two. Chapter 64 installed it.
- You reach the data through the Compliance page, where you select the instance and click **Open dashboard**.
- IBM's compliance results page is the Sysdig page "Review your Compliance results". The compliance module keeps resources in an inventory.

## Other options

How to check an account against a standard:

| Option | When to pick it | Notes |
|---|---|---|
| Workload Protection with CSPM (this chapter) | Scan the account and hosts from one service | The instance is created from the Workload Protection tile |
| Security and Compliance Center (the older instance) | An account that already has one | Not covered by this chapter |
| Reading the resources yourself | A single check | The tools of chapter 16 and the lab's hygiene check |

## Step 1: Create the instance

From the command line the catalog name is `sysdig-secure`, with the plans `free-trial` and `graduated-tier`:

```sh
ibmcloud resource service-instance-create vpct-scc sysdig-secure free-trial us-east -g vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:66"
```

This creates the instance, but the scan does nothing yet. The scan reads a copy of your account's resource settings that App Configuration holds. Steps 2 to 5 build that copy and connect it.

## Step 2: Create an App Configuration instance

The configuration aggregator is a feature of App Configuration. IBM's two pages disagree on whether the Lite plan has it, so this chapter uses the Basic plan, which both pages allow:

```sh
ibmcloud resource service-instance-create vpct-appconfig apprapp basic us-east -g vpct-lab --tags "project:vpc-tutorials,owner:<your-user-name>,series:6,chapter:66"
```

You use no feature flags or properties. The instance only holds the collected settings.

## Step 3: Define the aggregation and turn collection on

In the console, open `vpct-appconfig` and click **Configuration aggregator**, then **Define an aggregation**. Leave **All regions** selected and click **Save**.

Saving creates a trusted profile with read access to all IAM-enabled and account-management services. That is access to the configuration of every service in the account, so only do this in an account where you may. The page then shows the profile and an **Active collection** of `No active collection`. Switch **Periodic collection** on and confirm. The page shows `Periodic`.

![The Configuration aggregator page of vpct-appconfig: Active collection Periodic, Latest update with the time since the first run, Coverage Entire account, Collection region all, and the Periodic collection switch On.](images/66/aggregator-recording.png)

<!-- ev: aggregator-screenshot -->

## Step 4: Let Workload Protection read the aggregator

Create a second trusted profile. It trusts the `vpct-scc` instance and gives it the Configuration Aggregator Reader and Manager roles on `vpct-appconfig` only:

```sh
ibmcloud iam trusted-profile-create vpct-scc-aggregator-reader -d "Workload Protection reads the config aggregator"
ibmcloud iam trusted-profile-identity-create vpct-scc-aggregator-reader --id <scc-instance-crn> --id-type CRN
ibmcloud iam trusted-profile-policy-create vpct-scc-aggregator-reader --roles "Configuration Aggregator Reader,Manager" --service-name apprapp --service-instance <appconfig-instance-guid>
```

## Step 5: Add the account as a source

In the console, open `vpct-scc`, click **Sources**, then **Add** on the IBM Cloud Account tab. Choose **Use existing**, enter the profile ID and the CRN of `vpct-appconfig`, and click **Add**. The status shows `Configuring`.

The console has no command for this step. The Integrations page of the dashboard shows the account as `Connected` before the Sources page changes from `Configuring`.

![The Sources page of vpct-scc on the IBM Cloud Account tab: one source with the App Configuration instance vpct-appconfig and the status Active.](images/66/sources-account-active.png)

<!-- ev: sources-screenshot -->

## Step 6: Wait for the first results and open them

The Sources page can show `Configuring` for a long time. Check the dashboard instead: click **Open dashboard**, then **Integrations**, **IBM Cloud**. The account shows `Connected`. When **Inventory** lists resources, the first scan has run.

If the source stays `Configuring` and Inventory stays empty, check the trusted profile from Step 4 first. It needs the Viewer and Usage Report Viewer roles on the Enterprise service as well as the App Configuration roles.

Open **Attack Surface**, then **Compliance Findings**. The page shows how many requirements were evaluated, how many fail and how many pass, grouped by policy.

![The Compliance results page of Workload Protection for Entire Infrastructure: 232 requirements evaluated, 108 failing and 124 passing, and the first requirements of the failing policies with their failed and passing control counts.](images/66/compliance-results.png)

<!-- ev: results-screenshot -->

## Step 7: Pick a failed control for a vpct resource

Expand a policy, then a control, to see the resources that fail it. The list holds every team's resources in the account. Look for names that start with `vpct-`. Many controls fail on them, for example network ACL rules open to any address and servers that are not reachable only through a private endpoint.

Choose a control that you can fix without breaking a chapter. This chapter uses **Check whether Flow Logs for VPC is enabled**, which `vpct-hub` fails.

## Step 8: Fix it and check again

Chapter 62 explains flow logs. Create a regional bucket and a flow log for the VPC:

```sh
COS_GUID=$(ibmcloud resource service-instance vpct-cos --output json | jq -r '.[0].guid')
ibmcloud cos bucket-create --bucket vpct-flowlogs-hub-<unique-suffix> --region us-east --class standard --ibm-service-instance-id $COS_GUID
ibmcloud is flow-log-create --bucket vpct-flowlogs-hub-<unique-suffix> --target vpct-hub --target-type vpc --name vpct-hub-flow-log --active true --resource-group-name vpct-lab
```

The results do not change at once. The configuration aggregator collects once a day, and Workload Protection reads what it collected. The aggregator page shows the time of the next run under **Next periodic run**. Switching periodic collection off and on does not start a run. After the next run, open the control again: `vpct-hub` no longer fails it.

## What can go wrong

- The results list other teams' failures. This chapter fixes nothing that is not ours.
- A control fails because a chapter built it that way on purpose, such as the floating IP of chapter 25. Record it rather than fix it.
- Two agents on one host. IBM says not to install two.

## Next steps

Delete what this chapter made. The scan and the App Configuration instance cost money while they exist, and the flow log bucket holds data:

```sh
ibmcloud resource service-instance-delete vpct-scc -f
ibmcloud resource service-instance-delete vpct-appconfig -f
ibmcloud iam trusted-profile-delete vpct-scc-aggregator-reader -f
ibmcloud is flow-log-delete vpct-hub-flow-log -f
ibmcloud cos bucket-delete --bucket vpct-flowlogs-hub-<unique-suffix> --force
```

Step 3 also made a trusted profile with a name IBM chose. Find it in the console under **Manage**, **Access (IAM)**, **Trusted profiles** and delete it.

Chapter 67, on revoking client certificates, completes series 6. It reads ahead, to the VPN server of chapter 72 and the load balancer of chapters 50 and 51. Series 7 starts with chapter 70: a simulated on-premises site.

## Where these come from

- [Getting started with IBM Cloud Security and Compliance Center Workload Protection](https://cloud.ibm.com/docs/workload-protection?topic=workload-protection-getting-started): the instance, CSPM, the agent, the dashboard.
- [Designing observability for IBM Cloud VPC virtual servers](https://cloud.ibm.com/docs/virtualization-solutions?topic=virtualization-solutions-virt-sol-vpc-observability-design-overview): the single agent and its limits.
