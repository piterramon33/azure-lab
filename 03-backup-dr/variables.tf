variable "subscription_id" {
  description = "ID de la suscripción de Azure. Si es null se usa ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Prefijo para los nombres de los recursos."
  type        = string
  default     = "bkp"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,7}$", var.prefix))
    error_message = "Usa de 3 a 8 caracteres: minúsculas y números, empezando por letra."
  }
}

variable "primary_location" {
  description = "Región donde corre la carga de trabajo y se guardan las copias."
  type        = string
  default     = "eastus2"
}

variable "secondary_location" {
  description = "Región de recuperación. Debe ser la pareja de la principal: es la que recibe la réplica del almacén (East US 2 → Central US)."
  type        = string
  default     = "centralus"
}

variable "vm_size" {
  description = "Tamaño de la VM protegida. Azure Backup solo protege VM de al menos 2 núcleos y 1 GB de RAM."
  type        = string
  default     = "Standard_B2ats_v2"

  validation {
    # Los tamaños de 1 núcleo llevan un 1 justo tras la familia: B1s, B1ms, A1_v2, D1pls_v7...
    condition     = !can(regex("^Standard_[A-Za-z]+1[a-z]*(_|$)", var.vm_size))
    error_message = "Azure Backup no protege VM de 1 núcleo: elige un tamaño de 2 núcleos o más (por ejemplo Standard_B2ats_v2 o Standard_D2als_v7)."
  }
}

variable "admin_username" {
  description = "Usuario administrador de la VM."
  type        = string
  default     = "azureuser"
}

variable "backup_time_utc" {
  description = "Hora diaria de la copia, en UTC (HH:MM)."
  type        = string
  default     = "23:00"

  validation {
    condition     = can(regex("^([01][0-9]|2[0-3]):(00|30)$", var.backup_time_utc))
    error_message = "Formato HH:MM, en punto o y media (por ejemplo 23:00 o 02:30)."
  }
}

variable "daily_retention_days" {
  description = "Días que se conservan las copias diarias."
  type        = number
  default     = 14

  validation {
    condition     = var.daily_retention_days >= 7 && var.daily_retention_days <= 9999
    error_message = "Conserva al menos 7 días de copias diarias."
  }
}

variable "immutability" {
  description = "Inmutabilidad del almacén. Unlocked protege los puntos de recuperación y aún se puede desactivar; Locked es irreversible."
  type        = string
  default     = "Unlocked"

  validation {
    condition     = contains(["Disabled", "Unlocked", "Locked"], var.immutability)
    error_message = "Valores admitidos: Disabled, Unlocked o Locked."
  }
}

variable "tags" {
  description = "Etiquetas adicionales."
  type        = map(string)
  default     = {}
}
