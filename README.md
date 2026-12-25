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

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_azurerm"></a> [azurerm](#provider\_azurerm) | >= 5.0.0, < 6.0.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [azurerm_search_service.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/search_service) | resource |
| [azurerm_search_shared_private_link_service.this](https://registry.terraform.io/providers/hashicorp/azurerm/latest/docs/resources/search_shared_private_link_service) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_location"></a> [location](#input\_location) | Azure region for the search services. | `string` | n/a | yes |
| <a name="input_resource_group_id"></a> [resource\_group\_id](#input\_resource\_group\_id) | Resource id of the resource group to create the search services in. The name and subscription are parsed from it (pass the rg module's ids output). | `string` | n/a | yes |
| <a name="input_search_services"></a> [search\_services](#input\_search\_services) | Azure AI Search services to create, keyed by service name. Secure defaults, all overridable:<br/>  - local\_authentication\_enabled = false   (Entra ID / RBAC only, admin and query API keys off)<br/>  - public\_network\_access\_enabled = false   (no public endpoint; pair with a private endpoint, or<br/>                                            set true with an allowed\_ips allow-list)<br/>  - identity.type = SystemAssigned          (so the service can pull from data sources, such as a<br/>                                            Storage account or a Cognitive Services account, using<br/>                                            its managed identity rather than a key)<br/><br/>Per-service fields:<br/>  sku                                       basic, standard, standard2, standard3,<br/>                                            storage\_optimized\_l1/l2, or free.<br/>  partition\_count / replica\_count           Scale out storage and query throughput.<br/>  hosting\_mode                              default, or highDensity (standard3 only).<br/>  semantic\_search\_sku                       free or standard to enable semantic ranking.<br/>  network\_rule\_bypass\_option                None (default) or AzureServices to let trusted Azure<br/>                                            services reach the service.<br/>  allowed\_ips                               Inbound IPv4 addresses / CIDRs allowed when public<br/>                                            access is enabled.<br/>  authentication\_failure\_mode               http401WithBearerChallenge or http403 (only meaningful<br/>                                            when local authentication is enabled).<br/>  customer\_managed\_key\_enforcement\_enabled  Require all indexes / synonym maps to use a CMK.<br/>  identity                                  Managed identity: unset means SystemAssigned,<br/>                                            { type = "None" } means none, and UserAssigned or<br/>                                            "SystemAssigned, UserAssigned" take identity\_ids.<br/>  shared\_private\_links                      The service's outbound private connections to data<br/>                                            sources, keyed by connection name. Each has a<br/>                                            subresource\_name (for example "blob" for a Storage<br/>                                            account, "openai\_account" for an Azure OpenAI /<br/>                                            cognitive account, "vault" for Key Vault) and a<br/>                                            target\_resource\_id. This is how the service indexes<br/>                                            private data and reaches a private model for<br/>                                            integrated vectorization without a public path; the<br/>                                            connection is created pending the target owner's<br/>                                            approval. | <pre>map(object({<br/>    sku                                      = optional(string, "basic")<br/>    local_authentication_enabled             = optional(bool, false)<br/>    authentication_failure_mode              = optional(string)<br/>    public_network_access_enabled            = optional(bool, false)<br/>    allowed_ips                              = optional(list(string), [])<br/>    network_rule_bypass_option               = optional(string)<br/>    partition_count                          = optional(number, 1)<br/>    replica_count                            = optional(number, 1)<br/>    hosting_mode                             = optional(string, "default")<br/>    semantic_search_sku                      = optional(string)<br/>    customer_managed_key_enforcement_enabled = optional(bool)<br/><br/>    # Identity. Unset means SystemAssigned; type "None" means no identity.<br/>    identity = optional(object({<br/>      type         = string<br/>      identity_ids = optional(list(string))<br/>    }))<br/><br/>    shared_private_links = optional(map(object({<br/>      subresource_name   = string<br/>      target_resource_id = string<br/>      request_message    = optional(string, "Managed by Terraform")<br/>    })), {})<br/>  }))</pre> | `{}` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | Tags to apply to the search services. | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_endpoints"></a> [endpoints](#output\_endpoints) | Map of service name to its search endpoint URL. |
| <a name="output_identities"></a> [identities](#output\_identities) | Map of service name to its managed identity { principal\_id, tenant\_id }: the system-assigned identity every service has by default (null where identity is None; principal\_id is empty for UserAssigned only). |
| <a name="output_ids"></a> [ids](#output\_ids) | Map of service name to its resource id. |
| <a name="output_ids_zipmap"></a> [ids\_zipmap](#output\_ids\_zipmap) | Map of service name to a { name, id } object, for passing where both are needed together. |
| <a name="output_names"></a> [names](#output\_names) | The service names. |
| <a name="output_primary_keys"></a> [primary\_keys](#output\_primary\_keys) | Map of service name to its primary admin key (empty when local\_authentication\_enabled is false). |
| <a name="output_query_keys"></a> [query\_keys](#output\_query\_keys) | Map of service name to its query keys (list of { name, key }; empty when local\_authentication\_enabled is false). |
| <a name="output_resource_group_name"></a> [resource\_group\_name](#output\_resource\_group\_name) | Resource group name parsed from resource\_group\_id. |
| <a name="output_secondary_keys"></a> [secondary\_keys](#output\_secondary\_keys) | Map of service name to its secondary admin key (empty when local\_authentication\_enabled is false). |
| <a name="output_shared_private_link_ids"></a> [shared\_private\_link\_ids](#output\_shared\_private\_link\_ids) | Map of "<service>/<link>" to the shared private link resource id. |
| <a name="output_shared_private_link_statuses"></a> [shared\_private\_link\_statuses](#output\_shared\_private\_link\_statuses) | Map of "<service>/<link>" to the connection status (Pending until the target owner approves it). |
| <a name="output_subscription_id"></a> [subscription\_id](#output\_subscription\_id) | Subscription id parsed from resource\_group\_id. |
| <a name="output_tags"></a> [tags](#output\_tags) | The tags applied to the services. |
<!-- END_TF_DOCS -->
