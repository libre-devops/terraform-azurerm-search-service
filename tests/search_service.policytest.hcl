policytest {
  targets = ["search_service.policy.hcl"]
}

# What the module builds when only the required inputs are given.
resource "azurerm_search_service" "module_defaults" {
  attrs = {
    sku                           = "basic"
    local_authentication_enabled  = false
    public_network_access_enabled = false
    allowed_ips                   = []
  }
}

# A public endpoint is fine when it only answers the listed addresses.
resource "azurerm_search_service" "public_with_allowed_ips" {
  attrs = {
    sku                           = "basic"
    local_authentication_enabled  = false
    public_network_access_enabled = true
    allowed_ips                   = ["203.0.113.0/24"]
  }
}

resource "azurerm_search_service" "api_keys_on" {
  expect_failure = true
  attrs = {
    sku                           = "basic"
    local_authentication_enabled  = true
    public_network_access_enabled = false
    allowed_ips                   = []
  }
}

resource "azurerm_search_service" "open_to_every_network" {
  expect_failure = true
  attrs = {
    sku                           = "basic"
    local_authentication_enabled  = false
    public_network_access_enabled = true
    allowed_ips                   = []
  }
}

# allowed_ips left out is as open as an empty list.
resource "azurerm_search_service" "allowed_ips_left_out" {
  expect_failure = true
  attrs = {
    sku                           = "basic"
    local_authentication_enabled  = false
    public_network_access_enabled = true
    allowed_ips                   = null
  }
}

# One range that covers every address undoes the others.
resource "azurerm_search_service" "allowed_ips_cover_everybody" {
  expect_failure = true
  attrs = {
    sku                           = "basic"
    local_authentication_enabled  = false
    public_network_access_enabled = true
    allowed_ips                   = ["203.0.113.0/24", "0.0.0.0/0"]
  }
}

# A free service has no IP firewall and no private endpoints, so it is left alone.
resource "azurerm_search_service" "free_service" {
  attrs = {
    sku                           = "free"
    local_authentication_enabled  = false
    public_network_access_enabled = true
    allowed_ips                   = []
  }
}
