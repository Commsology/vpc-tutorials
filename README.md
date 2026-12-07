# IBM Cloud VPC tutorials

Hands-on tutorials for IBM Cloud VPC, written for infrastructure administrators who know VMware. The chapters build one estate, from an empty account to a hub-and-spoke network across two regions, with Transit Gateways, custom route tables and a FortiGate HA pair. Along the way they use the VPC products: networks, servers, storage, backup, load balancers, DNS, private access, VPN, routing, firewalls and disaster recovery. Each series ends with a Terraform checkpoint that a reader can run with Schematics, so you can start at any series.

![The finished estate: a production and a recovery region, each with a hub VPC and spoke VPCs.](docs/images/target-estate.drawio.svg)

These tutorials are independent work. They are not an IBM product and are not supported by IBM.

Read them on the site: https://www.commsology.com/tutorials/vpc

## Status

Complete. The chapters are numbered 00 to 96, with reference pages. Each chapter was run in an IBM Cloud lab account in October to December 2026, or it cites the IBM page that backs each statement. Chapter 01 explains how the chapters were tested. IBM Cloud changes often, so a command or a console screen may differ from what you see. Some chapters create billable resources. Each chapter ends with the steps that remove them, and `tools/cost-guard.sh` checks that nothing is left.

Names, addresses and identifiers in the examples (for example `vpct-lab`, `vpct-prod` and the `10.x` ranges) come from the lab and are examples only. Resource IDs, public IP addresses and the owner tag in command output have been replaced with example values.

## What is in this repository

| Folder or file | What it holds |
|---|---|
| `docs/` | The chapters and reference pages, in Markdown, with their images |
| `terraform/estate/` | The Terraform module for the full estate (chapter 90) |
| `terraform/chapter-14/` | The three-file example from chapter 14 |
| `tools/` | The scripts the chapters use: `estate-check.sh`, `hygiene-check.sh`, `cost-guard.sh`, `collect-inventory.sh` and `ic` |
| `mkdocs.yml`, `requirements.txt` | The settings to build the chapters as a local site |
| `LICENSE` | The licence |

## Requirements

To read the chapters as a local site you need Python 3 and `pip`.

To follow the chapters you need an IBM Cloud account that can create VPC resources, the IBM Cloud CLI with the VPC plug-in, and Terraform. Chapter 10 sets up the CLI and an API key. Chapter 15 sets up Schematics.

## Read locally

```
git clone https://github.com/commsology/vpc-tutorials.git
cd vpc-tutorials
pip install -r requirements.txt
mkdocs serve
```

Open `http://localhost:8000`. Some links to the two download files (`vpc-tutorials-estate.tar.gz` and `vpc-tutorials-chapter-14.tar.gz`) work only on the site. In this repository, use the folders `terraform/estate`, `terraform/chapter-14` and `tools` instead.

## Use the Terraform and the scripts

Follow chapters 90 to 96 in order. They explain the variables, the cost and how to remove the estate. Chapter 90 lists what to set first, including `IC_API_KEY` in your shell.

## Licence

Apache License 2.0, for the pages, images, diagrams and code alike. See [LICENSE](LICENSE). Copyright Neil Taylor.

## Contributions

This repository does not accept pull requests or issues. It is published from a private source repository, and the next publish replaces its files. To comment, use the contact details on the site.
