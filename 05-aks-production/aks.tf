# ---------------------------------------------------------------------------
# Registros del clúster (Container Insights)
# ---------------------------------------------------------------------------

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.prefix}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = 2
  tags                = local.tags
}

# ---------------------------------------------------------------------------
# Identidades del clúster, creadas antes que él
# ---------------------------------------------------------------------------
#
# Con identidades propias, los permisos (red, registro) existen antes de que
# arranque el primer nodo, y sobreviven si el clúster se recrea.

resource "azurerm_user_assigned_identity" "control_plane" {
  name                = "id-${var.prefix}-control-plane"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

resource "azurerm_user_assigned_identity" "kubelet" {
  name                = "id-${var.prefix}-kubelet"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  tags                = local.tags
}

# El plano de control conecta balanceadores y nodos a la subred.
resource "azurerm_role_assignment" "control_plane_network" {
  scope                = azurerm_subnet.nodes.id
  role_definition_name = "Network Contributor"
  principal_id         = azurerm_user_assigned_identity.control_plane.principal_id
  principal_type       = "ServicePrincipal"
}

# El plano de control asigna la identidad de los nodos a cada VM.
resource "azurerm_role_assignment" "control_plane_kubelet_operator" {
  scope                = azurerm_user_assigned_identity.kubelet.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.control_plane.principal_id
  principal_type       = "ServicePrincipal"
}

# ---------------------------------------------------------------------------
# Clúster
# ---------------------------------------------------------------------------

resource "azurerm_kubernetes_cluster" "this" {
  # checkov:skip=CKV_AZURE_117: Los discos se cifran en reposo con claves de Microsoft; claves propias exigen un Key Vault y un conjunto de cifrado de discos.
  # checkov:skip=CKV_AZURE_227: El cifrado en el host exige registrar la característica EncryptionAtHost en la suscripción; sin ella el despliegue falla.

  name                = "aks-${var.prefix}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  dns_prefix          = var.private_cluster ? null : "aks-${var.prefix}"
  kubernetes_version  = var.kubernetes_version
  node_resource_group = "rg-${var.prefix}-nodes"
  tags                = local.tags

  # Plan con acuerdo de nivel de servicio para la API de Kubernetes.
  sku_tier = "Standard"

  # La API no se expone a Internet. Para administrar sin VPN: az aks command invoke.
  private_cluster_enabled             = var.private_cluster
  private_cluster_public_fqdn_enabled = false
  dns_prefix_private_cluster          = var.private_cluster ? "aks-${var.prefix}" : null
  run_command_enabled                 = true

  dynamic "api_server_access_profile" {
    for_each = var.private_cluster ? [] : [1]
    content {
      authorized_ip_ranges = var.authorized_ip_ranges
    }
  }

  # Solo identidades de Entra ID: sin certificados de administrador locales.
  local_account_disabled            = true
  role_based_access_control_enabled = true

  azure_active_directory_role_based_access_control {
    azure_rbac_enabled     = true
    admin_group_object_ids = var.admin_group_object_id == null ? [] : [var.admin_group_object_id]
  }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.control_plane.id]
  }

  kubelet_identity {
    client_id                 = azurerm_user_assigned_identity.kubelet.client_id
    object_id                 = azurerm_user_assigned_identity.kubelet.principal_id
    user_assigned_identity_id = azurerm_user_assigned_identity.kubelet.id
  }

  # Las aplicaciones se autentican en Azure con identidades federadas, sin
  # secretos guardados en el clúster.
  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  # Actualizaciones automáticas dentro de las ventanas de mantenimiento.
  automatic_upgrade_channel = "patch"
  node_os_upgrade_channel   = "NodeImage"

  maintenance_window_auto_upgrade {
    frequency   = "Weekly"
    interval    = 1
    day_of_week = "Sunday"
    start_time  = "02:00"
    utc_offset  = "+00:00"
    duration    = 4
  }

  maintenance_window_node_os {
    frequency   = "Weekly"
    interval    = 1
    day_of_week = "Saturday"
    start_time  = "02:00"
    utc_offset  = "+00:00"
    duration    = 4
  }

  # Nodos del sistema: solo los componentes de Kubernetes, uno por zona.
  default_node_pool {
    name                         = "system"
    vm_size                      = var.system_node_vm_size
    vnet_subnet_id               = azurerm_subnet.nodes.id
    zones                        = local.zones
    only_critical_addons_enabled = true
    auto_scaling_enabled         = true
    min_count                    = 3
    max_count                    = 5
    max_pods                     = 110
    os_sku                       = "AzureLinux"
    os_disk_type                 = "Ephemeral"
    os_disk_size_gb              = 64
    temporary_name_for_rotation  = "systemtmp"
    tags                         = local.tags

    upgrade_settings {
      max_surge = "33%"
    }
  }

  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    load_balancer_sku   = "standard"
    outbound_type       = "loadBalancer"
    pod_cidr            = "192.168.0.0/16"
    service_cidr        = "172.16.0.0/16"
    dns_service_ip      = "172.16.0.10"
  }

  oms_agent {
    log_analytics_workspace_id      = azurerm_log_analytics_workspace.this.id
    msi_auth_for_monitoring_enabled = true
  }

  # Directivas de Azure dentro del clúster (por ejemplo, prohibir contenedores privilegiados).
  azure_policy_enabled = true

  # Secretos de Key Vault montados como archivos, rotados automáticamente.
  key_vault_secrets_provider {
    secret_rotation_enabled  = true
    secret_rotation_interval = "2m"
  }

  # Borra imágenes vulnerables o sin usar de los nodos.
  image_cleaner_enabled        = true
  image_cleaner_interval_hours = 48

  workload_autoscaler_profile {
    keda_enabled = true
  }

  # Grupos de nodos definidos aquí, con el escalador automático de clúster;
  # no el aprovisionamiento automático de nodos (Karpenter).
  node_provisioning_profile {
    mode = "Manual"
  }

  depends_on = [
    azurerm_subnet_network_security_group_association.nodes,
    azurerm_role_assignment.control_plane_network,
    azurerm_role_assignment.control_plane_kubelet_operator,
    azurerm_role_assignment.kubelet_acr_pull,
  ]

  lifecycle {
    # El autoescalador cambia el número de nodos; no es una diferencia real.
    ignore_changes = [default_node_pool[0].node_count]
  }
}

