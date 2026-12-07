# ---------------------------------------------------------------------------
# Jerarquía de grupos de administración
# ---------------------------------------------------------------------------
#
#   <prefix>                     directivas para todo
#   ├── platform                 lo que comparten todas las cargas de trabajo
#   │   ├── management           registros, monitoreo, copias (proyectos 3 y 8)
#   │   ├── connectivity         hub, VPN, firewall (proyecto 7)
#   │   └── identity             controladores de dominio, identidad
#   ├── landingzones             donde viven las aplicaciones
#   │   ├── corp                 aplicaciones internas: sin IP pública
#   │   └── online               aplicaciones publicadas a Internet
#   ├── sandbox                  pruebas sin conexión con lo demás
#   └── decommissioned           suscripciones en retirada
#
# Las directivas y los permisos se asignan a un grupo y se heredan hacia
# abajo, así que cada suscripción nueva cumple las reglas desde el primer día.

resource "azurerm_management_group" "root" {
  name                       = var.prefix
  display_name               = var.root_display_name
  parent_management_group_id = var.parent_management_group_id
}

resource "azurerm_management_group" "platform" {
  name                       = "${var.prefix}-platform"
  display_name               = "Plataforma"
  parent_management_group_id = azurerm_management_group.root.id
}

resource "azurerm_management_group" "landingzones" {
  name                       = "${var.prefix}-landingzones"
  display_name               = "Zonas de aterrizaje"
  parent_management_group_id = azurerm_management_group.root.id
}

resource "azurerm_management_group" "sandbox" {
  name                       = "${var.prefix}-sandbox"
  display_name               = "Pruebas"
  parent_management_group_id = azurerm_management_group.root.id
}

resource "azurerm_management_group" "decommissioned" {
  name                       = "${var.prefix}-decommissioned"
  display_name               = "En retirada"
  parent_management_group_id = azurerm_management_group.root.id
}

locals {
  platform_children = {
    management   = "Gestión"
    connectivity = "Conectividad"
    identity     = "Identidad"
  }

  landingzone_children = {
    corp   = "Corporativas"
    online = "Publicadas"
  }

  # Todos los grupos por su nombre corto, para colocar suscripciones.
  management_groups = merge(
    { for k, mg in azurerm_management_group.platform_child : k => mg.id },
    { for k, mg in azurerm_management_group.landingzone_child : k => mg.id },
    {
      sandbox        = azurerm_management_group.sandbox.id
      decommissioned = azurerm_management_group.decommissioned.id
    },
  )

  subscription_placements = merge([
    for group, subs in var.subscriptions : {
      for sub in subs : "${group}/${sub}" => { group = group, subscription_id = sub }
    }
  ]...)
}

resource "azurerm_management_group" "platform_child" {
  for_each = local.platform_children

  name                       = "${var.prefix}-${each.key}"
  display_name               = each.value
  parent_management_group_id = azurerm_management_group.platform.id
}

resource "azurerm_management_group" "landingzone_child" {
  for_each = local.landingzone_children

  name                       = "${var.prefix}-${each.key}"
  display_name               = each.value
  parent_management_group_id = azurerm_management_group.landingzones.id
}

resource "azurerm_management_group_subscription_association" "this" {
  for_each = local.subscription_placements

  management_group_id = local.management_groups[each.value.group]
  subscription_id     = "/subscriptions/${each.value.subscription_id}"
}
