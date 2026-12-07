# ---------------------------------------------------------------------------
# Registro de contenedores privado
# ---------------------------------------------------------------------------
#
# Premium es el único plan que admite punto de conexión privado y
# redundancia entre zonas. El clúster descarga las imágenes por la red
# privada, sin pasar por Internet.

resource "azurerm_container_registry" "this" {
  # checkov:skip=CKV_AZURE_165: Un registro en una sola región; la réplica a otra región se añade junto con un segundo clúster.
  # checkov:skip=CKV_AZURE_163: El análisis de vulnerabilidades de imágenes lo hace Microsoft Defender for Containers, de pago por nodo.
  # checkov:skip=CKV_AZURE_166: La cuarentena bloquea toda imagen hasta que un analizador la apruebe; sin Defender, ninguna saldría.
  # checkov:skip=CKV_AZURE_164: El proveedor (versión 5) ya no ofrece la confianza de contenido de Docker; las imágenes se firman con Notation, fuera de Terraform.

  name                = "acr${var.prefix}${local.suffix}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "Premium"
  tags                = local.tags

  admin_enabled                 = false
  anonymous_pull_enabled        = false
  public_network_access_enabled = false
  zone_redundancy_enabled       = true
  data_endpoint_enabled         = true
  export_policy_enabled         = false

  # Borra a los 7 días las imágenes sin etiqueta.
  retention_policy_in_days = 7
}

resource "azurerm_private_dns_zone" "acr" {
  name                = "privatelink.azurecr.io"
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "acr" {
  name                 = "acr-to-${azurerm_virtual_network.this.name}"
  private_dns_zone_id  = azurerm_private_dns_zone.acr.id
  virtual_network_id   = azurerm_virtual_network.this.id
  registration_enabled = false
  tags                 = local.tags
}

resource "azurerm_private_endpoint" "acr" {
  name                = "pe-${azurerm_container_registry.this.name}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = local.tags

  private_service_connection {
    name                           = "registry"
    private_connection_resource_id = azurerm_container_registry.this.id
    subresource_names              = ["registry"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.acr.id]
  }
}

# Los nodos pueden descargar imágenes, y nada más. Se concede antes de crear
# el clúster, así el primer despliegue ya puede descargar.
resource "azurerm_role_assignment" "kubelet_acr_pull" {
  scope                = azurerm_container_registry.this.id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_user_assigned_identity.kubelet.principal_id
  principal_type       = "ServicePrincipal"
}
