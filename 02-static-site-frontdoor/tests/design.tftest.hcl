# Pruebas del diseño con un proveedor de Azure simulado.
# No necesitan suscripción y no crean nada.

mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      subscription_id = "00000000-0000-0000-0000-000000000000"
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      object_id       = "00000000-0000-0000-0000-000000000002"
    }
  }
}

run "almacenamiento_endurecido" {
  command = plan

  assert {
    condition     = azurerm_storage_account.site.https_traffic_only_enabled && azurerm_storage_account.site.min_tls_version == "TLS1_2"
    error_message = "La cuenta solo debe aceptar HTTPS con TLS 1.2 o superior."
  }

  assert {
    condition     = azurerm_storage_account.site.allow_nested_items_to_be_public == false
    error_message = "Ningún contenedor debe poder hacerse público; el sitio se sirve por el punto de conexión web."
  }

  assert {
    condition     = azurerm_storage_account.site.shared_access_key_enabled == false
    error_message = "La cuenta no debe aceptar claves compartidas: se publica con Entra ID."
  }

  assert {
    condition     = azurerm_storage_account.site.blob_properties[0].versioning_enabled
    error_message = "El versionado permite volver a una versión anterior del sitio."
  }

  assert {
    condition     = length(regexall("^st[a-z0-9]{3,10}[0-9a-f]{8}$", azurerm_storage_account.site.name)) == 1
    error_message = "El nombre de la cuenta debe ser válido en Azure: minúsculas y números, como máximo 24."
  }
}

run "sitio_con_pagina_de_error" {
  command = plan

  assert {
    condition     = azurerm_storage_account_static_website.site.index_document == "index.html"
    error_message = "La página de inicio debe ser index.html."
  }

  assert {
    condition     = azurerm_storage_account_static_website.site.error_404_document == "404.html"
    error_message = "Debe haber una página propia para los errores 404."
  }

  assert {
    condition     = fileexists("${path.module}/site/index.html") && fileexists("${path.module}/site/404.html")
    error_message = "Los documentos que nombra la configuración deben existir en site/."
  }
}

run "front_door_solo_https" {
  command = plan

  assert {
    condition     = azurerm_cdn_frontdoor_route.site.https_redirect_enabled && azurerm_cdn_frontdoor_route.site.forwarding_protocol == "HttpsOnly"
    error_message = "Front Door debe redirigir HTTP a HTTPS y hablar con el origen solo por HTTPS."
  }

  assert {
    condition     = azurerm_cdn_frontdoor_origin.site.certificate_name_check_enabled
    error_message = "Front Door debe comprobar el certificado del origen."
  }

  assert {
    condition     = azurerm_cdn_frontdoor_origin_group.site.health_probe[0].protocol == "Https"
    error_message = "La sonda de salud debe usar HTTPS."
  }

  assert {
    condition     = length(azurerm_cdn_frontdoor_route.site.cdn_frontdoor_rule_set_ids) == 1
    error_message = "La ruta debe aplicar el conjunto de cabeceras de seguridad."
  }
}

run "cabeceras_de_seguridad" {
  command = plan

  assert {
    condition = toset([
      for h in azurerm_cdn_frontdoor_rule.security_headers.actions[0].modify_response_header : h.header_name
      ]) == toset([
      "Strict-Transport-Security",
      "X-Content-Type-Options",
      "X-Frame-Options",
      "Referrer-Policy",
      "Content-Security-Policy",
    ])
    error_message = "Deben añadirse las cinco cabeceras de seguridad."
  }
}

run "firewall_en_modo_prevencion" {
  command = plan

  assert {
    condition     = azurerm_cdn_frontdoor_firewall_policy.this.enabled && azurerm_cdn_frontdoor_firewall_policy.this.mode == "Prevention"
    error_message = "El firewall debe bloquear, no solo registrar."
  }

  assert {
    condition = anytrue([
      for r in azurerm_cdn_frontdoor_firewall_policy.this.custom_rule :
      r.type == "RateLimitRule" && r.action == "Block" && r.rate_limit_threshold == 300
    ])
    error_message = "Debe haber un límite de peticiones por IP."
  }

  assert {
    condition = anytrue([
      for r in azurerm_cdn_frontdoor_firewall_policy.this.custom_rule :
      r.action == "Block" && anytrue([
        for m in r.match_condition : m.match_variable == "RequestMethod" && m.negation_condition
      ])
    ])
    error_message = "Deben bloquearse los métodos que no sean de lectura."
  }
}

run "sin_permisos_de_publicacion_por_defecto" {
  command = plan

  assert {
    condition     = length(azurerm_role_assignment.deployer_blob) == 0 && length(azurerm_role_assignment.deployer_cdn) == 0
    error_message = "Sin identidad indicada no debe asignarse ningún permiso."
  }
}

run "permisos_minimos_para_publicar" {
  command = plan

  variables {
    deployer_principal_id = "00000000-0000-0000-0000-000000000099"
  }

  assert {
    condition     = azurerm_role_assignment.deployer_blob[0].role_definition_name == "Storage Blob Data Contributor"
    error_message = "La identidad de publicación solo debe poder escribir datos en la cuenta."
  }

  assert {
    condition     = azurerm_role_assignment.deployer_cdn[0].role_definition_name == "CDN Endpoint Contributor"
    error_message = "La identidad de publicación solo debe poder vaciar la caché de Front Door."
  }
}

run "rechaza_limite_demasiado_bajo" {
  command = plan

  variables {
    rate_limit_per_minute = 5
  }

  expect_failures = [
    var.rate_limit_per_minute,
  ]
}
