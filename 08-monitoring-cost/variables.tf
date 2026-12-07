variable "subscription_id" {
  description = "ID de la suscripción de Azure. Si es null se usa ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Prefijo para los nombres de los recursos."
  type        = string
  default     = "mon"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,9}$", var.prefix))
    error_message = "Usa de 3 a 10 caracteres: minúsculas y números, empezando por letra."
  }
}

variable "location" {
  description = "Región del área de trabajo de registros y de las alertas de métricas."
  type        = string
  default     = "eastus2"
}

variable "alert_emails" {
  description = "Correos que reciben las alertas y los avisos de presupuesto. Vacío: solo se avisa a los propietarios de la suscripción."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for e in var.alert_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "Cada valor debe ser una dirección de correo válida."
  }
}

variable "monthly_budget" {
  description = "Presupuesto mensual de la suscripción, en la moneda de facturación."
  type        = number
  default     = 20

  validation {
    condition     = var.monthly_budget > 0
    error_message = "El presupuesto debe ser mayor que cero."
  }
}

variable "budget_start_date" {
  description = "Primer mes del presupuesto (día 1, en UTC). Azure no admite meses pasados al crearlo."
  type        = string
  default     = "2026-12-01T00:00:00Z"

  validation {
    condition     = can(regex("^[0-9]{4}-(0[1-9]|1[0-2])-01T00:00:00Z$", var.budget_start_date))
    error_message = "Debe ser el día 1 de un mes, con el formato 2026-12-01T00:00:00Z."
  }
}

variable "log_retention_days" {
  description = "Días que se conservan los registros. Más días, más costo."
  type        = number
  default     = 30

  validation {
    condition     = var.log_retention_days >= 30 && var.log_retention_days <= 730
    error_message = "Entre 30 y 730 días."
  }
}

variable "log_daily_cap_gb" {
  description = "Límite diario de ingesta de registros, en GB. Frena una factura descontrolada si algo empieza a registrar de más."
  type        = number
  default     = 1

  validation {
    condition     = var.log_daily_cap_gb > 0
    error_message = "Debe haber un límite diario mayor que cero."
  }
}

variable "service_health_regions" {
  description = "Regiones de las que interesan las incidencias de Azure."
  type        = list(string)
  default     = ["East US 2", "Central US", "Global"]
}

variable "tags" {
  description = "Etiquetas adicionales."
  type        = map(string)
  default     = {}
}
