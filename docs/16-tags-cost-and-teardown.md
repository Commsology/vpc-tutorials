# Tagging, pricing and tearing down the IBM Cloud VPC estate
<!-- evidence: executed -->
<!-- style: v1 -->

Tag every IBM Cloud resource the series builds, find them all with one search, look up a price before you build, and know the order to delete everything in.

This is chapter 16 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last hands-on chapter of series 1, Foundations. It creates nothing. It starts where chapter 15 ends, logged in and targeted at `us-east` and `vpct-lab`.

By the end you can do four things:

- Explain the four tags every resource in the estate carries, and which tag type they are.
- List everything the series has created, and anything named `vpct-` that lacks the project tag.
- Read a resource's hourly list price from IBM's catalogue before you create it.
- Delete the series 1 resources in the right order when you are finished.

![Top row: a resource that takes tags is found by one tag search that lists everything the series created. Bottom row: the four resources of series 1 in the order they are deleted.](images/16/tags-and-teardown.drawio.svg)

[Download the diagram](images/16/tags-and-teardown.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows how the tags are used and the order in which series 1 is deleted.

1. Every resource that takes tags carries the four tags, and the tag search lists them.
2. The service authorizations are deleted first.
3. The service ID is deleted second.
4. The access group is deleted third.
5. The resource group is deleted last.

## Terms used in this tutorial

- **User tag**: a label that any authorized user attaches to a resource or service ID, to organize it, find it and report on its cost.
- **Access management tag**: a `key:value` label that an account administrator creates in advance, so that IAM access policies can match resources by tag.
- **Service tag**: a label that a service attaches. No user can attach or detach one.
- **Global Catalog**: IBM Cloud's public list of products, plans and prices, readable without logging in.

## Before you begin

You need the IBM Cloud CLI, logged in, and `jq` and `curl`.

## The tagging rule

Every resource the series creates that accepts tags carries four user tags:

| Tag | Value | Example |
|---|---|---|
| `project` | always `vpc-tutorials` | `project:vpc-tutorials` |
| `owner` | a short code for you | `owner:<your-user-name>` |
| `series` | the series number | `series:1` |
| `chapter` | the chapter that created it | `chapter:12` |

Tags are visible to everyone in the account. IBM advises against tags that hold personal information such as a name or email address, and suggests codes instead. Use a short user code for `owner`, not your full name or email.

IBM converts tags to lower case. A tag can be up to 128 characters, with letters, numbers, spaces, underscores, hyphens, periods and colons. A comma separates tags.

## Other options

Which tag type to use:

| Tag type | Who attaches it | Used for | This series |
|---|---|---|---|
| User tag | any authorized user | finding resources, cost reports, backup policies | all four tags |
| Access management tag | a resource administrator, after an account administrator creates it | IAM access policies | not used |
| Service tag | a service | set by the service | not used |

What took tags in series 1:

| Resource | Takes user tags |
|---|---|
| Resource group | yes |
| Access group | no |
| User API key | no |
| Service ID | yes |
| VPC, and its default security group, network ACL and route table | yes |
| Schematics workspace | yes |
| Service authorization | no name and no tag option |

A Schematics workspace adds its own user tag, `schematics:<workspace-id>`, to the resources it creates (chapter 15).

## Step 1: List everything tagged for the series

`ibmcloud resource search` takes a Lucene query. This one lists every resource with the project tag, by type, name and chapter.

```sh
ibmcloud resource search 'tags:"project:vpc-tutorials"' --output json | \
  jq -r '.items[] | [.type, .name, (.tags | map(select(startswith("chapter:"))) | join(","))] | @tsv' | \
  sort | column -t
```

```text
network-acl        vpct-prod-default-acl  chapter:20
resource-group     vpct-lab               chapter:11
security-group     vpct-prod-default-sg   chapter:20
serviceid          vpct-lab-tester        chapter:12
vpc                vpct-prod              chapter:20
vpc-routing-table  vpct-prod-default-rt   chapter:20
```

<!-- ev: search-project -->

At the end of series 1 you see the resource group and the service ID. Rows from later chapters, such as the VPC rows after chapter 20 and an SSH key after chapter 25, appear once you have built those chapters.

Do not read the resource group from this command's text output. For VPC resources it shows `Resource Group ID: No resource group`, even when they are in `vpct-lab`. Read it from `ibmcloud is` commands instead.

## Step 2: Find what lacks the project tag

```sh
ibmcloud resource search 'name:vpct-* AND NOT tags:"project:vpc-tutorials"' --output json | \
  jq -r '.items[] | [.type, .name] | @tsv'
```

```text
groups	vpct-lab-admins
```

<!-- ev: search-untagged -->

The access group is listed because it cannot take tags. Any other line is a resource to tag.

## Step 3: List one chapter's resources

```sh
ibmcloud resource search 'tags:"chapter:12"' --output json | jq -r '.items[] | [.type, .name] | @tsv'
```

```text
serviceid	vpct-lab-tester
```

<!-- ev: search-chapter -->

## Step 4: Look up a price before you build

The Global Catalog API is public. This reads the hourly list price of a floating IP in us-east, which chapter 25 creates:

```sh
C=https://globalcatalog.cloud.ibm.com/api/v1
PLAN=$(curl -s "$C/is.floating-ip/%2A" | jq -r '.resources[] | select(.name=="default-nextgen") | .id')
DEP=$(curl -s "$C/$PLAN/%2A" | jq -r '.resources[] | select(.name=="default-nextgen-us-east-rc") | .id')
curl -s "$C/$DEP/pricing" | \
  jq -r '.metrics[] | [.metric_id, .charge_unit_display_name, ([.amounts[] | select(.country=="USA") | .prices[0].price] | first), .effective_until] | @tsv'
```

```text
part-is.floating-ip-instance	Instance-Hour	0.006	9999-12-31T00:00:00Z
```

<!-- ev: price-fip -->

The columns are the metric, the unit, the price in US dollars and the date the price is valid until. The year 9999 means the price has no end date. Your account's currency and any discount can change what you pay. For a priced estimate of several products, use the cost estimator in the console.

## Step 5: Know the teardown order

Each series ends with a teardown section for what it built. When you finish with the whole estate, delete series 1 last, in this order, because later chapters use it:

1. The two service authorizations, by ID (chapter 12): `ibmcloud iam authorization-policy-delete <authorization-id> -f`. Without `-f` the command asks for confirmation.
2. The service ID (chapter 12): `ibmcloud iam service-id-delete vpct-lab-tester -f`.
3. The access group (chapter 11): `ibmcloud iam access-group-delete vpct-lab-admins -f`. Directly after the service ID is deleted, this command can fail with `Access group is not empty`. Wait one minute and run it again.
4. The resource group (chapter 11): `ibmcloud resource group-delete vpct-lab -f`. IBM states that a resource group can be deleted only when it holds no resources. The command fails with `Resource groups with active instances can't be deleted` while the group holds anything, VPC resources such as an SSH key included. List what is left with `ibmcloud resource service-instances --type all -g vpct-lab`, delete it, then run the delete again.

Run Step 1 and Step 2 again afterwards. Both print nothing when the estate is gone. Right after the group is deleted, Step 1 can still list the `resource-group` row. Wait two minutes and run it again.

Never delete by listing everything in a region or a resource group type: in a shared account that list holds other teams' resources. Delete by name or by the tag search in Step 1.

## Next steps

Nothing to clean up: this chapter created nothing. Next is chapter 17, ways to automate IBM Cloud, then series 2, which builds the first VPC.

## Where these come from

- [Managing user and access management tags for resources](https://cloud.ibm.com/docs/account?topic=account-tag): tag types, who attaches them, tagging rules, and not putting personal information in tags.
- [Estimating IBM Cloud service costs with the cost estimator](https://cloud.ibm.com/docs/account?topic=account-estimate-cost): the cost estimator and pricing by region.
- [Managing IBM Cloud resource groups for your account](https://cloud.ibm.com/docs/account?topic=account-rgs): deleting a resource group.
