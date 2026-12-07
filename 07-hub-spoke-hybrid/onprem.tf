# ---------------------------------------------------------------------------
# Centro de datos local simulado
# ---------------------------------------------------------------------------
#
# Sin un router físico, el "centro de datos local" es otra red virtual en otra
# región con su propia pasarela VPN. Para Azure es igual que una oficina: se
# conecta por un túnel IPsec a una IP pública, con una clave compartida.

resource "azurerm_resource_group" "onprem" {
  name     = "rg-${var.prefix}-onprem"
  location = var.onprem_location
  tags     = local.tags
}

resource "azurerm_virtual_network" "onprem" {
  name                = "vnet-${var.prefix}-onprem"
  location            = azurerm_resource_group.onprem.location
  resource_group_name = azurerm_resource_group.onprem.name
  address_space       = [var.onprem_cidr]
  tags                = local.tags
}

resource "azurerm_subnet" "onprem_gateway" {
  name                 = "GatewaySubnet"
  resource_group_name  = azurerm_resource_group.onprem.name
  virtual_network_name = azurerm_virtual_network.onprem.name
  address_prefixes     = [cidrsubnet(var.onprem_cidr, 27 - tonumber(split("/", var.onprem_cidr)[1]), 0)]
}

resource "azurerm_subnet" "onprem_servers" {
  name                            = "snet-servers"
  resource_group_name             = azurerm_resource_group.onprem.name
  virtual_network_name            = azurerm_virtual_network.onprem.name
  address_prefixes                = [cidrsubnet(var.onprem_cidr, 24 - tonumber(split("/", var.onprem_cidr)[1]), 1)]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "onprem_servers" {
  name                = "nsg-${var.prefix}-onprem-servers"
  location            = azurerm_resource_group.onprem.location
  resource_group_name = azurerm_resource_group.onprem.name
  tags                = local.tags
}

resource "azurerm_subnet_network_security_group_association" "onprem_servers" {
  subnet_id                 = azurerm_subnet.onprem_servers.id
  network_security_group_id = azurerm_network_security_group.onprem_servers.id
}

resource "azurerm_public_ip" "onprem_gateway" {
  name                = "pip-${var.prefix}-onprem-vpngw"
  location            = azurerm_resource_group.onprem.location
  resource_group_name = azurerm_resource_group.onprem.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = local.tags
}

resource "azurerm_virtual_network_gateway" "onprem" {
  name                = "vpngw-${var.prefix}-onprem"
  location            = azurerm_resource_group.onprem.location
  resource_group_name = azurerm_resource_group.onprem.name
  type                = "Vpn"
  vpn_type            = "RouteBased"
  sku                 = "VpnGw1AZ"
  generation          = "Generation1"
  active_active       = false
  bgp_enabled         = false
  tags                = local.tags

  ip_configuration {
    name                          = "default"
    public_ip_address_id          = azurerm_public_ip.onprem_gateway.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.onprem_gateway.id
  }
}

# Cómo ve el centro de datos local a Azure: la IP del hub y todos sus rangos.
resource "azurerm_local_network_gateway" "azure" {
  name                = "lgw-${var.prefix}-azure"
  location            = azurerm_resource_group.onprem.location
  resource_group_name = azurerm_resource_group.onprem.name
  gateway_address     = azurerm_public_ip.hub_gateway.ip_address
  address_space       = local.azure_cidrs
  tags                = local.tags
}

resource "azurerm_virtual_network_gateway_connection" "onprem_to_hub" {
  name                       = "cn-${var.prefix}-onprem-to-hub"
  location                   = azurerm_resource_group.onprem.location
  resource_group_name        = azurerm_resource_group.onprem.name
  type                       = "IPsec"
  connection_protocol        = "IKEv2"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.onprem.id
  local_network_gateway_id   = azurerm_local_network_gateway.azure.id
  shared_key                 = var.vpn_shared_key
  tags                       = local.tags
}
