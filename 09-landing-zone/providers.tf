terraform {
  required_version = ">= 1.9"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.0"
    }
  }
}

provider "azurerm" {
  features {}

  # Los grupos de administración y las directivas son del directorio, pero el
  # proveedor necesita una suscripción para autenticarse. Si se deja en null,
  # usa la variable de entorno ARM_SUBSCRIPTION_ID.
  subscription_id = var.subscription_id

  resource_provider_registrations = "none"
  resource_providers_to_register  = ["Microsoft.Management", "Microsoft.Authorization", "Microsoft.PolicyInsights"]
}
