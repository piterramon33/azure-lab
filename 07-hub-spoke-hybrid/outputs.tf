output "hub_vnet" {
  description = "Red del hub."
  value       = azurerm_virtual_network.hub.name
}

output "spoke_vnets" {
  description = "Redes de los spokes."
  value       = { for k, v in azurerm_virtual_network.spoke : k => v.name }
}

output "firewall_private_ip" {
  description = "IP privada del firewall, siguiente salto de todo el tráfico de los spokes."
  value       = local.firewall_ip
}

output "vpn_connections" {
  description = "Conexiones del túnel, para consultar su estado."
  value = {
    hub    = azurerm_virtual_network_gateway_connection.hub_to_onprem.name
    onprem = azurerm_virtual_network_gateway_connection.onprem_to_hub.name
  }
}
