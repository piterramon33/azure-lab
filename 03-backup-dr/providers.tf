terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {
    recovery_service {
      # Al destruir el laboratorio, quita la protección y borra los puntos de
      # recuperación; si no, el almacén no puede eliminarse.
      vm_backup_stop_protection_and_retain_data_on_destroy = false
      purge_protected_items_from_vault_on_destroy          = true
    }
  }

  # Si se deja en null, el proveedor usa la variable de entorno ARM_SUBSCRIPTION_ID.
  subscription_id = var.subscription_id

  resource_provider_registrations = "none"
  resource_providers_to_register  = ["Microsoft.Compute", "Microsoft.Network", "Microsoft.Storage", "Microsoft.RecoveryServices"]
}
