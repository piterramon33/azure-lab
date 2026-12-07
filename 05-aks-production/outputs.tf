output "resource_group" {
  description = "Grupo de recursos del clúster."
  value       = azurerm_resource_group.this.name
}

output "cluster_name" {
  description = "Nombre del clúster."
  value       = azurerm_kubernetes_cluster.this.name
}

output "oidc_issuer_url" {
  description = "Emisor OIDC, para crear identidades federadas de las aplicaciones."
  value       = azurerm_kubernetes_cluster.this.oidc_issuer_url
}

output "container_registry" {
  description = "Servidor del registro de contenedores privado."
  value       = azurerm_container_registry.this.login_server
}
