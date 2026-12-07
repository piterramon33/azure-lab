# Pruebas del diseño con un proveedor de Azure simulado.
# No necesitan suscripción y no crean nada.

mock_provider "azurerm" {}

# Clave de prueba: solo existe dentro de estas pruebas.
variables {
  vpn_shared_key = "clave-de-prueba-solo-para-terraform-test"
}

run "subredes_obligatorias_del_hub" {
  command = plan

  assert {
    condition     = azurerm_subnet.gateway.name == "GatewaySubnet" && azurerm_subnet.gateway.address_prefixes[0] == "10.100.0.0/27"
    error_message = "La pasarela necesita la subred GatewaySubnet de al menos /27."
  }

  assert {
    condition     = azurerm_subnet.firewall.name == "AzureFirewallSubnet" && azurerm_subnet.firewall.address_prefixes[0] == "10.100.0.64/26"
    error_message = "El firewall necesita la subred AzureFirewallSubnet de al menos /26."
  }
}

run "spokes_usan_la_pasarela_del_hub" {
  command = plan

  assert {
    condition     = alltrue([for p in azurerm_virtual_network_peering.hub_to_spoke : p.allow_gateway_transit])
    error_message = "El hub debe prestar su pasarela VPN a los spokes."
  }

  assert {
    condition     = alltrue([for p in azurerm_virtual_network_peering.spoke_to_hub : p.use_remote_gateways])
    error_message = "Los spokes deben llegar al centro de datos local por la pasarela del hub."
  }

  assert {
    condition     = length(azurerm_virtual_network_peering.hub_to_spoke) == 2 && length(azurerm_virtual_network_peering.spoke_to_hub) == 2
    error_message = "Cada spoke debe estar emparejado solo con el hub, en los dos sentidos."
  }
}

run "tunel_ipsec_en_los_dos_extremos" {
  command = plan

  assert {
    condition = alltrue([
      for c in [azurerm_virtual_network_gateway_connection.hub_to_onprem, azurerm_virtual_network_gateway_connection.onprem_to_hub] :
      c.type == "IPsec" && c.connection_protocol == "IKEv2"
    ])
    error_message = "Las dos conexiones deben ser túneles IPsec con IKEv2."
  }

  assert {
    condition     = azurerm_virtual_network_gateway.hub.sku == "VpnGw1AZ" && azurerm_virtual_network_gateway.hub.vpn_type == "RouteBased"
    error_message = "La pasarela del hub debe ser redundante entre zonas y basada en rutas."
  }

  assert {
    condition     = toset(azurerm_local_network_gateway.azure.address_space) == toset(["10.100.0.0/16", "10.101.0.0/16", "10.102.0.0/16"])
    error_message = "El centro de datos local debe ver el hub y todos los spokes."
  }

  assert {
    condition     = toset(azurerm_local_network_gateway.onprem.address_space) == toset(["192.168.0.0/16"])
    error_message = "El hub debe ver el rango del centro de datos local."
  }
}

run "todo_sale_por_el_firewall" {
  command = plan

  # La IP privada del firewall la asigna Azure al crearlo; aquí se fija una
  # para poder comprobar adónde apuntan las rutas.
  override_resource {
    target          = azurerm_firewall.this[0]
    override_during = plan
    values = {
      ip_configuration = {
        name                 = "default"
        private_ip_address   = "10.100.0.68"
        subnet_id            = "/subscriptions/0/resourceGroups/rg/providers/Microsoft.Network/virtualNetworks/hub/subnets/AzureFirewallSubnet"
        public_ip_address_id = "/subscriptions/0/resourceGroups/rg/providers/Microsoft.Network/publicIPAddresses/pip-fw"
      }
    }
  }

  assert {
    condition = alltrue([
      for rt in azurerm_route_table.spoke :
      anytrue([for r in rt.route : r.address_prefix == "0.0.0.0/0" && r.next_hop_in_ip_address == "10.100.0.68"])
    ])
    error_message = "Todo el tráfico de los spokes debe ir al firewall."
  }

  assert {
    condition = alltrue([
      for rt in azurerm_route_table.spoke :
      anytrue([for r in rt.route : r.address_prefix == "192.168.0.0/16" && r.next_hop_in_ip_address == "10.100.0.68"])
    ])
    error_message = "El tráfico hacia el centro de datos local también debe pasar por el firewall."
  }

  assert {
    condition     = alltrue([for rt in azurerm_route_table.spoke : rt.bgp_route_propagation_enabled == false])
    error_message = "Las rutas de la VPN no deben saltarse el firewall."
  }

  assert {
    condition     = length(azurerm_route_table.gateway[0].route) == 2
    error_message = "Lo que llega por la VPN hacia cada spoke debe pasar por el firewall."
  }

  assert {
    condition     = azurerm_firewall_policy.this[0].threat_intelligence_mode == "Deny"
    error_message = "El firewall debe bloquear direcciones maliciosas conocidas."
  }
}

run "reglas_con_minimo_privilegio" {
  command = plan

  assert {
    condition = alltrue(flatten([
      for c in azurerm_firewall_policy_rule_collection_group.this[0].network_rule_collection : [
        for r in c.rule : !contains(r.destination_ports, "*") && !contains(r.source_addresses, "*")
      ]
    ]))
    error_message = "Ninguna regla de red debe abrir todos los puertos ni aceptar cualquier origen."
  }

  assert {
    condition = anytrue(flatten([
      for c in azurerm_firewall_policy_rule_collection_group.this[0].network_rule_collection : [
        for r in c.rule : r.destination_ports == tolist(["5432"]) && r.source_addresses == tolist(["10.101.0.0/16"])
      ]
    ]))
    error_message = "La aplicación solo debe llegar a la base de datos por su puerto."
  }
}

run "sin_firewall" {
  command = plan

  variables {
    enable_firewall = false
  }

  assert {
    condition     = length(azurerm_firewall.this) == 0 && length(azurerm_route_table.spoke) == 0 && length(azurerm_route_table.gateway) == 0
    error_message = "Sin firewall no debe haber ni firewall ni rutas que lo apunten."
  }

  assert {
    condition     = length(azurerm_virtual_network_peering.spoke_to_hub) == 2
    error_message = "Sin firewall, los spokes siguen conectados al hub y a la VPN."
  }
}

run "rechaza_clave_corta" {
  command = plan

  variables {
    vpn_shared_key = "corta"
  }

  expect_failures = [
    var.vpn_shared_key,
  ]
}

run "rechaza_spokes_con_el_mismo_rango" {
  command = plan

  variables {
    spokes = {
      app  = "10.101.0.0/16"
      data = "10.101.0.0/16"
    }
  }

  expect_failures = [
    var.spokes,
  ]
}
