variable "subscription_id" {
  description = "ID de la suscripción de Azure. Si es null se usa ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Prefijo para los nombres de los recursos."
  type        = string
  default     = "net"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,7}$", var.prefix))
    error_message = "Usa de 3 a 8 caracteres: minúsculas y números, empezando por letra."
  }
}

variable "hub_location" {
  description = "Región del hub y de los spokes."
  type        = string
  default     = "eastus2"
}

variable "onprem_location" {
  description = "Región donde se simula el centro de datos local."
  type        = string
  default     = "centralus"
}

variable "hub_cidr" {
  description = "Rango de direcciones del hub."
  type        = string
  default     = "10.100.0.0/16"

  validation {
    condition     = can(cidrhost(var.hub_cidr, 0)) && tonumber(split("/", var.hub_cidr)[1]) <= 22
    error_message = "Debe ser un rango CIDR válido de /22 o mayor, para que quepan las subredes del hub."
  }
}

variable "spokes" {
  description = "Spokes: nombre y rango de direcciones de cada uno."
  type        = map(string)
  default = {
    app  = "10.101.0.0/16"
    data = "10.102.0.0/16"
  }

  validation {
    condition     = alltrue([for cidr in values(var.spokes) : can(cidrhost(cidr, 0))])
    error_message = "Cada spoke debe tener un rango CIDR válido."
  }

  validation {
    condition     = length(distinct(values(var.spokes))) == length(var.spokes)
    error_message = "Dos spokes no pueden compartir rango."
  }

  validation {
    condition     = contains(keys(var.spokes), "app") && contains(keys(var.spokes), "data")
    error_message = "Deben existir los spokes app y data: las reglas del firewall los nombran."
  }
}

variable "onprem_cidr" {
  description = "Rango de direcciones del centro de datos local simulado."
  type        = string
  default     = "192.168.0.0/16"
}

variable "vpn_shared_key" {
  description = "Clave compartida del túnel IPsec. No se guarda en el repositorio: se pasa al desplegar (TF_VAR_vpn_shared_key)."
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.vpn_shared_key) >= 32
    error_message = "La clave compartida debe tener al menos 32 caracteres."
  }
}

variable "enable_firewall" {
  description = "Crea Azure Firewall en el hub y obliga a todo el tráfico de los spokes a pasar por él. Es la pieza más cara."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Etiquetas adicionales."
  type        = map(string)
  default     = {}
}
