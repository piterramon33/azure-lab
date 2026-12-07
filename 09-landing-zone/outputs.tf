output "management_groups" {
  description = "Nombres de los grupos de administración creados."
  value = merge(
    {
      root           = azurerm_management_group.root.name
      platform       = azurerm_management_group.platform.name
      landingzones   = azurerm_management_group.landingzones.name
      sandbox        = azurerm_management_group.sandbox.name
      decommissioned = azurerm_management_group.decommissioned.name
    },
    { for k, mg in azurerm_management_group.platform_child : k => mg.name },
    { for k, mg in azurerm_management_group.landingzone_child : k => mg.name },
  )
}

output "policy_assignments" {
  description = "Directivas asignadas."
  value = [
    for a in [
      azurerm_management_group_policy_assignment.allowed_locations,
      azurerm_management_group_policy_assignment.allowed_locations_rg,
      azurerm_management_group_policy_assignment.require_owner_tag,
      azurerm_management_group_policy_assignment.vm_managed_disks,
      azurerm_management_group_policy_assignment.storage_secure_transfer,
      azurerm_management_group_policy_assignment.corp_no_public_ip,
      azurerm_management_group_policy_assignment.sandbox_no_hybrid,
      azurerm_management_group_policy_assignment.decommissioned_no_compute,
    ] : a.display_name
  ]
}
