# Creating a VPC with Terraform and the IBM Cloud provider
<!-- evidence: executed -->
<!-- style: v1 -->

Write a small Terraform configuration for the IBM Cloud provider, create a test VPC in `vpct-lab` with every resource named and tagged, then delete it.

This is chapter 14 of the series on building a hub-and-spoke IBM Cloud VPC estate, in series 1, Foundations. Each series ends with a checkpoint written in Terraform; this chapter is the first Terraform run. It starts where chapter 13 ends.

By the end you can do four things:

- Pin the IBM Cloud provider to one version.
- Give Terraform your API key without writing it into a file in the project.
- Create a VPC whose default security group, network ACL and route table are named and tagged in the same run.
- Destroy what Terraform created and check that nothing is left.

![Terraform on your computer creates the VPC vpct-tf-test in the resource group vpct-lab, in region us-east. Its default security group, network ACL and route table are created with names of your choosing.](images/14/terraform-test-vpc.drawio.svg)

[Download the diagram](images/14/terraform-test-vpc.drawio.svg) to open and edit it in draw.io.

Grey labels were built in earlier chapters; bold labels are created here.

1. `terraform apply` on your computer creates the VPC `vpct-tf-test` in the resource group `vpct-lab`, with manual address prefixes.
2. The default security group is named `vpct-tf-test-default-sg` and tagged.
3. The default network ACL is named `vpct-tf-test-default-acl` and tagged.
4. The default route table is named `vpct-tf-test-default-rt` and tagged. Step 7 destroys all four resources.

## Terms used in this tutorial

- **Terraform**: HashiCorp's tool that creates cloud resources from configuration files.
- **IBM Cloud provider**: the Terraform plug-in, `IBM-Cloud/ibm`, that turns Terraform resources into IBM Cloud API calls.
- **Plan**: Terraform's list of what it will create, change or destroy. `terraform plan -out` saves it, and `terraform apply` runs the saved plan exactly.
- **State**: the file in which Terraform records what it created, `terraform.tfstate`. It holds resource IDs and can hold secrets.
- **Lock file**: `.terraform.lock.hcl`, which records the provider version `terraform init` chose.

## Before you begin

You need:

- Terraform 1.x. Check the version:

```sh
terraform -version
```

```text
Terraform v1.17.1
on darwin_arm64
```

<!-- ev: tf-version -->

  If the command is not found, install Terraform with HashiCorp's instructions, and make sure its folder is on your `PATH`.

- The `vpct-lab` resource group, from chapter 11.
- `~/vpct/.env` with `IBMCLOUD_API_KEY`, from chapter 10.
- The IBM Cloud CLI, logged in, to check the result.

## Other options

How Terraform gets the API key:

| Option | When to pick it | Notes |
|---|---|---|
| `IBMCLOUD_API_KEY` in the environment (this chapter) | You already keep the key in `~/vpct/.env` | The key is never in the project folder. The provider also reads `IC_API_KEY`, which takes precedence |
| `ibmcloud_api_key` in `terraform.tfvars` | IBM's getting-started page does this | IBM says not to push this file to version control |
| Schematics sensitive variable | Terraform runs in IBM Cloud, not on your computer | Chapter 15 |

The provider version is pinned to `2.8.1`, so that a reader gets the same behaviour as this chapter. IBM's page says that with no `version`, the latest provider is used.

## Step 1: Write the configuration

Create a folder outside any Git repository and three files in it.

```sh
mkdir -p ~/vpct/tf-test && cd ~/vpct/tf-test
```

`versions.tf` pins Terraform and the provider, and sets the region:

```hcl
terraform {
  required_version = ">= 1.0.0, < 2.0"
  required_providers {
    ibm = {
      source  = "IBM-Cloud/ibm"
      version = "2.8.1"
    }
  }
}

provider "ibm" {
  region = var.region
}
```

`variables.tf`:

```hcl
variable "region" {
  type    = string
  default = "us-east"
}

variable "resource_group" {
  type    = string
  default = "vpct-lab"
}

variable "owner" {
  type        = string
  description = "Your IBM Cloud user name, for the owner tag"
}
```

`main.tf` creates the VPC with manual address prefixes, names its three defaults, and tags all four resources:

```hcl
locals {
  tags = ["project:vpc-tutorials", "owner:${var.owner}", "series:1", "chapter:14"]
}

data "ibm_resource_group" "lab" {
  name = var.resource_group
}

resource "ibm_is_vpc" "test" {
  name                        = "vpct-tf-test"
  resource_group              = data.ibm_resource_group.lab.id
  address_prefix_management   = "manual"
  default_security_group_name = "vpct-tf-test-default-sg"
  default_network_acl_name    = "vpct-tf-test-default-acl"
  default_routing_table_name  = "vpct-tf-test-default-rt"
  tags                        = local.tags
}

resource "ibm_resource_tag" "defaults" {
  for_each = {
    security_group = ibm_is_vpc.test.default_security_group_crn
    network_acl    = ibm_is_vpc.test.default_network_acl_crn
    routing_table  = ibm_is_vpc.test.default_routing_table_crn
  }
  resource_id = each.value
  tags        = local.tags
}

output "vpc_id" {
  value = ibm_is_vpc.test.id
}
```

`ibm_is_vpc` names the defaults but does not tag them, so `ibm_resource_tag` tags each one by its CRN. Without `resource_group`, the provider creates the VPC in the `default` resource group.

## Step 2: Give Terraform the key and your user name

```sh
set -a; source ~/vpct/.env; set +a
export TF_VAR_owner=<your-user-name>
```

