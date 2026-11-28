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
  description = "Bloque CIDR autorizado para SSH en el Security Group."
  type        = string

  validation {
    condition     = can(cidrnetmask(var.ssh_allowed_cidr))
    error_message = "ssh_allowed_cidr debe ser un bloque CIDR válido."
  }
}

variable "vpc_id" {
  description = "ID de una VPC existente. Si es null, se utilizará la VPC predeterminada de la región."
  type        = string
  default     = null

  validation {
    condition     = var.vpc_id == null || can(regex("^vpc-[0-9a-f]+$", var.vpc_id))
    error_message = "vpc_id debe ser null o un ID de VPC válido."
  }
}

variable "public_subnet_id" {
  description = "ID de una subred pública existente. Si es null, se utilizará la subred predeterminada de availability_zone."
  type        = string
  default     = null

  validation {
    condition     = var.public_subnet_id == null || can(regex("^subnet-[0-9a-f]+$", var.public_subnet_id))
    error_message = "public_subnet_id debe ser null o un ID de subred válido."
  }
}

variable "availability_zone" {
  description = "Zona de disponibilidad usada para descubrir la subred predeterminada cuando no se proporciona public_subnet_id."
  type        = string
  default     = "us-east-2a"

  validation {
    condition     = can(regex("^us-east-2[a-z]$", var.availability_zone))
    error_message = "availability_zone debe pertenecer a us-east-2."
  }
}

variable "key_pair_name" {
  description = "Nombre del Key Pair de AWS que se creará a partir de ssh_public_key."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9._-]{1,255}$", var.key_pair_name))
    error_message = "key_pair_name contiene caracteres no permitidos."
  }
}

variable "root_volume_size" {
  description = "Tamaño en GiB del volumen raíz gp3 cifrado de la instancia."
  type        = number
  default     = 20

  validation {
    condition     = var.root_volume_size >= 8
    error_message = "root_volume_size debe ser de al menos 8 GiB."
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
  description = "Nombre globalmente único del bucket S3 para fotografías de prueba; debe cumplir las reglas de nombres de S3."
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

variable "api_healthcheck_url" {
  description = "URL HTTP local que el wrapper usa para verificar la API tras un despliegue. Debe confirmarse con la API."
  type        = string
  default     = "http://127.0.0.1:80/"

  validation {
    condition     = can(regex("^http://127\\.0\\.0\\.1:80(/.*)?$", var.api_healthcheck_url))
    error_message = "api_healthcheck_url debe usar http://127.0.0.1:80/."
  }
}

variable "deploy_ssh_public_key" {
  description = "Clave pública exclusiva del usuario aguafix-deploy para CI/CD; no usar la clave administrativa de ubuntu."
  type        = string

  validation {
    condition     = can(regex("^ssh-(ed25519|rsa|ecdsa) ", var.deploy_ssh_public_key))
    error_message = "deploy_ssh_public_key debe tener un formato de clave pública SSH compatible."
  }
}

variable "postgres_image" {
  description = "Imagen Docker de PostgreSQL usada por el despliegue."
  type        = string
  default     = "postgres:15-alpine"

  validation {
    condition     = var.postgres_image == "postgres:15-alpine"
    error_message = "postgres_image debe ser postgres:15-alpine."
  }
}

# Variables heredadas para aceptar tfvars privados existentes. Ningún recurso
# Terraform las consume: los secretos operativos se entregan en runtime.env o
# noip.env. No añadir valores reales a terraform.tfvars.example.
variable "db_password" {
  description = "Compatibilidad heredada; la contraseña real se gestiona en /etc/aguafix/runtime.env."
  type        = string
  sensitive   = true
  default     = null
}

variable "mailer_service" {
  description = "Compatibilidad heredada; el servicio real se gestiona en /etc/aguafix/runtime.env."
  type        = string
  default     = null
}

variable "mailer_email" {
  description = "Compatibilidad heredada; el correo real se gestiona en /etc/aguafix/runtime.env."
  type        = string
  default     = null
}

variable "mailer_secret_key" {
  description = "Compatibilidad heredada; el secreto real se gestiona en /etc/aguafix/runtime.env."
  type        = string
  sensitive   = true
  default     = null
}

variable "maintenance_email" {
  description = "Compatibilidad heredada; el correo real se gestiona en /etc/aguafix/runtime.env."
  type        = string
  default     = null
}

variable "noip_username" {
  description = "Compatibilidad heredada; el usuario real se gestiona en /etc/aguafix/noip.env."
  type        = string
  sensitive   = true
  default     = null
}

variable "noip_password" {
  description = "Compatibilidad heredada; la contraseña real se gestiona en /etc/aguafix/noip.env."
  type        = string
  sensitive   = true
  default     = null
}

variable "aws_access_key_id" {
  description = "Compatibilidad heredada; una credencial temporal de API se gestiona en /etc/aguafix/runtime.env."
  type        = string
  sensitive   = true
  default     = null
}

variable "aws_secret_access_key" {
  description = "Compatibilidad heredada; el secreto temporal de API se gestiona en /etc/aguafix/runtime.env."
  type        = string
  sensitive   = true
  default     = null
}
