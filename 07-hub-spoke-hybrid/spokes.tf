# ---------------------------------------------------------------------------
# Spokes: una red por carga de trabajo, conectada solo al hub
# ---------------------------------------------------------------------------
#
# Los spokes no se conectan entre sí: para hablar, pasan por el firewall del
# hub. Así un problema en un spoke no se extiende a los demás sin control.

resource "azurerm_resource_group" "spokes" {
  name     = "rg-${var.prefix}-spokes"
  location = var.hub_location
  tags     = local.tags
}

resource "azurerm_virtual_network" "spoke" {
  for_each = var.spokes

  name                = "vnet-${var.prefix}-${each.key}"
  location            = azurerm_resource_group.spokes.location
  resource_group_name = azurerm_resource_group.spokes.name
  address_space       = [each.value]
  tags                = local.tags
}

resource "azurerm_subnet" "workload" {
  for_each = var.spokes

  name                            = "snet-workload"
  resource_group_name             = azurerm_resource_group.spokes.name
  virtual_network_name            = azurerm_virtual_network.spoke[each.key].name
  address_prefixes                = [cidrsubnet(each.value, 24 - tonumber(split("/", each.value)[1]), 1)]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "workload" {
  for_each = var.spokes

  name                = "nsg-${var.prefix}-${each.key}"
  location            = azurerm_resource_group.spokes.location
  resource_group_name = azurerm_resource_group.spokes.name
  tags                = local.tags
}

resource "azurerm_subnet_network_security_group_association" "workload" {
  for_each = var.spokes

  subnet_id                 = azurerm_subnet.workload[each.key].id
  network_security_group_id = azurerm_network_security_group.workload[each.key].id
}

# ---------------------------------------------------------------------------
# Emparejamientos: el hub presta su pasarela VPN a los spokes
# ---------------------------------------------------------------------------

resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  for_each = var.spokes

  name                         = "peer-hub-to-${each.key}"
  resource_group_name          = azurerm_resource_group.hub.name
  virtual_network_name         = azurerm_virtual_network.hub.name
  remote_virtual_network_id    = azurerm_virtual_network.spoke[each.key].id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  allow_gateway_transit        = true
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  for_each = var.spokes

  name                         = "peer-${each.key}-to-hub"
  resource_group_name          = azurerm_resource_group.spokes.name
  virtual_network_name         = azurerm_virtual_network.spoke[each.key].name
  remote_virtual_network_id    = azurerm_virtual_network.hub.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = true
  use_remote_gateways          = true

  # Usar la pasarela del hub exige que exista y que el otro lado la preste.
  depends_on = [
    azurerm_virtual_network_gateway.hub,
    azurerm_virtual_network_peering.hub_to_spoke,
  ]
}

# ---------------------------------------------------------------------------
# Rutas: todo lo que sale de un spoke va al firewall
# ---------------------------------------------------------------------------

resource "azurerm_route_table" "spoke" {
  for_each = var.enable_firewall ? var.spokes : {}

  name                = "rt-${var.prefix}-${each.key}"
  location            = azurerm_resource_group.spokes.location
  resource_group_name = azurerm_resource_group.spokes.name
  tags                = local.tags

  # Sin esto, las rutas aprendidas por la VPN llevarían el tráfico hacia el
  # centro de datos local directo a la pasarela, saltándose el firewall.
  bgp_route_propagation_enabled = false

  route {
    name                   = "default-via-firewall"
    address_prefix         = "0.0.0.0/0"
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = local.firewall_ip
  }

  route {
    name                   = "onprem-via-firewall"
    address_prefix         = var.onprem_cidr
    next_hop_type          = "VirtualAppliance"
    next_hop_in_ip_address = local.firewall_ip
  }
}

resource "azurerm_subnet_route_table_association" "workload" {
  for_each = var.enable_firewall ? var.spokes : {}

  subnet_id      = azurerm_subnet.workload[each.key].id
  route_table_id = azurerm_route_table.spoke[each.key].id
}
