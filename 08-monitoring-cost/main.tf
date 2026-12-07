data "azurerm_subscription" "current" {}

locals {
  tags = merge({
    project = "08-monitoring-cost"
    managed = "terraform"
  }, var.tags)

  # Registro de actividad de la suscripción: quién cambió qué, cuándo, y los
  # avisos de Azure. Se guarda todo en el área de trabajo.
  activity_log_categories = [
    "Administrative",
    "Security",
    "ServiceHealth",
    "Alert",
    "Recommendation",
    "Policy",
    "Autoscale",
    "ResourceHealth",
  ]
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${var.prefix}"
  location = var.location
  tags     = local.tags
}

# ---------------------------------------------------------------------------
# Registros centralizados
# ---------------------------------------------------------------------------

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.prefix}"
  location            = azurerm_resource_group.this.location
  resource_group_name = azurerm_resource_group.this.name
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  daily_quota_gb      = var.log_daily_cap_gb
  tags                = local.tags

  # Solo identidades de Entra ID pueden enviar y consultar datos.
  local_authentication_enabled = false
}

resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "activity-to-${azurerm_log_analytics_workspace.this.name}"
  target_resource_id         = data.azurerm_subscription.current.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  dynamic "enabled_log" {
    for_each = local.activity_log_categories
    content {
      category = enabled_log.value
    }
  }
}

# ---------------------------------------------------------------------------
# A quién avisar
# ---------------------------------------------------------------------------

resource "azurerm_monitor_action_group" "ops" {
  name                = "ag-${var.prefix}-ops"
  resource_group_name = azurerm_resource_group.this.name
  short_name          = "ops"
  tags                = local.tags

  # Los propietarios de la suscripción siempre reciben el aviso.
  arm_role_receiver {
    name                    = "propietarios"
    role_id                 = "8e3af657-a8ff-443c-a75c-2fe8c4bcb635"
    use_common_alert_schema = true
  }

  dynamic "email_receiver" {
    for_each = var.alert_emails
    content {
      name                    = "correo-${email_receiver.key}"
      email_address           = email_receiver.value
      use_common_alert_schema = true
    }
  }
}

# ---------------------------------------------------------------------------
# Alertas de salud y de seguridad
# ---------------------------------------------------------------------------

# Incidencias, mantenimientos y avisos de seguridad de Azure en las regiones
# que se usan.
resource "azurerm_monitor_activity_log_alert" "service_health" {
  name                = "ala-${var.prefix}-service-health"
  resource_group_name = azurerm_resource_group.this.name
  location            = "global"
  scopes              = [data.azurerm_subscription.current.id]
  description         = "Incidencias de Azure que afectan a las regiones usadas."
  tags                = local.tags

  criteria {
    category = "ServiceHealth"

    service_health {
      events    = ["Incident", "Maintenance", "Security"]
      locations = var.service_health_regions
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }
}

# Un recurso concreto deja de estar disponible.
resource "azurerm_monitor_activity_log_alert" "resource_health" {
  name                = "ala-${var.prefix}-resource-health"
  resource_group_name = azurerm_resource_group.this.name
  location            = "global"
  scopes              = [data.azurerm_subscription.current.id]
  description         = "Un recurso pasa a degradado o no disponible."
  tags                = local.tags

  criteria {
    category = "ResourceHealth"

    resource_health {
      current = ["Degraded", "Unavailable"]
    }
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }
}

# Alguien da permisos sobre la suscripción: lo primero que hace un intruso.
resource "azurerm_monitor_activity_log_alert" "role_assignment" {
  name                = "ala-${var.prefix}-role-assignment"
  resource_group_name = azurerm_resource_group.this.name
  location            = "global"
  scopes              = [data.azurerm_subscription.current.id]
  description         = "Se ha creado una asignación de rol."
  tags                = local.tags

  criteria {
    category       = "Administrative"
    operation_name = "Microsoft.Authorization/roleAssignments/write"
    status         = "Succeeded"
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }
}

# Se borra un grupo de recursos entero.
resource "azurerm_monitor_activity_log_alert" "resource_group_delete" {
  name                = "ala-${var.prefix}-rg-delete"
  resource_group_name = azurerm_resource_group.this.name
  location            = "global"
  scopes              = [data.azurerm_subscription.current.id]
  description         = "Se ha eliminado un grupo de recursos."
  tags                = local.tags

  criteria {
    category       = "Administrative"
    operation_name = "Microsoft.Resources/subscriptions/resourceGroups/delete"
    status         = "Succeeded"
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }
}

# Cualquier VM de la suscripción con la CPU saturada durante 15 minutos.
resource "azurerm_monitor_metric_alert" "vm_cpu" {
  name                     = "ma-${var.prefix}-vm-cpu"
  resource_group_name      = azurerm_resource_group.this.name
  scopes                   = [data.azurerm_subscription.current.id]
  description              = "CPU de una VM por encima del 85 % durante 15 minutos."
  severity                 = 2
  frequency                = "PT5M"
  window_size              = "PT15M"
  target_resource_type     = "Microsoft.Compute/virtualMachines"
  target_resource_location = var.location
  tags                     = local.tags

  criteria {
    metric_namespace = "Microsoft.Compute/virtualMachines"
    metric_name      = "Percentage CPU"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 85
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }
}

# ---------------------------------------------------------------------------
# Control de costos
# ---------------------------------------------------------------------------

resource "azurerm_consumption_budget_subscription" "monthly" {
  name            = "budget-${var.prefix}-monthly"
  subscription_id = data.azurerm_subscription.current.id
  amount          = var.monthly_budget
  time_grain      = "Monthly"

  time_period {
    start_date = var.budget_start_date
  }

  # Aviso temprano con el gasto real.
  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_groups = [azurerm_monitor_action_group.ops.id]
    contact_emails = var.alert_emails
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Actual"
    contact_groups = [azurerm_monitor_action_group.ops.id]
    contact_emails = var.alert_emails
  }

  # Avisa antes de pasarse: Azure proyecta el gasto a fin de mes.
  notification {
    enabled        = true
    threshold      = 100
    operator       = "GreaterThanOrEqualTo"
    threshold_type = "Forecasted"
    contact_groups = [azurerm_monitor_action_group.ops.id]
    contact_emails = var.alert_emails
  }

  lifecycle {
    # Azure ajusta la fecha de inicio por su cuenta; no es un cambio real.
    ignore_changes = [time_period]
  }
}

# Gastos fuera de lo habitual detectados por Azure, aunque no se haya llegado
# al presupuesto. Solo admite correos, así que exige al menos uno.
resource "azurerm_cost_anomaly_alert" "this" {
  count = length(var.alert_emails) > 0 ? 1 : 0

  name            = "anomaly-${var.prefix}"
  display_name    = "Anomalías de costo"
  subscription_id = data.azurerm_subscription.current.id
  email_subject   = "Azure detectó un gasto fuera de lo habitual"
  email_addresses = var.alert_emails
}
