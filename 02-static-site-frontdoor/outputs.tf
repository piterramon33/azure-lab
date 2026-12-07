output "url" {
  description = "Dirección pública del sitio, servida por Front Door."
  value       = "https://${azurerm_cdn_frontdoor_endpoint.this.host_name}"
}

output "resource_group" {
  description = "Grupo de recursos que contiene todo el proyecto."
  value       = azurerm_resource_group.this.name
}

output "storage_account" {
  description = "Cuenta de almacenamiento donde se publican los archivos (contenedor $web)."
  value       = azurerm_storage_account.site.name
}

output "frontdoor_profile" {
  description = "Perfil de Front Door, para vaciar su caché."
  value       = azurerm_cdn_frontdoor_profile.this.name
}

output "frontdoor_endpoint" {
  description = "Punto de conexión de Front Door, para vaciar su caché."
  value       = azurerm_cdn_frontdoor_endpoint.this.name
}