Terraform reads `TF_VAR_owner` as the value of the `owner` variable.

## Step 3: Initialize the folder

```sh
terraform init
```

```text
Initializing provider plugins...
- Finding ibm-cloud/ibm versions matching "2.8.1"...
- Installing ibm-cloud/ibm v2.8.1...
- Installed ibm-cloud/ibm v2.8.1 (self-signed, key ID AAD3B791C49CC253)
...
Terraform has been successfully initialized!
```

<!-- ev: tf-init -->

`init` downloads the provider into `.terraform/` and writes `.terraform.lock.hcl`. Terraform suggests keeping the lock file in version control.

## Step 4: Plan

```sh
terraform plan -out=tf.plan
```

The plan lists four resources to create: the VPC and three tag attachments. Check the VPC block:

```text
  # ibm_is_vpc.test will be created
  + resource "ibm_is_vpc" "test" {
      + address_prefix_management   = "manual"
      + default_network_acl_name    = "vpct-tf-test-default-acl"
      + default_routing_table_name  = "vpct-tf-test-default-rt"
      + default_security_group_name = "vpct-tf-test-default-sg"
      + name                        = "vpct-tf-test"
      + resource_group              = "<resource-group-id>"
      + tags                        = [
          + "chapter:14",
          + "owner:<your-user-name>",
          + "project:vpc-tutorials",
          + "series:1",
        ]
      ...
    }

Plan: 4 to add, 0 to change, 0 to destroy.
```

<!-- ev: tf-plan -->

## Step 5: Apply the plan

```sh
terraform apply tf.plan
```

```text
ibm_is_vpc.test: Creating...
ibm_is_vpc.test: Creation complete after 32s [id=<vpc-id>]
ibm_resource_tag.defaults["routing_table"]: Creating...
ibm_resource_tag.defaults["security_group"]: Creating...
ibm_resource_tag.defaults["network_acl"]: Creating...
ibm_resource_tag.defaults["security_group"]: Creation complete after 5s [id=<crn>]
ibm_resource_tag.defaults["network_acl"]: Creation complete after 5s [id=<crn>]
ibm_resource_tag.defaults["routing_table"]: Creation complete after 9s [id=<crn>]

Apply complete! Resources: 4 added, 0 changed, 0 destroyed.

Outputs:

vpc_id = "<vpc-id>"
```

<!-- ev: tf-apply -->

A saved plan applies without asking for confirmation.

## Step 6: Check the result

Check the names and the resource group with the CLI:

```sh
ibmcloud is vpc vpct-tf-test --output json | \
  jq -r '.name, .resource_group.name, .default_security_group.name, .default_network_acl.name, .default_routing_table.name'
```

```text
vpct-tf-test
vpct-lab
vpct-tf-test-default-sg
vpct-tf-test-default-acl
vpct-tf-test-default-rt
```

<!-- ev: tf-check -->

Check the tags on all four:

```sh
for n in vpct-tf-test vpct-tf-test-default-sg vpct-tf-test-default-acl vpct-tf-test-default-rt; do
  echo "$n $(ibmcloud resource search "name:$n" | grep '^Tags:')"
done
```

```text
vpct-tf-test Tags:                chapter:14,owner:<your-user-name>,project:vpc-tutorials,series:1
vpct-tf-test-default-sg Tags:                chapter:14,owner:<your-user-name>,project:vpc-tutorials,series:1
vpct-tf-test-default-acl Tags:                chapter:14,owner:<your-user-name>,project:vpc-tutorials,series:1
vpct-tf-test-default-rt Tags:                chapter:14,owner:<your-user-name>,project:vpc-tutorials,series:1
```

<!-- ev: tf-tags -->

Run the plan again. It finds nothing to change:

```sh
terraform plan
```

```text
No changes. Your infrastructure matches the configuration.
```

<!-- ev: tf-replan -->

## Step 7: Destroy the test VPC

```sh
terraform destroy -auto-approve
```

```text
Plan: 0 to add, 0 to change, 4 to destroy.
...
ibm_is_vpc.test: Destruction complete after 13s

Destroy complete! Resources: 4 destroyed.
```

<!-- ev: tf-destroy -->

Check that it is gone:

```sh
ibmcloud is vpcs | grep -c vpct-tf-test
```

```text
0
```

<!-- ev: tf-gone -->

## Next steps

Remove the working files. The state file can hold IDs and secrets, and the folder is not needed again:

```sh
cd ~ && rm -rf ~/vpct/tf-test
```

The same three files are in one download: [vpc-tutorials-chapter-14.tar.gz](../vpc-tutorials-chapter-14.tar.gz). Download it from this page and unpack it. Next is chapter 15, which runs them as a Schematics workspace.

## Where these come from

- [Getting started with Terraform on IBM Cloud](https://cloud.ibm.com/docs/ibm-cloud-provider-for-terraform?topic=ibm-cloud-provider-for-terraform-getting-started): installing Terraform, `versions.tf`, the latest provider when no version is set, and `terraform.tfvars`.
- [IBM Cloud provider, version 2.8.1](https://registry.terraform.io/providers/IBM-Cloud/ibm/2.8.1/docs): the API key variables and the default region.
- [ibm_is_vpc](https://registry.terraform.io/providers/IBM-Cloud/ibm/2.8.1/docs/resources/is_vpc): `address_prefix_management`, the default names, `resource_group` and `tags`.
- [ibm_resource_tag](https://registry.terraform.io/providers/IBM-Cloud/ibm/2.8.1/docs/resources/resource_tag): tagging by CRN.