# Nodos de aplicaciones, separados de los del sistema.
resource "azurerm_kubernetes_cluster_node_pool" "apps" {
  # checkov:skip=CKV_AZURE_227: El cifrado en el host exige registrar la característica EncryptionAtHost en la suscripción; sin ella el despliegue falla.

  name                        = "apps"
  kubernetes_cluster_id       = azurerm_kubernetes_cluster.this.id
  mode                        = "User"
  vm_size                     = var.user_node_vm_size
  vnet_subnet_id              = azurerm_subnet.nodes.id
  zones                       = local.zones
  auto_scaling_enabled        = true
  min_count                   = var.user_node_min_count
  max_count                   = var.user_node_max_count
  max_pods                    = 110
  os_sku                      = "AzureLinux"
  os_disk_type                = "Ephemeral"
  os_disk_size_gb             = 128
  temporary_name_for_rotation = "appstmp"
  tags                        = local.tags

  upgrade_settings {
    max_surge = "33%"
  }

  lifecycle {
    ignore_changes = [node_count]
  }
}

# ---------------------------------------------------------------------------
# Quién administra el clúster
# ---------------------------------------------------------------------------

# Quien despliega con Terraform administra el clúster: sin cuentas locales,
# no habría otra forma de entrar la primera vez.
resource "azurerm_role_assignment" "deployer_cluster_admin" {
  scope                = azurerm_kubernetes_cluster.this.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_role_assignment" "admin_group_cluster_admin" {
  count = var.admin_group_object_id == null ? 0 : 1

  scope                = azurerm_kubernetes_cluster.this.id
  role_definition_name = "Azure Kubernetes Service RBAC Cluster Admin"
  principal_id         = var.admin_group_object_id
  principal_type       = "Group"
}
