# Changing the estate with Terraform and finding drift
<!-- evidence: executed -->
<!-- style: v1 -->

Change one variable of the estate module, read the plan, apply it, then change a resource by hand and find the drift with a refresh-only plan.

This is chapter 95 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 9, End to end. It starts after chapter 90. The estate is code, applied from `terraform/estate/`. This chapter makes a change the way a team would, through the code, and shows what happens when someone changes it another way. It ends with the command that runs the same check in a Schematics workspace.

By the end you can do six things:

- Change a variable of the module and read the plan.
- Apply the change and check the result.
- Change a resource by hand.
- Find the drift with a refresh-only plan.
- Put the resource back by applying the module.
- Say what drift detection does not see.

![A person runs Terraform in terraform/estate/. A new admin address changes two network ACLs through the module. A tag added by hand to the VPC vpct-dev is found by a refresh-only plan.](images/95/estate-drift.drawio.svg)

[Download the diagram](images/95/estate-drift.drawio.svg) to open and edit it in draw.io.

The diagram shows the two changes made in this chapter. The estate was built in chapter 90; bold labels are changed here.

1. The fourth address in `admin_cidrs` is added and applied; the apply updates two network ACLs in place, and the address is removed again in the end.
2. The tag `tag:drift-demo` is added to `vpct-dev` by hand with the CLI (dashed arrow).
3. The refresh-only plan reports the new tag as a change to `tags` on `vpct-dev`.

## Terms used in this tutorial

- **Drift**: a difference between the infrastructure and the Terraform state that describes it.
- **Refresh-only plan**: a plan that reads the infrastructure, compares it with the state and changes nothing. It is what a drift check does.
- **Plan**: the list of changes an apply would make.
- **State**: the record of what the module deployed.

## Before you begin

- Chapter 90 done: the module applied at `series = 9`, with the estate checks passing.
- Terraform installed, and `IC_API_KEY` set in your shell.
- The CLI logged in and targeted:

```sh
ibmcloud target -r us-east -g vpct-lab
```

## What this chapter builds

| What | Change |
|---|---|
| The variable `admin_cidrs` | a fourth address added, then removed |
| A hand change | a tag added to `vpct-dev` with the CLI |

## What IBM says about drift

- Drift is any difference between the deployed infrastructure and the state. The most frequent cause is a manual change.
- IBM lists the causes: adding or removing resources from the template without applying, changing resource definitions, manual changes, and other automation tools.
- Terraform cannot detect changes it does not manage: an application installed on a server, for example.
- A drift job needs a state file: apply the workspace first. Without it the job fails with "Drift cannot be executed since state file doesn't exist."
- A drift job logs a table of resource, operation, attribute and drift value.
- The CLI command is `ibmcloud schematics job run --command-object workspace --command-object-id <workspace_id> --command-name drift`.

## Other options

How to change an estate:

| Option | When to pick it | Notes |
|---|---|---|
| Change a variable and apply (this chapter) | A change the code allows | The plan shows it first |
| Edit the module | A change to the code | A new plan for everyone |
| Change the resource by hand | An emergency | The next apply may undo it |
| Run the same module in a Schematics workspace | You want a shared state and logs | The drift job in this chapter |

## Step 1: Change the variable and plan

The module has no instance profile variable, so the change is the list of admin addresses, which is a variable. Add one address to the list in your variables file, then plan:

```sh
terraform plan -input=false -var series=9 -var-file=est-plus.tfvars -out=plus.tfplan
```

```text
$ terraform plan -input=false -var series=9 -var-file=est-plus.tfvars -out=plus.tfplan     (admin_cidrs with a fourth address, 192.0.2.10/32)
Plan: 4 to add, 4 to change, 0 to destroy.
  ibm_is_security_group_rule.bastion_ssh_in["192.0.2.10/32"] will be created
  ibm_is_security_group_rule.shared_svc["svc-ssh-in-192-0-2-10-32"] will be created
  ibm_is_security_group_rule.web_ping_in["192.0.2.10/32"] will be created
  ibm_is_security_group_rule.web_ssh_in["192.0.2.10/32"] will be created
  ibm_is_network_acl.prod["mgmt"] will be updated in-place
  ibm_is_network_acl.prod["web"] will be updated in-place
  ibm_resource_tag.server_vni["app-z1-01"] will be updated in-place
  ibm_resource_tag.server_vni["web-z1-01"] will be updated in-place
```
<!-- ev: s1 -->

## Step 2: Apply

```sh
terraform apply -input=false plus.tfplan
```

```text
$ terraform apply -input=false plus.tfplan     (11:35:31 to 11:36:20, 49 seconds)
Apply complete! Resources: 4 added, 4 changed, 0 destroyed.
$ ssh -J <bastion> ubuntu@<app-server> 'echo ssh-ok'
ssh-ok
$ ibmcloud is sg vpct-prod-bastion-sg --output json | jq '[.rules[]|select(.remote.cidr_block=="192.0.2.10/32")]|length'
1
```
<!-- ev: s2 -->

