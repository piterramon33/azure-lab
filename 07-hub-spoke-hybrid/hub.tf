locals {
  tags = merge({
    project = "07-hub-spoke-hybrid"
    managed = "terraform"
  }, var.tags)

  # Subredes del hub. Azure exige estos nombres exactos para la pasarela y el
  # firewall, y unos tamaños mínimos (/27 y /26).
  gateway_subnet_cidr  = cidrsubnet(var.hub_cidr, 27 - tonumber(split("/", var.hub_cidr)[1]), 0)
  firewall_subnet_cidr = cidrsubnet(var.hub_cidr, 26 - tonumber(split("/", var.hub_cidr)[1]), 1)
  shared_subnet_cidr   = cidrsubnet(var.hub_cidr, 24 - tonumber(split("/", var.hub_cidr)[1]), 1)

  firewall_ip = var.enable_firewall ? azurerm_firewall.this[0].ip_configuration[0].private_ip_address : null

  # Lo que el centro de datos local ve de Azure.
  azure_cidrs = concat([var.hub_cidr], values(var.spokes))
}

resource "azurerm_resource_group" "hub" {
  name     = "rg-${var.prefix}-hub"
  location = var.hub_location
  tags     = local.tags
}

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-${var.prefix}-hub"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  address_space       = [var.hub_cidr]
  tags                = local.tags
}

resource "azurerm_subnet" "gateway" {
  name                 = "GatewaySubnet"
  resource_group_name  = azurerm_resource_group.hub.name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [local.gateway_subnet_cidr]
}

resource "azurerm_subnet" "firewall" {
  name                 = "AzureFirewallSubnet"
  resource_group_name  = azurerm_resource_group.hub.name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [local.firewall_subnet_cidr]
}

# Servicios compartidos (DNS, herramientas) que usan todos los spokes.
resource "azurerm_subnet" "shared" {
  name                            = "snet-shared"
  resource_group_name             = azurerm_resource_group.hub.name
  virtual_network_name            = azurerm_virtual_network.hub.name
  address_prefixes                = [local.shared_subnet_cidr]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "shared" {
  name                = "nsg-${var.prefix}-shared"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  tags                = local.tags
}

resource "azurerm_subnet_network_security_group_association" "shared" {
  subnet_id                 = azurerm_subnet.shared.id
  network_security_group_id = azurerm_network_security_group.shared.id
}

# ---------------------------------------------------------------------------
# Pasarela VPN del hub: la puerta hacia el centro de datos local
# ---------------------------------------------------------------------------

resource "azurerm_public_ip" "hub_gateway" {
  name                = "pip-${var.prefix}-hub-vpngw"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = local.tags
}

resource "azurerm_virtual_network_gateway" "hub" {
  name                = "vpngw-${var.prefix}-hub"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  type                = "Vpn"
  vpn_type            = "RouteBased"
  sku                 = "VpnGw1AZ"
  generation          = "Generation1"
  active_active       = false
  bgp_enabled         = false
  tags                = local.tags

  ip_configuration {
    name                          = "default"
    public_ip_address_id          = azurerm_public_ip.hub_gateway.id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway.id
  }
}

# Cómo ve el hub al centro de datos local: su IP pública y sus rangos.
resource "azurerm_local_network_gateway" "onprem" {
  name                = "lgw-${var.prefix}-onprem"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  gateway_address     = azurerm_public_ip.onprem_gateway.ip_address
  address_space       = [var.onprem_cidr]
  tags                = local.tags
}

resource "azurerm_virtual_network_gateway_connection" "hub_to_onprem" {
  name                       = "cn-${var.prefix}-hub-to-onprem"
  location                   = azurerm_resource_group.hub.location
  resource_group_name        = azurerm_resource_group.hub.name
  type                       = "IPsec"
  connection_protocol        = "IKEv2"
  virtual_network_gateway_id = azurerm_virtual_network_gateway.hub.id
  local_network_gateway_id   = azurerm_local_network_gateway.onprem.id
  shared_key                 = var.vpn_shared_key
  tags                       = local.tags
}

# Lo que llega del centro de datos local hacia un spoke pasa por el firewall.
resource "azurerm_route_table" "gateway" {
  count = var.enable_firewall ? 1 : 0

  name                = "rt-${var.prefix}-gateway"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  tags                = local.tags

  # La pasarela necesita seguir aprendiendo las rutas del túnel.
  bgp_route_propagation_enabled = true

  dynamic "route" {
    for_each = var.spokes
    content {
      name                   = "to-${route.key}-via-firewall"
      address_prefix         = route.value
      next_hop_type          = "VirtualAppliance"
      next_hop_in_ip_address = local.firewall_ip
    }
  }
}

resource "azurerm_subnet_route_table_association" "gateway" {
  count = var.enable_firewall ? 1 : 0

  subnet_id      = azurerm_subnet.gateway.id
  route_table_id = azurerm_route_table.gateway[0].id
}
