variable "aws_region" {
  description = "Región de AWS donde se desplegará la infraestructura."
  type        = string
  default     = "us-east-2"

  validation {
    condition     = var.aws_region == "us-east-2"
    error_message = "La región debe ser us-east-2 para este proyecto."
  }
}

variable "project_name" {
  description = "Nombre utilizado para identificar los recursos del proyecto."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "project_name solo puede contener letras minúsculas, números y guiones."
  }
}

variable "environment" {
  description = "Entorno de despliegue, por ejemplo dev, test o prod."
  type        = string

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment debe ser dev, test o prod."
  }
}

variable "ec2_instance_type" {
  description = "Tipo de instancia EC2 previsto para la API."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = var.ec2_instance_type == "t3.micro"
    error_message = "El tipo de instancia debe ser t3.micro."
  }
}

variable "ssh_allowed_cidr" {
  description = "Bloque CIDR autorizado para SSH; se aplicará al Security Group en una fase posterior."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.ssh_allowed_cidr))
    error_message = "ssh_allowed_cidr debe ser un bloque CIDR válido."
  }
}

variable "ssh_public_key" {
  description = "Clave pública SSH que se registrará en AWS; no incluir una clave privada."
  type        = string

  validation {
    condition     = can(regex("^ssh-(ed25519|rsa|ecdsa) ", var.ssh_public_key))
    error_message = "ssh_public_key debe tener un formato de clave pública SSH compatible."
  }
}

variable "noip_hostname" {
  description = "Hostname No-IP previsto para acceder a la API."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]*[a-z0-9]$", var.noip_hostname))
    error_message = "noip_hostname debe ser un hostname válido en minúsculas."
  }
}

variable "s3_bucket_name" {
  description = "Nombre globalmente único del bucket S3 privado para fotografías."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.s3_bucket_name))
    error_message = "s3_bucket_name debe tener entre 3 y 63 caracteres en minúsculas, números, puntos o guiones."
  }
}

variable "api_image" {
  description = "Imagen Docker de la API; debe confirmarse antes del despliegue."
  type        = string

  validation {
    condition     = length(trimspace(var.api_image)) > 0
    error_message = "api_image no puede estar vacía."
  }
}

variable "db_password" {
  description = "Contraseña de PostgreSQL; gestionar fuera del repositorio."
  type        = string
  sensitive   = true
}

variable "mailer_service" {
  description = "Servicio de correo usado por la API."
  type        = string
}

variable "mailer_email" {
  description = "Cuenta de correo usada por la API."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.mailer_email))
    error_message = "mailer_email debe ser una dirección de correo válida."
  }
}

variable "mailer_secret_key" {
  description = "Secreto o contraseña del servicio de correo; gestionar fuera del repositorio."
  type        = string
  sensitive   = true
}

variable "maintenance_email" {
  description = "Correo de notificaciones de mantenimiento."
  type        = string

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.maintenance_email))
    error_message = "maintenance_email debe ser una dirección de correo válida."
  }
}

variable "noip_username" {
  description = "Usuario de No-IP; gestionar fuera del repositorio."
  type        = string
  sensitive   = true
}

variable "noip_password" {
  description = "Contraseña de No-IP; gestionar fuera del repositorio."
  type        = string
  sensitive   = true
}

variable "aws_access_key_id" {
  description = "Credencial estática temporal de AWS para la API; dejar vacía cuando se confirme IAM."
  type        = string
  sensitive   = true
}

variable "aws_secret_access_key" {
  description = "Secreto temporal de AWS para la API; dejar vacío cuando se confirme IAM."
  type        = string
  sensitive   = true
}
