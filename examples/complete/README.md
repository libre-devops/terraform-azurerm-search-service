<!--
  Header for the complete example README. Edit this file, then run `just docs`
  (or ./Sort-LdoTerraform.ps1 -IncludeExamples) to regenerate the section between the markers.
  The example's main.tf is embedded into the README automatically (see .terraform-docs.yml).
-->
<div align="center">
  <a href="https://libredevops.org">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="https://libredevops.org/assets/libre-devops-white.png">
      <img alt="Libre DevOps" src="https://libredevops.org/assets/libre-devops-black.png" width="200">
    </picture>
  </a>
</div>

# Complete example

Exercises the fuller surface of this module. The environment comes from the Terraform workspace
(`terraform.workspace`), not a variable. Run it with `just e2e complete`, which applies the stack
then always destroys it.

[![Terraform Registry](https://img.shields.io/badge/registry-libre--devops-7B42BC?logo=terraform&logoColor=white)](https://registry.terraform.io/namespaces/libre-devops)

<!-- BEGIN_TF_DOCS -->
## Example configuration

```hcl
locals {
  location  = lookup(var.regions, var.loc, "uksouth")
  rg_name   = "rg-${var.short}-${var.loc}-${terraform.workspace}-002"
  srch_name = "srch-${var.short}-${var.loc}-${terraform.workspace}-002"
  sa_name   = "st${var.short}${var.loc}${terraform.workspace}002"
}

module "tags" {
  source  = "libre-devops/tags/azurerm"
  version = "~> 4.0"

  environment     = "prd"
  cost_centre     = "1888/67"
  owner           = "platform@example.com"
  deployed_branch = var.deployed_branch
  deployed_repo   = var.deployed_repo
  additional_tags = { Application = "terraform-azurerm-search-service" }
}

module "rg" {
  source  = "libre-devops/rg/azurerm"
  version = "~> 5.0"

  resource_groups = [{ name = local.rg_name, location = local.location, tags = module.tags.tags }]
}

# A private data source for the search service to index over a shared private link.
module "storage" {
  source  = "libre-devops/storage-account/azurerm"
  version = "~> 5.0"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  storage_accounts = {
    (local.sa_name) = {}
  }
}

# Complete call: one basic search service exercising the fuller surface. The public endpoint is
# flagged on behind an allowed_ips allow-list (the module default is public OFF; the examples turn it
# on so the behaviour is demonstrable), semantic ranking is on at the free tier, trusted Azure
# services may bypass the firewall, it carries a system-assigned identity for keyless data pulls, and
# it opens a shared private link to the storage account so it can index that data privately.
module "search_service" {
  source = "../../"

  resource_group_id = module.rg.ids[local.rg_name]
  location          = local.location
  tags              = module.tags.tags

  search_services = {
    (local.srch_name) = {
      sku                           = "basic"
      partition_count               = 1
      replica_count                 = 1
      semantic_search_sku           = "free"
      public_network_access_enabled = true
      network_rule_bypass_option    = "AzureServices"
      allowed_ips                   = ["203.0.113.0/24"]

      identity = { type = "SystemAssigned" }

      # Outbound private connection to the storage account (created pending the account owner's
      # approval), so the service indexes it without a public path. Swap the target for a private
      # Azure OpenAI account (subresource_name = "openai_account") for private integrated vectorization.
      shared_private_links = {
        "to-storage-blob" = {
          subresource_name   = "blob"
          target_resource_id = module.storage.ids[local.sa_name]
        }
      }
    }
  }
}
```

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.17.0, < 2.0.0 |
| <a name="requirement_azurerm"></a> [azurerm](#requirement\_azurerm) | >= 5.0.0, < 6.0.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_rg"></a> [rg](#module\_rg) | libre-devops/rg/azurerm | ~> 5.0 |
| <a name="module_search_service"></a> [search\_service](#module\_search\_service) | ../../ | n/a |
| <a name="module_storage"></a> [storage](#module\_storage) | libre-devops/storage-account/azurerm | ~> 5.0 |
| <a name="module_tags"></a> [tags](#module\_tags) | libre-devops/tags/azurerm | ~> 4.0 |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_deployed_branch"></a> [deployed\_branch](#input\_deployed\_branch) | Git branch the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_branch. | `string` | `""` | no |
| <a name="input_deployed_repo"></a> [deployed\_repo](#input\_deployed\_repo) | Repository URL the deployment came from. Auto-filled in CI from TF\_VAR\_deployed\_repo. | `string` | `""` | no |
| <a name="input_loc"></a> [loc](#input\_loc) | Outfix: short Azure region code used in resource names (for example uks). | `string` | `"uks"` | no |
| <a name="input_regions"></a> [regions](#input\_regions) | Map of short region codes to Azure region slugs. | `map(string)` | <pre>{<br/>  "eus": "eastus",<br/>  "euw": "westeurope",<br/>  "uks": "uksouth",<br/>  "ukw": "ukwest"<br/>}</pre> | no |
| <a name="input_short"></a> [short](#input\_short) | Infix: short product code used in resource names. | `string` | `"ldo"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_endpoints"></a> [endpoints](#output\_endpoints) | Map of service name to its search endpoint URL. |
| <a name="output_identities"></a> [identities](#output\_identities) | Map of service name to its managed identity principal/tenant ids. |
| <a name="output_search_service_ids"></a> [search\_service\_ids](#output\_search\_service\_ids) | Map of service name to resource id. |
| <a name="output_shared_private_link_statuses"></a> [shared\_private\_link\_statuses](#output\_shared\_private\_link\_statuses) | Map of "<service>/<link>" to its private connection status. |
<!-- END_TF_DOCS -->
