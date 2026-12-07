# Pruebas del diseño con un proveedor de Azure simulado.
# No necesitan suscripción ni directorio y no crean nada.

mock_provider "azurerm" {}

run "jerarquia_de_grupos" {
  command = plan

  assert {
    condition     = azurerm_management_group.root.name == "alz"
    error_message = "El grupo superior debe llamarse como el prefijo."
  }

  assert {
    condition     = toset(keys(azurerm_management_group.platform_child)) == toset(["management", "connectivity", "identity"])
    error_message = "Plataforma debe separar gestión, conectividad e identidad."
  }

  assert {
    condition     = toset(keys(azurerm_management_group.landingzone_child)) == toset(["corp", "online"])
    error_message = "Las zonas de aterrizaje deben separar aplicaciones internas y publicadas."
  }

  assert {
    condition     = alltrue([for mg in azurerm_management_group.landingzone_child : startswith(mg.name, "alz-")])
    error_message = "Todos los grupos deben llevar el prefijo, para no chocar con otros del directorio."
  }
}

run "directivas_globales" {
  command = plan

  assert {
    condition     = jsondecode(azurerm_management_group_policy_assignment.allowed_locations.parameters).listOfAllowedLocations.value == ["eastus2", "centralus"]
    error_message = "Solo deben permitirse las regiones indicadas."
  }

  assert {
    condition     = endswith(azurerm_management_group_policy_assignment.allowed_locations.policy_definition_id, "e56962a6-4747-49cd-b67b-bf8b01975c4c")
    error_message = "La restricción de regiones debe usar la directiva integrada Allowed locations."
  }

  assert {
    condition     = jsondecode(azurerm_management_group_policy_assignment.require_owner_tag.parameters).tagName.value == "owner"
    error_message = "Todo grupo de recursos debe llevar la etiqueta owner."
  }

  assert {
    condition = alltrue([
      for a in [
        azurerm_management_group_policy_assignment.allowed_locations,
        azurerm_management_group_policy_assignment.allowed_locations_rg,
        azurerm_management_group_policy_assignment.require_owner_tag,
      ] : length(a.name) <= 24
    ])
    error_message = "Azure limita a 24 caracteres el nombre de una asignación en un grupo de administración."
  }
}

run "aplicaciones_internas_sin_ip_publica" {
  command = plan

  assert {
    condition     = jsondecode(azurerm_management_group_policy_assignment.corp_no_public_ip.parameters).listOfResourceTypesNotAllowed.value == ["Microsoft.Network/publicIPAddresses"]
    error_message = "En corp no deben poder crearse IP públicas."
  }

  assert {
    condition     = jsondecode(azurerm_management_group_policy_assignment.storage_secure_transfer.parameters).effect.value == "Deny"
    error_message = "En las zonas de aterrizaje, una cuenta de almacenamiento sin HTTPS debe rechazarse, no solo auditarse."
  }
}

run "pruebas_aisladas" {
  command = plan

  assert {
    condition     = contains(jsondecode(azurerm_management_group_policy_assignment.sandbox_no_hybrid.parameters).listOfResourceTypesNotAllowed.value, "Microsoft.Network/virtualNetworkGateways")
    error_message = "Las suscripciones de pruebas no deben poder crear pasarelas hacia la red corporativa."
  }

  assert {
    condition     = contains(jsondecode(azurerm_management_group_policy_assignment.decommissioned_no_compute.parameters).listOfResourceTypesNotAllowed.value, "Microsoft.Compute/virtualMachines")
    error_message = "Las suscripciones en retirada no deben admitir VM nuevas."
  }
}

run "sin_permisos_ni_suscripciones_por_defecto" {
  command = plan

  assert {
    condition     = length(azurerm_role_assignment.groups) == 0
    error_message = "Sin grupos indicados no debe asignarse ningún permiso."
  }

  assert {
    condition     = length(azurerm_management_group_subscription_association.this) == 0
    error_message = "Sin suscripciones indicadas no debe moverse ninguna."
  }
}

run "permisos_en_el_nivel_justo" {
  command = plan

  variables {
    access_groups = {
      platform_admins = "00000000-0000-0000-0000-00000000000a"
      developers      = "00000000-0000-0000-0000-00000000000b"
      readers         = "00000000-0000-0000-0000-00000000000c"
    }
    subscriptions = {
      corp = ["11111111-1111-1111-1111-111111111111"]
    }
  }

  assert {
    condition     = azurerm_role_assignment.groups["developers"].role_definition_name == "Contributor"
    error_message = "Los desarrolladores deben poder desplegar en las zonas de aterrizaje."
  }

  assert {
    condition     = azurerm_role_assignment.groups["readers"].role_definition_name == "Reader"
    error_message = "Los lectores solo deben poder leer."
  }

  assert {
    condition     = alltrue([for r in azurerm_role_assignment.groups : r.role_definition_name != "Owner"])
    error_message = "Ningún grupo debe recibir Owner: puede repartir permisos a otros."
  }

  assert {
    condition     = azurerm_management_group_subscription_association.this["corp/11111111-1111-1111-1111-111111111111"].subscription_id == "/subscriptions/11111111-1111-1111-1111-111111111111"
    error_message = "La suscripción indicada debe colocarse en su grupo."
  }
}

run "rechaza_grupo_desconocido" {
  command = plan

  variables {
    subscriptions = {
      produccion = ["11111111-1111-1111-1111-111111111111"]
    }
  }

  expect_failures = [
    var.subscriptions,
  ]
}
