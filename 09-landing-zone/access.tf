# ---------------------------------------------------------------------------
# Permisos: a grupos del proyecto 6, en el nivel justo de la jerarquía
# ---------------------------------------------------------------------------

locals {
  role_assignments = {
    for k, v in {
      # Administran la plataforma compartida, no las aplicaciones.
      platform_admins = {
        principal_id = var.access_groups.platform_admins
        scope        = azurerm_management_group.platform.id
        role         = "Contributor"
      }
      # Despliegan y operan aplicaciones, no la red ni la identidad.
      developers = {
        principal_id = var.access_groups.developers
        scope        = azurerm_management_group.landingzones.id
        role         = "Contributor"
      }
      # Ven todo y no cambian nada.
      readers = {
        principal_id = var.access_groups.readers
        scope        = azurerm_management_group.root.id
        role         = "Reader"
      }
    } : k => v if v.principal_id != null
  }
}

resource "azurerm_role_assignment" "groups" {
  for_each = local.role_assignments

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = each.value.principal_id
  principal_type       = "Group"
}
