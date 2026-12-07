# ---------------------------------------------------------------------------
# Región de recuperación: dónde se restaura si falla la principal
# ---------------------------------------------------------------------------
#
# Restaurar una VM en otra región exige que allí existan de antemano una red
# donde conectarla y una cuenta de almacenamiento de paso. Se crean vacías
# y baratas, listas para el día que hagan falta.

resource "azurerm_resource_group" "dr" {
  name     = "rg-${var.prefix}-dr"
  location = var.secondary_location
  tags     = local.tags
}

resource "azurerm_virtual_network" "dr" {
  name                = "vnet-${var.prefix}-dr"
  location            = azurerm_resource_group.dr.location
  resource_group_name = azurerm_resource_group.dr.name
  # Rango distinto del principal, por si algún día se conectan las dos redes.
  address_space = ["10.31.0.0/16"]
  tags          = local.tags
}

resource "azurerm_subnet" "restore" {
  name                            = "snet-restore"
  resource_group_name             = azurerm_resource_group.dr.name
  virtual_network_name            = azurerm_virtual_network.dr.name
  address_prefixes                = ["10.31.1.0/24"]
  default_outbound_access_enabled = false
}

resource "azurerm_network_security_group" "restore" {
  name                = "nsg-${var.prefix}-restore"
  location            = azurerm_resource_group.dr.location
  resource_group_name = azurerm_resource_group.dr.name
  tags                = local.tags
}

resource "azurerm_subnet_network_security_group_association" "restore" {
  subnet_id                 = azurerm_subnet.restore.id
  network_security_group_id = azurerm_network_security_group.restore.id
}

# Cuenta de paso: Azure Backup deja aquí los datos de la VM mientras la
# restaura. Solo la usa el propio servicio, que entra como servicio de
# confianza aunque la cuenta niegue el resto del tráfico.
resource "azurerm_storage_account" "staging" {
  # checkov:skip=CKV_AZURE_59: Azure Backup entra como servicio de confianza, lo que exige dejar el acceso público en "redes seleccionadas" en lugar de desactivarlo; el resto del tráfico se niega.
  # checkov:skip=CKV2_AZURE_33: Mismo motivo: no hay cargas que lleguen por un punto de conexión privado.
  # checkov:skip=CKV2_AZURE_40: La restauración escribe en la cuenta con sus mecanismos propios; desactivar las claves compartidas no está probado con Azure Backup.
  # checkov:skip=CKV2_AZURE_41: Mismo motivo que las claves compartidas.
  # checkov:skip=CKV2_AZURE_1: Cifrado con claves gestionadas por Microsoft: los datos son temporales.
  # checkov:skip=CKV_AZURE_33: La cuenta no usa colas.
  # checkov:skip=CKV2_AZURE_21: Cuenta de paso sin lecturas de usuarios que registrar.
  # checkov:skip=CKV2_AZURE_38: Los datos son temporales: la copia buena está en el almacén.
  # checkov:skip=CKV_AZURE_43: El analizador no puede calcular el nombre, que depende de la suscripción; su formato lo verifica la prueba region_de_recuperacion_preparada.

  name                     = "st${var.prefix}dr${local.suffix}"
  resource_group_name      = azurerm_resource_group.dr.name
  location                 = azurerm_resource_group.dr.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "GRS"
  tags                     = local.tags

  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  local_user_enabled              = false

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
}
