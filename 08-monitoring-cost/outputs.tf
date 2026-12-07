output "resource_group" {
  description = "Grupo de recursos del monitoreo."
  value       = azurerm_resource_group.this.name
}

output "log_analytics_workspace" {
  description = "Área de trabajo con el registro de actividad de la suscripción."
  value       = azurerm_log_analytics_workspace.this.name
}

output "action_group_id" {
  description = "Grupo de acciones que otros proyectos pueden reutilizar en sus alertas."
  value       = azurerm_monitor_action_group.ops.id
}

output "monthly_budget" {
  description = "Presupuesto mensual configurado."
  value       = var.monthly_budget
}
