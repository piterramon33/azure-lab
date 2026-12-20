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

run "almacen_replicado_a_otra_region" {
  command = plan

  assert {
    condition     = azurerm_recovery_services_vault.this.storage_mode_type == "GeoRedundant"
    error_message = "Las copias deben replicarse a la región pareja."
  }

  assert {
    condition     = azurerm_recovery_services_vault.this.cross_region_restore_enabled
    error_message = "Debe poder restaurarse en la región secundaria sin esperar a Microsoft."
  }

  assert {
    condition     = azurerm_recovery_services_vault.this.immutability != "Disabled"
    error_message = "Por defecto, los puntos de recuperación deben ser inmutables."
  }

  assert {
    condition     = azurerm_recovery_services_vault.this.public_network_access_enabled == false
    error_message = "El almacén no debe ser accesible desde redes públicas."
  }

  assert {
    condition     = azurerm_recovery_services_vault.this.monitoring[0].alerts_for_all_job_failures_enabled
    error_message = "Una copia fallida debe generar una alerta."
  }

  assert {
    condition     = azurerm_recovery_services_vault.this.identity[0].type == "SystemAssigned"
    error_message = "El almacén debe tener identidad administrada propia."
  }
}

run "politica_de_retencion" {
  command = plan

  assert {
    condition     = azurerm_backup_policy_vm.daily.backup[0].frequency == "Daily" && azurerm_backup_policy_vm.daily.backup[0].time == "23:00"
    error_message = "Debe haber una copia diaria a la hora indicada."
  }

  assert {
    condition     = azurerm_backup_policy_vm.daily.retention_daily[0].count == 14
    error_message = "Las copias diarias deben conservarse 14 días por defecto."
  }

  assert {
    condition     = azurerm_backup_policy_vm.daily.retention_weekly[0].count >= 4 && azurerm_backup_policy_vm.daily.retention_monthly[0].count >= 12
    error_message = "Debe haber al menos un mes de semanales y un año de mensuales."
  }

  assert {
    condition     = azurerm_backup_policy_vm.daily.policy_type == "V2"
    error_message = "La política mejorada (V2) admite VM con inicio seguro."
  }
}

run "la_vm_queda_protegida" {
  command = plan

  assert {
    condition     = azurerm_backup_protected_vm.app.recovery_vault_name == azurerm_recovery_services_vault.this.name
    error_message = "La VM debe estar protegida en el almacén del proyecto."
  }

  assert {
    condition     = azurerm_network_interface.app.ip_configuration[0].public_ip_address_id == null
    error_message = "La VM protegida no debe tener IP pública."
  }
}

run "region_de_recuperacion_preparada" {
  command = plan

  assert {
    condition     = azurerm_resource_group.dr.location == "centralus" && azurerm_resource_group.primary.location == "eastus2"
    error_message = "La recuperación debe estar en una región distinta de la principal."
  }

  assert {
    condition     = azurerm_storage_account.staging.location == azurerm_resource_group.dr.location
    error_message = "La cuenta de paso debe estar en la región de recuperación."
  }

  assert {
    condition     = length(regexall("^st[a-z0-9]{3,8}dr[0-9a-f]{8}$", azurerm_storage_account.staging.name)) == 1 && length(azurerm_storage_account.staging.name) <= 24
    error_message = "El nombre de la cuenta debe ser válido en Azure: minúsculas y números, como máximo 24."
  }

  assert {
    condition     = azurerm_storage_account.staging.network_rules[0].default_action == "Deny" && contains(azurerm_storage_account.staging.network_rules[0].bypass, "AzureServices")
    error_message = "La cuenta de paso debe negar el tráfico salvo el de servicios de Azure de confianza."
  }

  assert {
    condition     = length(setintersection(azurerm_virtual_network.dr.address_space, azurerm_virtual_network.primary.address_space)) == 0
    error_message = "Las redes de las dos regiones no deben solaparse."
  }
}

run "rechaza_la_misma_region" {
  command = plan

  variables {
    secondary_location = "eastus2"
  }

  expect_failures = [
    check.regiones_distintas,
  ]
}

run "rechaza_vm_de_un_nucleo" {
  command = plan

  variables {
    vm_size = "Standard_B1s"
  }

  expect_failures = [
    var.vm_size,
  ]
}

run "acepta_vm_de_dos_nucleos" {
  command = plan

  variables {
    vm_size = "Standard_D2als_v7"
  }

  assert {
    condition     = azurerm_linux_virtual_machine.app.size == "Standard_D2als_v7"
    error_message = "Debe aceptar un tamaño de 2 núcleos."
  }
}

run "rechaza_retencion_demasiado_corta" {
  command = plan

  variables {
    daily_retention_days = 3
  }

  expect_failures = [
    var.daily_retention_days,
  ]
}
