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

  # Si se deja en null, el proveedor usa la variable de entorno ARM_SUBSCRIPTION_ID.
  subscription_id = var.subscription_id

  # La cuenta de almacenamiento no admite claves compartidas: Terraform usa
  # Entra ID también para las operaciones sobre los datos.
  storage_use_azuread = true

  resource_provider_registrations = "none"
  resource_providers_to_register  = ["Microsoft.Storage", "Microsoft.Cdn", "Microsoft.Network"]
}
