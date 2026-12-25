# The secure defaults of this module's Azure AI Search services. In an HCP Terraform or Terraform Enterprise policy
# set they check every azurerm_search_service in a plan, whichever module or resource block it comes from.
policy {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = ">= 5.0.0, < 6.0.0"
    }
  }
}

resource_policy "azurerm_search_service" "api_keys_off" {
  enforcement_level = "advisory"

  enforce {
    condition     = attrs.local_authentication_enabled == false
    error_message = "Set local_authentication_enabled to false, so that the admin and query API keys stop working and only Microsoft Entra ID gives access."
  }
}

resource_policy "azurerm_search_service" "not_open_to_every_network" {
  enforcement_level = "advisory"

  # The free tier has no IP firewall and no private endpoints, so there is nothing to ask of a free service.
  filter = attrs.sku != "free"

  locals {
    public_access_off = attrs.public_network_access_enabled == false
    has_allowed_ips   = attrs.allowed_ips != null ? core::length(attrs.allowed_ips) > 0 : false
    # A range that ends in /0 is every address, whatever else is listed.
    has_open_range = attrs.allowed_ips != null ? core::anytrue([for range in attrs.allowed_ips : core::endswith(range, "/0")]) : false
  }

  enforce {
    condition = core::anytrue([
      local.public_access_off,
      core::alltrue([local.has_allowed_ips, !local.has_open_range]),
    ])
    error_message = "Set public_network_access_enabled to false, or list the callers in allowed_ips, with no range that ends in /0, so that the service cannot be reached from every network."
  }
}
