# Azure lab with Terraform

[![Terraform CI](https://github.com/piterramon33/azure-lab/actions/workflows/terraform-ci.yml/badge.svg)](https://github.com/piterramon33/azure-lab/actions/workflows/terraform-ci.yml)
![Terraform](https://img.shields.io/badge/Terraform-1.17-7B42BC?logo=terraform)
![azurerm](https://img.shields.io/badge/azurerm-5.14-0078D4?logo=microsoftazure)

[Versión en español](README.md)

Ten Azure infrastructure projects, each in its own folder and written in
Terraform. The project READMEs are in Spanish; each one opens with an
architecture diagram.

## Status

| # | Project | Code and mocked tests | Deployed |
|---|---|---|---|
| 1 | [Highly available web app across 3 zones](01-ha-webapp-zones/README.md) | Yes | Yes, tested and destroyed |
| 2 | [Secure static site (Front Door + GitHub Actions)](02-static-site-frontdoor/README.md) | Yes | No |
| 3 | [Backup and recovery to a second region](03-backup-dr/README.md) | Yes | Clean real plan; not applied |
| 4 | [Two-tier network with NSGs and Bastion](04-vnet-2tier-bastion/README.md) | Yes | No |
| 5 | [Production AKS cluster](05-aks-production/README.md) | Yes | No |
| 6 | [Identity and access with Entra ID and PIM](06-entra-id-pim/README.md) | Yes | Yes, without PIM |
| 7 | [Hybrid hub-and-spoke network](07-hub-spoke-hybrid/README.md) | Yes | No |
| 8 | [Monitoring and cost control](08-monitoring-cost/README.md) | Yes | Yes |
| 9 | [Azure landing zone](09-landing-zone/README.md) | Yes | No |
| 10 | [CI pipeline for Terraform](10-terraform-cicd/README.md) | Yes | Running on GitHub |

Project 6 is deployed to a real Entra ID directory, which needs no
subscription; its PIM part is not, because PIM requires a P2 licence. The
project 10 pipeline runs on GitHub Actions and signs in to that directory
without secrets.

Projects 1 and 8 were deployed to a free subscription in December 2026, and
project 1 was destroyed after its zone-failure test. Project 3 reached a
clean real plan, but the 30-day free trial ended before it could be applied.
The rest have not been deployed because they need a paid subscription (AKS,
Azure Firewall, VPN gateways and Front Door cost more than a free account
allows).

"Mocked tests" means the design is checked with `terraform test` and a mock
provider, without creating any resources.

## Real problems and how they were solved

What came up when deploying to a real free subscription, which the mocked
tests could not see:

| Problem | Cause | Fix |
|---|---|---|
| `NotAvailableForSubscription` when creating the project 1 VMs | The free account offers no 1-vCPU x64 size (B1s, B1ms, B1ls, A1_v2) in six US regions | ARM size `Standard_D1pls_v7` with the Ubuntu ARM image; an `image_sku` variable and a check that warns when ARM is mixed with the x64 image |
| `ZonalAllocationFailed` in zone 2 | Azure had no capacity in that zone at the time | None in the code: this is exactly the failure the 3-zone design is for. With two zones the service kept answering, and the failover test passed |
| Project 3 could not protect its VM | Azure Backup only protects VMs with at least 2 cores and 1 GB of RAM; the original size had 1 | A validation that rejects 1-core sizes, with two new tests. The real plan found it before apply |
| Writes to Azure kept failing ("connection may have been reset") | HTTP/2 connections reset on the local network; reads still worked | Force HTTP/1.1 in the provider with `GODEBUG=http2client=0` |
| An interrupted apply left a resource created but marked for replacement | Terraform could not tell whether the create had finished | Check the resource in Azure and run `terraform untaint` instead of recreating it (or `terraform import` if it was missing from the state) |
| "timeout while waiting for plugin to start" | The Azure provider (about 280 MB) took more than 60 s to start on an overloaded machine | Start the provider separately and attach Terraform to it with `TF_REATTACH_PROVIDERS` |
| `ReadOnlyDisabledSubscription` when applying project 3 | The 30-day free trial ended | None without paying. Plans and design tests still work, because they do not depend on the subscription |

## How they fit together

```text
09 Landing zone ─── policies and permissions over every subscription
 │
 ├── Platform
 │    ├── 08 Monitoring and cost     (management)
 │    ├── 03 Backup and recovery     (management)
 │    └── 07 Hub-and-spoke           (connectivity)
 │
 └── Landing zones
      ├── 01, 04  VM workloads
      ├── 02      Static site
      └── 05      Kubernetes

06 Entra ID ─── groups and the GitHub identity the others use
10 Pipeline ─── checks all the code on every change
```

## Requirements

- Terraform 1.9 or later.
- Azure CLI and a subscription, only to deploy.

## Check without Azure

The whole repository with one command, from the root (on Windows, from Git
Bash). It runs the same checks as the GitHub pipeline; tflint, checkov and
gitleaks only if they are installed:

```bash
./scripts/check.sh
```

Only some projects:

```bash
./scripts/check.sh 03-backup-dr 08-monitoring-cost
```

Or by hand, inside a project folder:

```bash
terraform init -backend=false
```

```bash
terraform validate
```

```bash
terraform test
```

## Security

- Terraform state (`*.tfstate`) contains secrets and is excluded from git.
- There are no credentials in the repository: the project 7 VPN key and the
  project 8 alert e-mails are passed in at deploy time.
- Every security-scan finding that is accepted has its reason written next
  to the resource.
- CI scans the whole git history for secrets with gitleaks.
- Dependabot proposes new versions of the GitHub actions and Terraform
  providers every week, and each proposal goes through the pipeline.

## Licence

[MIT](LICENSE): free to use, copy and modify with attribution.
