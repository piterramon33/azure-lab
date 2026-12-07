# ---------------------------------------------------------------------------
# Azure Firewall: todo el tráfico entre spokes, hacia el centro de datos local
# y hacia Internet pasa por aquí, y solo se permite lo que está escrito.
# ---------------------------------------------------------------------------

resource "azurerm_public_ip" "firewall" {
  count = var.enable_firewall ? 1 : 0

  name                = "pip-${var.prefix}-fw"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = local.tags
}

resource "azurerm_firewall_policy" "this" {
  # checkov:skip=CKV_AZURE_220: La detección y prevención de intrusiones (IDPS) solo existe en Azure Firewall Premium, con un coste base mucho mayor.

  count = var.enable_firewall ? 1 : 0

  name                = "afwp-${var.prefix}"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  sku                 = "Standard"
  tags                = local.tags

  # Bloquea el tráfico hacia y desde direcciones maliciosas conocidas.
  threat_intelligence_mode = "Deny"

  # El firewall resuelve los nombres, así las reglas por FQDN funcionan.
  dns {
    proxy_enabled = true
  }
}

resource "azurerm_firewall_policy_rule_collection_group" "this" {
  count = var.enable_firewall ? 1 : 0

  name               = "default"
  firewall_policy_id = azurerm_firewall_policy.this[0].id
  priority           = 100

  network_rule_collection {
    name     = "entre-redes"
    priority = 100
    action   = "Allow"

    # La aplicación habla con la base de datos, y solo por su puerto.
    rule {
      name                  = "app-a-datos"
      protocols             = ["TCP"]
      source_addresses      = [var.spokes["app"]]
      destination_addresses = [var.spokes["data"]]
      destination_ports     = ["5432"]
    }

    # Desde el centro de datos local: entrar a la aplicación y administrarla.
    rule {
      name                  = "local-a-app"
      protocols             = ["TCP"]
      source_addresses      = [var.onprem_cidr]
      destination_addresses = [var.spokes["app"]]
      destination_ports     = ["443", "22"]
    }
  }

  application_rule_collection {
    name     = "salida-a-internet"
    priority = 200
    action   = "Allow"

    # Las VM solo salen a Internet para actualizar el sistema.
    rule {
      name              = "actualizaciones-ubuntu"
      source_addresses  = values(var.spokes)
      destination_fqdns = ["*.ubuntu.com", "*.canonical.com"]

      protocols {
        type = "Http"
        port = 80
      }

      protocols {
        type = "Https"
        port = 443
      }
    }
  }
}

resource "azurerm_firewall" "this" {
  # checkov:skip=CKV_AZURE_216: La inteligencia de amenazas en modo Deny está en la directiva del firewall, que es donde Azure la aplica cuando hay directiva.

  count = var.enable_firewall ? 1 : 0

  name                = "afw-${var.prefix}"
  location            = azurerm_resource_group.hub.location
  resource_group_name = azurerm_resource_group.hub.name
  sku_name            = "AZFW_VNet"
  sku_tier            = "Standard"
  firewall_policy_id  = azurerm_firewall_policy.this[0].id
  zones               = ["1", "2", "3"]
  tags                = local.tags

  ip_configuration {
    name                 = "default"
    subnet_id            = azurerm_subnet.firewall.id
    public_ip_address_id = azurerm_public_ip.firewall[0].id
  }

  depends_on = [azurerm_firewall_policy_rule_collection_group.this]
}
