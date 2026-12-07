# ---------------------------------------------------------------------------
# Directivas: reglas que Azure hace cumplir al crear o cambiar recursos
# ---------------------------------------------------------------------------
#
# Todas son directivas integradas de Azure; sus identificadores son fijos en
# todos los directorios.

locals {
  policy = {
    allowed_locations          = "/providers/Microsoft.Authorization/policyDefinitions/e56962a6-4747-49cd-b67b-bf8b01975c4c"
    allowed_locations_rg       = "/providers/Microsoft.Authorization/policyDefinitions/e765b5de-1225-4ba3-bd56-1ac6695af988"
    require_tag_rg             = "/providers/Microsoft.Authorization/policyDefinitions/96670d01-0a4d-4649-9c89-2d3abc0a5025"
    not_allowed_resource_types = "/providers/Microsoft.Authorization/policyDefinitions/6c112d4e-5bc7-47ae-a041-ea2d9dccd749"
    storage_secure_transfer    = "/providers/Microsoft.Authorization/policyDefinitions/404c3081-a854-4457-ae30-26a93ef643f9"
    vm_managed_disks           = "/providers/Microsoft.Authorization/policyDefinitions/06a78e20-9358-41c9-923c-fb736d382a4d"
  }
}

# --- Para todo ---------------------------------------------------------------

resource "azurerm_management_group_policy_assignment" "allowed_locations" {
  name                 = "allowed-locations"
  display_name         = "Solo regiones permitidas"
  management_group_id  = azurerm_management_group.root.id
  policy_definition_id = local.policy.allowed_locations

  parameters = jsonencode({
    listOfAllowedLocations = { value = var.allowed_locations }
  })

  non_compliance_message {
    content = "Esta región no está permitida. Regiones admitidas: ${join(", ", var.allowed_locations)}."
  }
}

resource "azurerm_management_group_policy_assignment" "allowed_locations_rg" {
  name                 = "allowed-locations-rg"
  display_name         = "Grupos de recursos solo en regiones permitidas"
  management_group_id  = azurerm_management_group.root.id
  policy_definition_id = local.policy.allowed_locations_rg

  parameters = jsonencode({
    listOfAllowedLocations = { value = var.allowed_locations }
  })

  non_compliance_message {
    content = "Esta región no está permitida para grupos de recursos."
  }
}

resource "azurerm_management_group_policy_assignment" "require_owner_tag" {
  name                 = "require-owner-tag"
  display_name         = "Etiqueta ${var.required_tag} obligatoria en grupos de recursos"
  management_group_id  = azurerm_management_group.root.id
  policy_definition_id = local.policy.require_tag_rg

  parameters = jsonencode({
    tagName = { value = var.required_tag }
  })

  non_compliance_message {
    content = "Todo grupo de recursos necesita la etiqueta ${var.required_tag}."
  }
}

resource "azurerm_management_group_policy_assignment" "vm_managed_disks" {
  name                 = "audit-managed-disks"
  display_name         = "Auditar VM sin discos administrados"
  management_group_id  = azurerm_management_group.root.id
  policy_definition_id = local.policy.vm_managed_disks
}

# --- Zonas de aterrizaje -----------------------------------------------------

resource "azurerm_management_group_policy_assignment" "storage_secure_transfer" {
  name                 = "deny-storage-http"
  display_name         = "Cuentas de almacenamiento solo por HTTPS"
  management_group_id  = azurerm_management_group.landingzones.id
  policy_definition_id = local.policy.storage_secure_transfer

  parameters = jsonencode({
    effect = { value = "Deny" }
  })

  non_compliance_message {
    content = "Las cuentas de almacenamiento deben aceptar solo HTTPS."
  }
}

# Las aplicaciones internas no se publican a Internet: sin IP pública. Lo
# que deba publicarse va en online, detrás de Front Door o del firewall.
resource "azurerm_management_group_policy_assignment" "corp_no_public_ip" {
  name                 = "deny-public-ip"
  display_name         = "Sin IP públicas en aplicaciones internas"
  management_group_id  = azurerm_management_group.landingzone_child["corp"].id
  policy_definition_id = local.policy.not_allowed_resource_types

  parameters = jsonencode({
    listOfResourceTypesNotAllowed = { value = ["Microsoft.Network/publicIPAddresses"] }
  })

  non_compliance_message {
    content = "Las aplicaciones internas no pueden tener IP pública. Publícala desde el grupo online."
  }
}

# --- Pruebas y retirada ------------------------------------------------------

# Las suscripciones de pruebas no pueden conectarse a la red corporativa.
resource "azurerm_management_group_policy_assignment" "sandbox_no_hybrid" {
  name                 = "deny-hybrid-network"
  display_name         = "Pruebas sin conexión a la red corporativa"
  management_group_id  = azurerm_management_group.sandbox.id
  policy_definition_id = local.policy.not_allowed_resource_types

  parameters = jsonencode({
    listOfResourceTypesNotAllowed = {
      value = [
        "Microsoft.Network/virtualNetworkGateways",
        "Microsoft.Network/vpnGateways",
        "Microsoft.Network/expressRouteCircuits",
        "Microsoft.Network/virtualNetworks/virtualNetworkPeerings",
      ]
    }
  })

  non_compliance_message {
    content = "Las suscripciones de pruebas no pueden conectarse a la red corporativa."
  }
}

# En retirada no se crea nada nuevo, solo se apaga lo que queda.
resource "azurerm_management_group_policy_assignment" "decommissioned_no_compute" {
  name                 = "deny-new-compute"
  display_name         = "Sin recursos nuevos en suscripciones en retirada"
  management_group_id  = azurerm_management_group.decommissioned.id
  policy_definition_id = local.policy.not_allowed_resource_types

  parameters = jsonencode({
    listOfResourceTypesNotAllowed = {
      value = [
        "Microsoft.Compute/virtualMachines",
        "Microsoft.Compute/virtualMachineScaleSets",
        "Microsoft.Storage/storageAccounts",
        "Microsoft.Network/publicIPAddresses",
      ]
    }
  })

  non_compliance_message {
    content = "Esta suscripción está en retirada: no admite recursos nuevos."
  }
}
