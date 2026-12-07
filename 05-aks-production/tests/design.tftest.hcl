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

run "api_privada_y_solo_entra_id" {
  command = plan

  assert {
    condition     = azurerm_kubernetes_cluster.this.private_cluster_enabled && azurerm_kubernetes_cluster.this.private_cluster_public_fqdn_enabled == false
    error_message = "La API de Kubernetes no debe ser accesible desde Internet."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.local_account_disabled
    error_message = "No debe haber cuentas de administrador locales: solo identidades de Entra ID."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.azure_active_directory_role_based_access_control[0].azure_rbac_enabled
    error_message = "Los permisos dentro del clúster deben gestionarse con Azure RBAC."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.run_command_enabled
    error_message = "Debe poder administrarse un clúster privado sin VPN (az aks command invoke)."
  }

  assert {
    condition     = azurerm_role_assignment.deployer_cluster_admin.principal_id == "00000000-0000-0000-0000-000000000002"
    error_message = "Quien despliega debe poder entrar al clúster la primera vez."
  }
}

run "alta_disponibilidad" {
  command = plan

  assert {
    condition     = azurerm_kubernetes_cluster.this.sku_tier == "Standard"
    error_message = "La API debe tener acuerdo de nivel de servicio."
  }

  assert {
    condition     = toset(azurerm_kubernetes_cluster.this.default_node_pool[0].zones) == toset(["1", "2", "3"]) && azurerm_kubernetes_cluster.this.default_node_pool[0].min_count >= 3
    error_message = "Los nodos del sistema deben repartirse en las tres zonas, uno por zona como mínimo."
  }

  assert {
    condition     = toset(azurerm_kubernetes_cluster_node_pool.apps.zones) == toset(["1", "2", "3"]) && azurerm_kubernetes_cluster_node_pool.apps.auto_scaling_enabled
    error_message = "Los nodos de aplicaciones deben repartirse en zonas y escalar solos."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.default_node_pool[0].only_critical_addons_enabled
    error_message = "Las aplicaciones no deben ejecutarse en los nodos del sistema."
  }
}

run "red_y_cargas_de_trabajo" {
  command = plan

  assert {
    condition     = azurerm_kubernetes_cluster.this.network_profile[0].network_plugin_mode == "overlay" && azurerm_kubernetes_cluster.this.network_profile[0].network_policy == "cilium"
    error_message = "Red Azure CNI Overlay con directivas de red de Cilium."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.oidc_issuer_enabled && azurerm_kubernetes_cluster.this.workload_identity_enabled
    error_message = "Las aplicaciones deben autenticarse en Azure con identidades federadas, sin secretos."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.azure_policy_enabled
    error_message = "Las directivas de Azure deben aplicarse dentro del clúster."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.default_node_pool[0].os_disk_type == "Ephemeral" && azurerm_kubernetes_cluster_node_pool.apps.os_disk_type == "Ephemeral"
    error_message = "Los discos efímeros arrancan más rápido y no guardan datos entre reinicios."
  }
}

run "actualizaciones_automaticas" {
  command = plan

  assert {
    condition     = azurerm_kubernetes_cluster.this.automatic_upgrade_channel == "patch" && azurerm_kubernetes_cluster.this.node_os_upgrade_channel == "NodeImage"
    error_message = "Los parches de Kubernetes y del sistema de los nodos deben aplicarse solos."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.maintenance_window_auto_upgrade[0].day_of_week == "Sunday"
    error_message = "Las actualizaciones deben hacerse en una ventana de mantenimiento."
  }
}

run "registro_privado" {
  command = plan

  assert {
    condition     = azurerm_container_registry.this.admin_enabled == false && azurerm_container_registry.this.public_network_access_enabled == false
    error_message = "El registro no debe tener usuario administrador ni acceso público."
  }

  assert {
    condition     = azurerm_role_assignment.kubelet_acr_pull.role_definition_name == "AcrPull"
    error_message = "Los nodos solo deben poder descargar imágenes."
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.identity[0].type == "UserAssigned" && length(azurerm_kubernetes_cluster.this.kubelet_identity) == 1
    error_message = "El clúster y sus nodos deben usar identidades propias, creadas antes que él."
  }

  assert {
    condition     = azurerm_role_assignment.control_plane_network.role_definition_name == "Network Contributor" && azurerm_role_assignment.control_plane_kubelet_operator.role_definition_name == "Managed Identity Operator"
    error_message = "El plano de control solo necesita conectar a la subred y asignar la identidad de los nodos."
  }

  assert {
    condition     = azurerm_private_endpoint.acr.private_service_connection[0].subresource_names == tolist(["registry"])
    error_message = "El registro debe ser accesible por un punto de conexión privado."
  }

  assert {
    condition     = length(regexall("^acr[a-z0-9]{3,10}[0-9a-f]{8}$", azurerm_container_registry.this.name)) == 1
    error_message = "El nombre del registro debe ser solo minúsculas y números."
  }
}

run "api_publica_limitada" {
  command = plan

  variables {
    private_cluster      = false
    authorized_ip_ranges = ["203.0.113.10/32"]
  }

  assert {
    condition     = azurerm_kubernetes_cluster.this.api_server_access_profile[0].authorized_ip_ranges == toset(["203.0.113.10/32"])
    error_message = "Una API pública debe limitarse a los rangos indicados."
  }
}

run "rechaza_api_publica_abierta" {
  command = plan

  variables {
    private_cluster = false
  }

  expect_failures = [
    var.authorized_ip_ranges,
  ]
}

run "rechaza_maximo_menor_que_minimo" {
  command = plan

  variables {
    user_node_min_count = 4
    user_node_max_count = 2
  }

  expect_failures = [
    var.user_node_max_count,
  ]
}
