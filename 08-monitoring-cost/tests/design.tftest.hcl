# Pruebas del diseño con un proveedor de Azure simulado.
# No necesitan suscripción y no crean nada.

mock_provider "azurerm" {
  mock_data "azurerm_subscription" {
    defaults = {
      id              = "/subscriptions/00000000-0000-0000-0000-000000000000"
      subscription_id = "00000000-0000-0000-0000-000000000000"
      display_name    = "laboratorio"
    }
  }
}

run "registro_de_actividad_completo" {
  command = plan

  assert {
    condition     = azurerm_monitor_diagnostic_setting.activity_log.target_resource_id == "/subscriptions/00000000-0000-0000-0000-000000000000"
    error_message = "Debe registrarse la actividad de toda la suscripción."
  }

  assert {
    condition = alltrue([
      for c in ["Administrative", "Security", "Policy", "ServiceHealth"] :
      contains([for l in azurerm_monitor_diagnostic_setting.activity_log.enabled_log : l.category], c)
    ])
    error_message = "Deben guardarse al menos los registros administrativos, de seguridad, de directivas y de salud."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.daily_quota_gb == 1 && azurerm_log_analytics_workspace.this.retention_in_days == 30
    error_message = "El área de trabajo debe tener límite diario y retención acotada para controlar el costo."
  }

  assert {
    condition     = azurerm_log_analytics_workspace.this.local_authentication_enabled == false
    error_message = "Solo identidades de Entra ID deben poder enviar y consultar registros."
  }
}

run "alertas_de_seguridad_y_salud" {
  command = plan

  assert {
    condition     = azurerm_monitor_activity_log_alert.role_assignment.criteria[0].operation_name == "Microsoft.Authorization/roleAssignments/write"
    error_message = "Debe avisarse cuando alguien asigna permisos."
  }

  assert {
    condition     = azurerm_monitor_activity_log_alert.resource_group_delete.criteria[0].operation_name == "Microsoft.Resources/subscriptions/resourceGroups/delete"
    error_message = "Debe avisarse cuando se borra un grupo de recursos."
  }

  assert {
    condition     = contains(azurerm_monitor_activity_log_alert.service_health.criteria[0].service_health[0].events, "Incident")
    error_message = "Deben avisarse las incidencias de Azure."
  }

  assert {
    condition     = azurerm_monitor_metric_alert.vm_cpu.criteria[0].threshold == 85 && azurerm_monitor_metric_alert.vm_cpu.window_size == "PT15M"
    error_message = "La alerta de CPU debe saltar al pasar del 85 % durante 15 minutos."
  }
}

run "propietarios_siempre_avisados" {
  command = plan

  assert {
    condition     = azurerm_monitor_action_group.ops.arm_role_receiver[0].role_id == "8e3af657-a8ff-443c-a75c-2fe8c4bcb635"
    error_message = "El rol Propietario debe recibir las alertas aunque no haya correos."
  }

  assert {
    condition     = length(azurerm_monitor_action_group.ops.email_receiver) == 0
    error_message = "Sin correos indicados no debe haber receptores de correo."
  }

  assert {
    condition     = length(azurerm_cost_anomaly_alert.this) == 0
    error_message = "La alerta de anomalías solo admite correos: sin correos no se crea."
  }
}

run "presupuesto_con_avisos_previos" {
  command = plan

  assert {
    condition     = azurerm_consumption_budget_subscription.monthly.amount == 20 && azurerm_consumption_budget_subscription.monthly.time_grain == "Monthly"
    error_message = "Debe haber un presupuesto mensual."
  }

  assert {
    condition = anytrue([
      for n in azurerm_consumption_budget_subscription.monthly.notification :
      n.threshold == 100 && n.threshold_type == "Forecasted"
    ])
    error_message = "Debe avisarse antes de pasarse, con la proyección de fin de mes."
  }

  assert {
    condition = anytrue([
      for n in azurerm_consumption_budget_subscription.monthly.notification :
      n.threshold == 50 && n.threshold_type == "Actual"
    ])
    error_message = "Debe haber un aviso temprano a mitad del presupuesto."
  }
}

run "con_correos" {
  command = plan

  variables {
    alert_emails = ["equipo@example.com"]
  }

  assert {
    condition     = length(azurerm_monitor_action_group.ops.email_receiver) == 1
    error_message = "Cada correo indicado debe recibir las alertas."
  }

  assert {
    condition     = length(azurerm_cost_anomaly_alert.this) == 1
    error_message = "Con correos debe crearse la alerta de anomalías de costo."
  }
}

run "rechaza_correo_invalido" {
  command = plan

  variables {
    alert_emails = ["no-es-un-correo"]
  }

  expect_failures = [
    var.alert_emails,
  ]
}

run "rechaza_fecha_que_no_es_dia_1" {
  command = plan

  variables {
    budget_start_date = "2026-12-15T00:00:00Z"
  }

  expect_failures = [
    var.budget_start_date,
  ]
}
