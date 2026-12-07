# Choosing how to automate IBM Cloud with Terraform
<!-- evidence: cited -->
<!-- style: v1 -->

Compare the Terraform provider, IBM's modules, deployable architectures, projects and Schematics, and see why this series uses the provider with Schematics.

This is chapter 17 of the series on building a hub-and-spoke IBM Cloud VPC estate, and the last chapter of series 1, Foundations. It has no steps. IBM's pages present five ways to automate IBM Cloud, each on its own page, and use more than one name for the same product. This chapter puts them side by side.

![The IBM Cloud provider is used by Terraform modules, which are included in deployable architectures, which a project manages. A Schematics workspace runs Terraform.](images/17/automation-options.drawio.svg)

[Download the diagram](images/17/automation-options.drawio.svg) to open and edit it in draw.io.

The diagram creates nothing. It shows how the five ways build on one another.

1. The IBM Cloud provider is the base: one Terraform resource for each IBM Cloud resource.
2. A module uses the provider.
3. A deployable architecture includes one or more modules.
4. A project manages deployable architectures.
5. A Schematics workspace runs the Terraform for you.

## Terms used in this tutorial

- **Module**: a stand-alone unit of Terraform code that can be reused and shared as part of a larger system. IBM publishes its modules in the `terraform-ibm-modules` GitHub organization.
- **Deployable architecture**: Terraform automation for a common pattern of one or more cloud resources, built from modules and configured with input variables. IBM's are in the IBM Cloud catalog.
- **Stacking**: linking deployable architectures together, through their inputs, into a larger solution, with no Terraform code to edit.
- **Project**: an IBM Cloud tool that manages the configured instances of deployable architectures, grouped into environments such as development, test and production.
- **Schematics**: IBM Cloud's managed Terraform service, which runs Terraform in a workspace and keeps its state.

## The five options

What each option is for:

| Option | What it is | Pick it when |
|---|---|---|
| IBM Cloud provider | Terraform resources, one per IBM Cloud resource | You write the Terraform and want to see every resource (chapter 14) |
| Terraform modules | Reusable blocks of Terraform from IBM | You write Terraform but want a curated, reusable block, such as a whole cluster |
| Deployable architecture | A packaged pattern in the catalog, set by input variables | You want a standard, repeatable deployment without writing Terraform |
| Project | Management of deployable architecture instances across environments | Several teams deploy the same architectures to development, test and production |
| Schematics workspace | Terraform run for you by IBM Cloud | You want IBM Cloud to keep the state and run the jobs (chapter 15) |

The options build on one another. A module uses the provider. A deployable architecture includes one or more modules. A project manages deployable architectures. Schematics runs Terraform, and IBM states that a workspace can run Terraform and deployable architectures, while a project manages the full lifecycle at scale.

IBM's guidance, from [What are modules and deployable architectures?](https://cloud.ibm.com/docs/secure-enterprise?topic=secure-enterprise-understand-module-da):

| Purpose | Method IBM recommends |
|---|---|
| A library of sharable automation components | Create a module |
| A secure and compliant environment that everyone deploys the same way | Create a deployable architecture |
| Your own end-to-end solution | Stack deployable architectures |

IBM's page also states that projects "are not templatized or optimized for replication or sharing".

## Why the series uses the provider with Schematics

The series teaches each VPC product by building it. The provider shows every resource a chapter creates, with its name, resource group and tags, so the Terraform reads like the CLI steps beside it. A deployable architecture builds a fixed pattern from its inputs, and the resources it creates are inside its modules.

Schematics runs the series' checkpoints, so that a reader can skip a series without installing Terraform. The checkpoints use the provider directly, not IBM's modules, for the same reason.

IBM's own hub-and-spoke pattern is a deployable architecture: Cloud foundation for VPC provisions several VPCs in a hub-and-spoke pattern joined by a Transit Gateway. It is an option once you know what it builds.

## Where IBM's pages mislead

- **The names do not match.** IBM's modules page calls the hub-and-spoke deployable architecture "VPC landing zone". The landing zone release notes list the landing zone deployable architectures as Cloud foundation for VPC, VSI on VPC landing zone, and Red Hat OpenShift Container Platform on VPC landing zone. None is named "VPC landing zone". Search the catalog for Cloud foundation for VPC.
- **The same architecture page is published under three URLs**, in the `deployable-reference-architectures`, `infrastructure-hub` and `secure-infrastructure-vpc` sections, with the same title and description.

## Next steps

Nothing to clean up. Series 1 is complete. Next is series 2, Your first VPC, which starts with chapter 20, Create a VPC.

## Where these come from

- [What are modules and deployable architectures?](https://cloud.ibm.com/docs/secure-enterprise?topic=secure-enterprise-understand-module-da): modules, deployable architectures, stacking, projects, IBM's recommended method by purpose, and the VPC landing zone.
- [Moving resources from a Schematics workspace into a project](https://cloud.ibm.com/docs/secure-enterprise?topic=secure-enterprise-move-deployed-resource-project): workspaces against projects.
- [Getting started with Terraform on IBM Cloud](https://cloud.ibm.com/docs/ibm-cloud-provider-for-terraform?topic=ibm-cloud-provider-for-terraform-getting-started): the provider, and Schematics as managed Terraform.
- [Release notes for the landing zone deployable architecture](https://cloud.ibm.com/docs/secure-infrastructure-vpc?topic=secure-infrastructure-vpc-secure-infrastructure-vpc-relnotes): the name Cloud foundation for VPC.
- [Cloud foundation for VPC - Standard (Financial Services edition)](https://cloud.ibm.com/docs/deployable-reference-architectures?topic=deployable-reference-architectures-vpc-ra): one of the three copies of the architecture page.
