variable "subscription_id" {
  description = "ID de la suscripción de Azure. Si es null se usa ARM_SUBSCRIPTION_ID."
  type        = string
  default     = null
}

variable "prefix" {
  description = "Prefijo para los nombres de los recursos."
  type        = string
  default     = "aks"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{2,9}$", var.prefix))
    error_message = "Usa de 3 a 10 caracteres: minúsculas y números, empezando por letra."
  }
}

variable "location" {
  description = "Región. Debe tener 3 zonas de disponibilidad."
  type        = string
  default     = "eastus2"
}

variable "kubernetes_version" {
  description = "Versión de Kubernetes. Null: la predeterminada de AKS. Las actualizaciones de parche son automáticas."
  type        = string
  default     = null
}

variable "private_cluster" {
  description = "La API de Kubernetes solo es accesible desde la red virtual. Se administra con az aks command invoke."
  type        = bool
  default     = true
}

variable "authorized_ip_ranges" {
  description = "Si el clúster no es privado: rangos que pueden llegar a la API de Kubernetes."
  type        = list(string)
  default     = []

  validation {
    condition     = var.private_cluster || length(var.authorized_ip_ranges) > 0
    error_message = "Un clúster con API pública debe limitarla a rangos concretos."
  }
}

variable "admin_group_object_id" {
  description = "Object ID del grupo de Entra ID que administra el clúster (por ejemplo grp-lab-platform-admins del proyecto 6)."
  type        = string
  default     = null
}

variable "system_node_vm_size" {
  description = "Tamaño de los nodos del sistema. Debe tener disco temporal para el disco efímero del sistema operativo."
  type        = string
  default     = "Standard_D2ds_v5"
}

variable "user_node_vm_size" {
  description = "Tamaño de los nodos de aplicaciones."
  type        = string
  default     = "Standard_D4ds_v5"
}

variable "user_node_min_count" {
  description = "Mínimo de nodos de aplicaciones."
  type        = number
  default     = 3

  validation {
    condition     = var.user_node_min_count >= 1
    error_message = "Debe haber al menos un nodo de aplicaciones."
  }
}

variable "user_node_max_count" {
  description = "Máximo de nodos de aplicaciones al escalar."
  type        = number
  default     = 6

  validation {
    condition     = var.user_node_max_count >= var.user_node_min_count
    error_message = "El máximo no puede ser menor que el mínimo."
  }
}

variable "tags" {
  description = "Etiquetas adicionales."
  type        = map(string)
  default     = {}
}
