variable "subscription_id" {
  description = "ID de la suscripción de Azure. Si es null se usa ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Prefijo para los nombres de los recursos."
  type        = string
  default     = "site"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,9}$", var.prefix))
    error_message = "Usa de 3 a 10 caracteres: minúsculas y números, empezando por letra."
  }
}

variable "location" {
  description = "Región de la cuenta de almacenamiento. Front Door es global."
  type        = string
  default     = "eastus2"
}

variable "rate_limit_per_minute" {
  description = "Peticiones por minuto que acepta el firewall desde una misma IP."
  type        = number
  default     = 300

  validation {
    condition     = var.rate_limit_per_minute >= 10
    error_message = "Un límite menor de 10 por minuto bloquearía la navegación normal."
  }
}

variable "deployer_principal_id" {
  description = "Object ID de la identidad que publica el sitio desde GitHub Actions (la del proyecto 6). Si es null no se le asignan permisos."
  type        = string
  default     = null
}

variable "tags" {
  description = "Etiquetas adicionales."
  type        = map(string)
  default     = {}
}
