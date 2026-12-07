data "azurerm_client_config" "current" {}

locals {
  suffix = substr(sha1(data.azurerm_client_config.current.subscription_id), 0, 8)

  tags = merge({
    project = "03-backup-dr"
    managed = "terraform"
  }, var.tags)
}

check "regiones_distintas" {
  assert {
    condition     = lower(var.primary_location) != lower(var.secondary_location)
    error_message = "La región de recuperación debe ser distinta de la principal."
  }
}

# ---------------------------------------------------------------------------
# Región principal: la carga de trabajo protegida
# ---------------------------------------------------------------------------

resource "azurerm_resource_group" "primary" {
  name     = "rg-${var.prefix}"
  location = var.primary_location
  tags     = local.tags
}

resource "azurerm_virtual_network" "primary" {
  name                = "vnet-${var.prefix}"
  location            = azurerm_resource_group.primary.location
  resource_group_name = azurerm_resource_group.primary.name
  address_space       = ["10.30.0.0/16"]
  tags                = local.tags
}

# La copia de una VM de Azure no pasa por la red de la VM, así que la subred
# no necesita salida a Internet.
resource "azurerm_subnet" "app" {
  name                            = "snet-app"
  resource_group_name             = azurerm_resource_group.primary.name
  virtual_network_name            = azurerm_virtual_network.primary.name
  address_prefixes                = ["10.30.1.0/24"]
  default_outbound_access_enabled = false
}

# Sin reglas propias: las predeterminadas de Azure ya niegan la entrada desde
# Internet.
resource "azurerm_network_security_group" "app" {
  name                = "nsg-${var.prefix}-app"
  location            = azurerm_resource_group.primary.location
  resource_group_name = azurerm_resource_group.primary.name
  tags                = local.tags
}

resource "azurerm_subnet_network_security_group_association" "app" {
  subnet_id                 = azurerm_subnet.app.id
  network_security_group_id = azurerm_network_security_group.app.id
}

resource "tls_private_key" "admin" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "azurerm_network_interface" "app" {
  name                = "nic-${var.prefix}-app"
  location            = azurerm_resource_group.primary.location
  resource_group_name = azurerm_resource_group.primary.name
  tags                = local.tags

  ip_configuration {
    name                          = "internal"
    subnet_id                     = azurerm_subnet.app.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_linux_virtual_machine" "app" {
  # checkov:skip=CKV_AZURE_50: Azure Backup instala su propia extensión en la VM para tomar instantáneas coherentes; sin extensiones no hay copia.

  name                  = "vm-${var.prefix}-app"
  location              = azurerm_resource_group.primary.location
  resource_group_name   = azurerm_resource_group.primary.name
  size                  = var.vm_size
  admin_username        = var.admin_username
  network_interface_ids = [azurerm_network_interface.app.id]
  custom_data           = base64encode(file("${path.module}/cloud-init.yaml"))
  tags                  = local.tags

  admin_ssh_key {
    username   = var.admin_username
    public_key = tls_private_key.admin.public_key_openssh
  }

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
  }

  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }

  depends_on = [azurerm_subnet_network_security_group_association.app]
}

# ---------------------------------------------------------------------------
# Almacén de copias: geo-replicado a la región pareja
# ---------------------------------------------------------------------------

resource "azurerm_recovery_services_vault" "this" {
  name                = "rsv-${var.prefix}"
  location            = azurerm_resource_group.primary.location
  resource_group_name = azurerm_resource_group.primary.name
  sku                 = "Standard"
  tags                = local.tags

  # Las copias se replican a la región pareja y se pueden restaurar allí
  # aunque la región principal no esté disponible.
  storage_mode_type            = "GeoRedundant"
  cross_region_restore_enabled = true

  # Protege los puntos de recuperación contra borrados y contra que se acorte
  # su retención (por ejemplo, tras un robo de credenciales).
  immutability = var.immutability

  public_network_access_enabled = false

  # Identidad propia del almacén, para usar claves de cifrado de Key Vault o
  # puntos de conexión privados sin credenciales guardadas.
  identity {
    type = "SystemAssigned"
  }

  monitoring {
    alerts_for_all_job_failures_enabled            = true
    alerts_for_critical_operation_failures_enabled = true
  }
}

# Política mejorada (V2): admite VM con inicio seguro y guarda las
# instantáneas más días para restaurar rápido.
resource "azurerm_backup_policy_vm" "daily" {
  name                           = "daily-${var.daily_retention_days}d"
  resource_group_name            = azurerm_resource_group.primary.name
  recovery_vault_name            = azurerm_recovery_services_vault.this.name
  policy_type                    = "V2"
  timezone                       = "UTC"
  instant_restore_retention_days = 7

  backup {
    frequency = "Daily"
    time      = var.backup_time_utc
  }

  retention_daily {
    count = var.daily_retention_days
  }

  retention_weekly {
    count    = 8
    weekdays = ["Sunday"]
  }

  retention_monthly {
    count    = 12
    weekdays = ["Sunday"]
    weeks    = ["First"]
  }
}

resource "azurerm_backup_protected_vm" "app" {
  resource_group_name = azurerm_resource_group.primary.name
  recovery_vault_name = azurerm_recovery_services_vault.this.name
  source_vm_id        = azurerm_linux_virtual_machine.app.id
  backup_policy_id    = azurerm_backup_policy_vm.daily.id
}
