data "azurerm_client_config" "current" {}

locals {
  # El nombre de la cuenta de almacenamiento es global en todo Azure: se le
  # añade un sufijo fijo derivado de la suscripción para no chocar con otros.
  suffix = substr(sha1(data.azurerm_client_config.current.subscription_id), 0, 8)

  tags = merge({
    project = "02-static-site-frontdoor"
    managed = "terraform"
  }, var.tags)
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.prefix}"
  location = var.location
  tags     = local.tags
}

# ---------------------------------------------------------------------------
# Cuenta de almacenamiento que guarda y sirve los archivos del sitio
# ---------------------------------------------------------------------------

resource "azurerm_storage_account" "site" {
  # checkov:skip=CKV_AZURE_59: Front Door Standard solo llega a orígenes públicos; el acceso privado (Private Link) exige el plan Premium.
  # checkov:skip=CKV_AZURE_35: Mismo motivo: el cortafuegos de la cuenta no puede limitarse a Front Door en el plan Standard.
  # checkov:skip=CKV2_AZURE_33: Mismo motivo: un punto de conexión privado exige Front Door Premium.
  # checkov:skip=CKV2_AZURE_1: Cifrado con claves gestionadas por Microsoft; claves propias exigirían un Key Vault que este proyecto no necesita.
  # checkov:skip=CKV_AZURE_33: La cuenta no usa colas.
  # checkov:skip=CKV2_AZURE_21: El registro de lecturas lo hace Front Door, que es por donde entra el tráfico.
  # checkov:skip=CKV_AZURE_43: El analizador no puede calcular el nombre, que depende de la suscripción; su formato lo verifica la prueba almacenamiento_endurecido.

  name                     = "st${var.prefix}${local.suffix}"
  resource_group_name      = azurerm_resource_group.this.name
  location                 = azurerm_resource_group.this.location
  account_kind             = "StorageV2"
  account_tier             = "Standard"
  account_replication_type = "GZRS"
  tags                     = local.tags

  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false
  shared_access_key_enabled       = false
  local_user_enabled              = false

  sas_policy {
    expiration_period = "00.01:00:00"
  }

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = 7
    }

    container_delete_retention_policy {
      days = 7
    }
  }
}

resource "azurerm_storage_account_static_website" "site" {
  storage_account_id = azurerm_storage_account.site.id
  index_document     = "index.html"
  error_404_document = "404.html"
}

# ---------------------------------------------------------------------------
# Front Door: punto de entrada global, solo HTTPS, con caché y firewall
# ---------------------------------------------------------------------------

resource "azurerm_cdn_frontdoor_profile" "this" {
  name                = "afd-${var.prefix}"
  resource_group_name = azurerm_resource_group.this.name
  sku_name            = "Standard_AzureFrontDoor"
  tags                = local.tags
}

resource "azurerm_cdn_frontdoor_endpoint" "this" {
  name                     = "${var.prefix}-${local.suffix}"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
  tags                     = local.tags
}

resource "azurerm_cdn_frontdoor_origin_group" "site" {
  name                     = "site"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id

  load_balancing {}

  health_probe {
    protocol            = "Https"
    request_type        = "HEAD"
    path                = "/"
    interval_in_seconds = 100
  }
}

resource "azurerm_cdn_frontdoor_origin" "site" {
  name                          = "static-website"
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.site.id
  enabled                       = true

  host_name                      = azurerm_storage_account.site.primary_web_host
  origin_host_header             = azurerm_storage_account.site.primary_web_host
  certificate_name_check_enabled = true
  https_port                     = 443
  http_port                      = 80
  priority                       = 1
  weight                         = 1000
}

# Cabeceras de seguridad en todas las respuestas.
resource "azurerm_cdn_frontdoor_rule_set" "security_headers" {
  name                     = "securityheaders"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id
}

resource "azurerm_cdn_frontdoor_rule" "security_headers" {
  name                      = "addsecurityheaders"
  cdn_frontdoor_rule_set_id = azurerm_cdn_frontdoor_rule_set.security_headers.id
  order                     = 1
  behaviour_on_match        = "Continue"

  actions {
    modify_response_header {
      operator     = "Overwrite"
      header_name  = "Strict-Transport-Security"
      header_value = "max-age=31536000; includeSubDomains"
    }

    modify_response_header {
      operator     = "Overwrite"
      header_name  = "X-Content-Type-Options"
      header_value = "nosniff"
    }

    modify_response_header {
      operator     = "Overwrite"
      header_name  = "X-Frame-Options"
      header_value = "DENY"
    }

    modify_response_header {
      operator     = "Overwrite"
      header_name  = "Referrer-Policy"
      header_value = "strict-origin-when-cross-origin"
    }

    modify_response_header {
      operator     = "Overwrite"
      header_name  = "Content-Security-Policy"
      header_value = "default-src 'self'; img-src 'self' data:; style-src 'self'; frame-ancestors 'none'"
    }
  }

  depends_on = [azurerm_cdn_frontdoor_origin_group.site, azurerm_cdn_frontdoor_origin.site]
}

