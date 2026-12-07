variable "subscription_id" {
  description = "Suscripción con la que se autentica el proveedor. Si es null se usa ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Prefijo de los grupos de administración. Debe ser único en el directorio."
  type        = string
  default     = "alz"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,15}$", var.prefix))
    error_message = "Usa de 2 a 16 caracteres: minúsculas, números y guiones, empezando por letra."
  }
}

variable "root_display_name" {
  description = "Nombre visible del grupo de administración superior."
  type        = string
  default     = "Laboratorio Azure"
}

variable "parent_management_group_id" {
  description = "Grupo de administración bajo el que se cuelga la jerarquía. Null: el grupo raíz del directorio."
  type        = string
  default     = null
}

variable "allowed_locations" {
  description = "Regiones donde se permite crear recursos. Lo que no sea regional (global) queda siempre permitido."
  type        = list(string)
  default     = ["eastus2", "centralus"]

  validation {
    condition     = length(var.allowed_locations) > 0
    error_message = "Debe permitirse al menos una región."
  }
}

variable "required_tag" {
  description = "Etiqueta obligatoria en todos los grupos de recursos, para saber de quién es cada cosa."
  type        = string
  default     = "owner"
}

variable "subscriptions" {
  description = "Suscripciones a colocar en cada grupo de administración (management, connectivity, identity, corp, online, sandbox)."
  type        = map(list(string))
  default     = {}

  validation {
    condition     = alltrue([for k in keys(var.subscriptions) : contains(["management", "connectivity", "identity", "corp", "online", "sandbox", "decommissioned"], k)])
    error_message = "Grupos válidos: management, connectivity, identity, corp, online, sandbox y decommissioned."
  }
}

variable "access_groups" {
  description = "Object IDs de los grupos de Entra ID del proyecto 6. Los que sean null no reciben permisos."
  type = object({
    platform_admins = optional(string)
    developers      = optional(string)
    readers         = optional(string)
  })
  default = {}
}
