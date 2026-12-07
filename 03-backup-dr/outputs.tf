output "vault_name" {
  description = "Almacén de Recovery Services con las copias."
  value       = azurerm_recovery_services_vault.this.name
}

output "primary_resource_group" {
  description = "Grupo de recursos de la región principal."
  value       = azurerm_resource_group.primary.name
}

output "vm_name" {
  description = "VM protegida."
  value       = azurerm_linux_virtual_machine.app.name
}

output "dr_resource_group" {
  description = "Grupo de recursos de la región de recuperación."
  value       = azurerm_resource_group.dr.name
}

output "dr_subnet_id" {
  description = "Subred donde se conecta la VM restaurada."
  value       = azurerm_subnet.restore.id
}

output "dr_staging_storage_account" {
  description = "Cuenta de paso para restaurar en la región de recuperación."
  value       = azurerm_storage_account.staging.name
}