resource "azurerm_cdn_frontdoor_route" "site" {
  name                          = "site"
  cdn_frontdoor_endpoint_id     = azurerm_cdn_frontdoor_endpoint.this.id
  cdn_frontdoor_origin_group_id = azurerm_cdn_frontdoor_origin_group.site.id
  cdn_frontdoor_origin_ids      = [azurerm_cdn_frontdoor_origin.site.id]
  cdn_frontdoor_rule_set_ids    = [azurerm_cdn_frontdoor_rule_set.security_headers.id]

  patterns_to_match      = ["/*"]
  supported_protocols    = ["Http", "Https"]
  https_redirect_enabled = true
  forwarding_protocol    = "HttpsOnly"
  link_to_default_domain = true

  cache {
    query_string_caching_behavior = "IgnoreQueryString"
    compression_enabled           = true
    content_types_to_compress     = ["text/html", "text/css", "application/javascript", "image/svg+xml"]
  }
}

# Firewall de aplicaciones web. El plan Standard admite reglas propias; los
# conjuntos de reglas administrados por Microsoft exigen el plan Premium.
resource "azurerm_cdn_frontdoor_firewall_policy" "this" {
  # checkov:skip=CKV_AZURE_221: Mismo motivo que arriba: los conjuntos de reglas administrados (entre ellos Log4j) exigen Front Door Premium. Un sitio estático no ejecuta código del servidor.

  name                              = "waf${var.prefix}"
  resource_group_name               = azurerm_resource_group.this.name
  sku_name                          = azurerm_cdn_frontdoor_profile.this.sku_name
  enabled                           = true
  mode                              = "Prevention"
  custom_block_response_status_code = 403
  tags                              = local.tags

  # Un sitio estático solo necesita leer.
  custom_rule {
    name     = "SoloLectura"
    enabled  = true
    priority = 1
    type     = "MatchRule"
    action   = "Block"

    match_condition {
      match_variable     = "RequestMethod"
      operator           = "Equal"
      negation_condition = true
      match_values       = ["GET", "HEAD", "OPTIONS"]
    }
  }

  # Limita las peticiones por IP para frenar abusos.
  custom_rule {
    name                           = "LimitePorIP"
    enabled                        = true
    priority                       = 2
    type                           = "RateLimitRule"
    action                         = "Block"
    rate_limit_duration_in_minutes = 1
    rate_limit_threshold           = var.rate_limit_per_minute

    match_condition {
      match_variable = "RemoteAddr"
      operator       = "IPMatch"
      match_values   = ["0.0.0.0/0", "::/0"]
    }
  }
}

resource "azurerm_cdn_frontdoor_security_policy" "this" {
  name                     = "waf"
  cdn_frontdoor_profile_id = azurerm_cdn_frontdoor_profile.this.id

  security_policies {
    firewall {
      cdn_frontdoor_firewall_policy_id = azurerm_cdn_frontdoor_firewall_policy.this.id

      association {
        domain {
          cdn_frontdoor_domain_id = azurerm_cdn_frontdoor_endpoint.this.id
        }
        patterns_to_match = ["/*"]
      }
    }
  }
}

# ---------------------------------------------------------------------------
# Permisos para publicar desde GitHub Actions (opcional)
# ---------------------------------------------------------------------------

# Subir archivos al contenedor $web, sin claves de la cuenta.
resource "azurerm_role_assignment" "deployer_blob" {
  count = var.deployer_principal_id == null ? 0 : 1

  scope                = azurerm_storage_account.site.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = var.deployer_principal_id
  principal_type       = "ServicePrincipal"
}

# Vaciar la caché de Front Door tras cada publicación.
resource "azurerm_role_assignment" "deployer_cdn" {
  count = var.deployer_principal_id == null ? 0 : 1

  scope                = azurerm_cdn_frontdoor_profile.this.id
  role_definition_name = "CDN Endpoint Contributor"
  principal_id         = var.deployer_principal_id
  principal_type       = "ServicePrincipal"
}
