<!--
  Keep the title and badges OUTSIDE the centered <div>: the Terraform Registry's markdown renderer
  does not parse markdown inside an HTML block, so a # heading or [![badge]] in the div renders as
  literal text on the registry. Only the logo (HTML) goes in the div.
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="300">
    </picture>
  </a>
</div>

# Terraform Azure AI Search

Azure AI Search (Cognitive Search) services keyed by name, secure by default: Entra-only auth, no
public endpoint, and a managed identity for keyless data pulls.

[![CI](https://github.com/libre-devops/terraform-azurerm-search-service/actions/workflows/ci.yml/badge.svg)](https://github.com/libre-devops/terraform-azurerm-search-service/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/libre-devops/terraform-azurerm-search-service?sort=semver&label=release)](https://github.com/libre-devops/terraform-azurerm-search-service/releases/latest)
[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)
[![License](https://img.shields.io/github/license/libre-devops/terraform-azurerm-search-service)](./LICENSE)

---

## Overview

Azure AI Search (formerly Cognitive Search) services keyed by name, secure by default. Secure
defaults, all caller-overridable:

- **Entra-only auth**: `local_authentication_enabled = false`, so the admin and query API keys are
  off and access goes through Entra ID / RBAC data-plane roles.
- **No public endpoint**: `public_network_access_enabled = false`. Pair with a private endpoint (the
  `private-endpoint` module), or set it `true` with an `allowed_ips` allow-list.
- **System-assigned identity**, so the service can pull from data sources (a Storage account, a
  Cognitive Services account) with its managed identity rather than a key. This is the retrieval side
  of a RAG pattern that pairs with the `cognitive-account` module. Set `identity` for user-assigned
  identities (`UserAssigned` or `"SystemAssigned, UserAssigned"` with `identity_ids`), or
  `identity = { type = "None" }` for none.
- **Shared private links** per service: the service's *own* outbound private connections to data
  sources. This is how private RAG actually works: the service reaches a **private** Storage account
  to index it, or a **private** Azure OpenAI / cognitive account for integrated vectorization
  (embeddings), or Key Vault / Cosmos / SQL, without any of them being public. Each link is created
  pending the target owner's approval.

Scale with `partition_count` / `replica_count` (a `check` warns when a production-tier SKU has no
query SLA), enable semantic ranking with `semantic_search_sku`, and let trusted Azure services in with
`network_rule_bypass_option = "AzureServices"`. The resource group is passed by id and parsed.

## Usage

```hcl
module "search_service" {
  source  = "libre-devops/search-service/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids["rg-ldo-uks-prd-001"]
  location          = "uksouth"
  tags              = module.tags.tags

  search_services = {
    "srch-ldo-uks-prd-001" = {
      sku                 = "standard"
      semantic_search_sku = "free"
    }
  }
}
```

Because API keys are disabled, callers authenticate with Entra ID and need the appropriate data-plane
role (for example `Search Index Data Reader` or `Search Service Contributor`), granted with the
`role-assignment` module.

## Upgrading from 5.0.x to 5.1.0

`identity` now takes the shape every Libre DevOps module uses. A service without `identity` still
gets a system-assigned identity, so its plan does not change. What changes:

- `identity = { type = "None" }` leaves a service with no identity. Before 5.1.0 there was no way
  to opt out.
- `identity.type` is required. `identity = {}`, which gave a system-assigned identity before,
  fails the plan: remove the line (unset means SystemAssigned) or write
  `identity = { type = "SystemAssigned" }`.
- `identity.type` must be `None`, `SystemAssigned`, `UserAssigned` or
  `"SystemAssigned, UserAssigned"`, and `identity_ids` is required for a `UserAssigned` type and not
  allowed for the others. The plan checks both.

## Upgrading from 4.x

Version 5 of this module requires azurerm `>= 5.0.0, < 6.0.0`. azurerm 5 changed nothing this module
sets on `azurerm_search_service` or `azurerm_search_shared_private_link_service`, so the inputs are
the same and a 4.x call works unchanged.

azurerm 5 also registers no resource providers by default. The subscription needs `Microsoft.Search`
registered; list it in the provider's `resource_providers_to_register`, as the examples do.

## Examples

- [`examples/minimal`](./examples/minimal) - a single basic service with the secure defaults.
- [`examples/complete`](./examples/complete) - a service exercising the fuller surface: semantic
  ranking, the default system-assigned identity, the public endpoint flagged on behind an `allowed_ips`
  allow-list with trusted-service bypass, and a shared private link to a Storage account so the
  service can index that data privately.

## Terraform policy

[`policies`](./policies) holds [Terraform policies](https://developer.hashicorp.com/terraform/policy) for
the resources this module manages. In an HCP Terraform or Terraform Enterprise policy set they check
every plan, whichever module or resource block a resource comes from.

| Policy | Resource | What it asks for |
|--------|----------|------------------|
| `api_keys_off` | `azurerm_search_service` | Set `local_authentication_enabled` to false, so that the admin and query API keys stop working and only Microsoft Entra ID gives access. |
| `not_open_to_every_network` | `azurerm_search_service` | Set `public_network_access_enabled` to false, or list the callers in `allowed_ips`, with no range that ends in /0, so that the service cannot be reached from every network. |

They warn and never stop a run, and the module works the same without them. To use them, copy the
folder at a release tag into the repository behind your policy set, and raise `enforcement_level` on
the ones that should stop a run. They need Terraform 1.17 or later. `just policy` checks them with
[`tfpolicy`](https://developer.hashicorp.com/terraform/policy/install), and the
[Terraform policy standards](https://libredevops.org/docs/documents/terraform-policy-standards) say how
they are written.

## Developing

Local work needs **PowerShell 7+** and **[`just`](https://github.com/casey/just)**, because the recipes
wrap the [LibreDevOpsHelpers](https://www.powershellgallery.com/packages/LibreDevOpsHelpers)
PowerShell module (the same engine the `libre-devops/terraform-azure` action runs in CI). Install
just with `brew install just`, or `uv tool add rust-just` then `uv run just <recipe>`.

Run `just` to list recipes: `just update-ldo-pwsh` (install or force-update LibreDevOpsHelpers from
PSGallery), `just validate`, `just scan` (Trivy only), `just pwsh-analyze` (PSScriptAnalyzer only),
`just plan`, `just apply`, `just destroy`, `just e2e`, `just test`, `just policy` (the Terraform
policies and their tests; needs tfpolicy), and `just docs` (the plan/apply/destroy recipes mirror
the action, including the storage firewall dance; `just e2e` applies an example then always
destroys it, defaulting to `minimal`, so nothing is left running). Releasing is also `just`:
`just increment-release [patch|minor|major]` bumps, tags, and publishes a GitHub release, and the
Terraform Registry picks up the tag.

## Security scan exceptions

This module is scanned with [Trivy](https://github.com/aquasecurity/trivy); HIGH and CRITICAL
findings fail the build. Any waiver is a deliberate, reviewed decision, never a way to quiet a
finding that should be fixed. Waivers live in [`.trivyignore.yaml`](./.trivyignore.yaml) (the
machine-applied source of truth, passed to Trivy with `--ignorefile`) and are mirrored in the table
below so the reason is auditable.

| Trivy ID | Resource | Finding | Justification |
|----------|----------|---------|---------------|
| _None_   |          |         |               |

To add an exception: add an entry to `.trivyignore.yaml` (`id`, optional `paths` to scope it, and a
`statement` recording why), then add a matching row here. Where the finding is out of this module's
scope, point the justification at the Libre DevOps module that does address it (for example the
private-endpoint module). Both the file and this table are reviewed in the pull request.

## Reference

The Requirements, Providers, Inputs, Outputs, and Resources below are generated by `terraform-docs`.