The apply also updated two network ACLs and two tag resources in place. The tags were set again to the module's values, so tags added by hand to those resources are lost.

## Step 3: Change something by hand

```sh
CRN=$(ibmcloud is vpc vpct-dev --output json | jq -r .crn)
ibmcloud resource tag-attach --tag-names "tag:drift-demo" --resource-id "$CRN"
```

## Step 4: Detect the drift

```sh
terraform plan -refresh-only -input=false -var series=9 -var-file=est.tfvars
```

```text
$ ibmcloud resource tag-attach --tag-names "tag:drift-demo" --resource-id <vpct-dev-crn>
The tag was attached
$ terraform plan -refresh-only -input=false -var series=9 -var-file=est.tfvars
  # ibm_is_vpc.this["dev"] has changed
      ~ tags = [
            "chapter:30",
            "owner:<your-user-name>",
            "project:vpc-tutorials",
            "series:3",
          + "tag:drift-demo",
        ]
(also reported as changed: the app server, three security groups, the prod and shared VPCs and two tag resources, which still held the changes from the first apply and the hand work of chapters 92 to 94)
```
<!-- ev: s3 -->

The module tracks the VPC's tags, so the plan reports the new tag as a change to `tags`.

The same command on an estate that people have worked on shows more. Run it before you change anything:

```text
$ terraform plan -refresh-only -input=false -var series=9 -var-file=est.tfvars     (11:33:53 to 11:34:18, 25 seconds)
  # ibm_is_instance.server["app-z1-01"] has changed          two volume attachments added by hand (chapters 92 and 94)
  # ibm_is_instance.server["bastion-z1-01"] has changed      tags
  # ibm_is_security_group.prod["app"] has changed            rule vpct-prod-app-in-8080-rule added by hand
  # ibm_is_subnet.dr["prod-app-z1"] has changed              free addresses 250 -> 249
  # ibm_is_subnet.this["prod-app-z1"] has changed            free addresses 250 -> 247
  # ibm_is_vpc.dr["hub"] has changed                         resolver configuration default -> private_resolver
  # ibm_is_vpc.dr["prod"] has changed                        three security groups made by hand (balancer, file share, web/app rules)
  # ibm_is_vpc.this["prod"] has changed                      two security groups made by hand
  # ibm_resource_tag.server_vni["app-z1-01"] has changed     tags added by hand
  # ibm_resource_tag.server_vni["web-z1-01"] has changed     tags added by hand
```
<!-- ev: s5 -->

Each line is something done outside the module: volumes attached, security groups and rules made by hand, tags added. The refresh-only plan does not say who did it.

## Step 5: Put it back

```sh
terraform plan -input=false -var series=9 -var-file=est.tfvars -out=back.tfplan
terraform apply -input=false back.tfplan
```

```text
$ terraform plan -input=false -var series=9 -var-file=est.tfvars -out=back.tfplan
Plan: 0 to add, 5 to change, 4 to destroy.
  ibm_is_security_group_rule.bastion_ssh_in["192.0.2.10/32"] will be destroyed
  ibm_is_security_group_rule.shared_svc["svc-ssh-in-192-0-2-10-32"] will be destroyed
  ibm_is_security_group_rule.web_ping_in["192.0.2.10/32"] will be destroyed
  ibm_is_security_group_rule.web_ssh_in["192.0.2.10/32"] will be destroyed
  ibm_is_vpc.this["dev"] will be updated in-place          (the tag comes off)
  ibm_is_network_acl.prod["mgmt"] / ["web"] will be updated in-place
  ibm_resource_tag.server_vni[...] will be updated in-place (x2)
$ terraform apply -input=false back.tfplan     (11:37:50 to 11:38:46, 56 seconds)
Apply complete! Resources: 0 added, 5 changed, 4 destroyed.
$ ibmcloud resource search 'name:vpct-dev AND tags:"tag:drift-demo"'
No resources found
```
<!-- ev: s4 -->

An apply puts back what the module owns. It does not remove a resource the module does not know. The security groups, volumes and attachments made by hand in the earlier chapters stay, and they stay in the drift list.

## The same check in a workspace

IBM's Schematics runs it as a drift job: `ibmcloud schematics job run --command-object workspace --command-object-id <workspace_id> --command-name drift`. The job needs a state file, so apply the workspace first.

## What drift detection does not see

IBM says Terraform cannot detect changes it does not manage. A package installed on a server, a firewall policy on a FortiGate, and a route the FortiGate connector moved are not in the state. The module does not build the firewalls' routes, policies or IP spoofing, so an apply cannot change them and a drift check cannot see them.

## What can go wrong

- The apply replaces a server. The plan shows it with "must be replaced". Read it before you apply.
- The drift job fails: no state. Apply first.
- An apply removes the tags you added by hand to resources the module owns, such as the network interfaces of the servers.

## Next steps

Chapter 96 deletes the estate. The apply of Step 5 already removed the demo tag.

## Where these come from

- [Detecting drift in workspaces](https://cloud.ibm.com/docs/schematics?topic=schematics-drift-note): what drift is, the drift job and its log.
- Chapter 90 of this series: the estate module.
