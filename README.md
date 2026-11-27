# AguaFix-Infra

Infraestructura como código para desplegar la API NestJS de AguaFix y PostgreSQL en AWS con Terraform.

## Alcance previsto

- AWS en `us-east-2`.
- EC2 `t3.micro` con Ubuntu 22.04 amd64.
- API Dockerizada en el puerto público 80 (puerto interno 3000).
- PostgreSQL 15 en red interna, con volumen persistente y sin exposición pública.
- Bucket S3 privado para fotografías.
- Actualización dinámica de No-IP.
- Actualizaciones remotas compatibles con GitHub Actions mediante Docker Compose.

La infraestructura aún no está implementada: esta primera fase prepara documentación, parámetros de ejemplo y exclusiones de archivos sensibles.

## Red y acceso

La instancia se desplegará en la VPC predeterminada de `us-east-2` y en la subred predeterminada de `us-east-2a` si `vpc_id` y `public_subnet_id` son `null`. Esta opción depende de que la cuenta AWS conserve esa VPC y subred. Para una red existente personalizada, define ambos IDs y asegúrate de que la subred sea pública, tenga ruta a un Internet Gateway y asigne una IP pública.

El Security Group permite HTTP por el puerto 80 y limita SSH al CIDR `ssh_allowed_cidr`; no expone los puertos 3000 ni 5432. GitHub Actions no debe ampliar esta regla: queda pendiente definir un acceso acotado, como SSM Session Manager o una regla temporal limitada al ejecutor autorizado.

## Requisitos locales

- Terraform instalado.
- AWS CLI configurada solo cuando se vaya a operar AWS de forma autorizada.
- Una clave SSH pública para la instancia.

## Uso inicial

1. Copia `terraform.tfvars.example` como `terraform.tfvars`.
2. Sustituye los valores ficticios por los de tu entorno. No subas ese archivo.
3. Cuando se incorporen los archivos Terraform en fases posteriores, ejecuta:

   ```bash
   terraform init
   terraform fmt -check
   terraform validate
   terraform plan
   ```

No ejecutes `terraform apply` ni `terraform destroy` sin autorización explícita.

## Seguridad

- SSH se limitará mediante un CIDR configurable.
- El bucket S3 será privado y no permitirá escritura pública.
- Se evaluará el uso de roles IAM con privilegios mínimos antes de usar credenciales estáticas.
- Las imágenes deberán exponerse mediante URLs prefirmadas u otro mecanismo autorizado compatible con la API.
- No se deben versionar estados Terraform, variables privadas, secretos, llaves privadas ni planes.

## Integración de la API

La solución debe ser compatible con `POST /auth/register`, `POST /auth/login`, `POST /reports` y `GET /reports`. El contrato detallado, decisiones y elementos pendientes se encuentran en [AGENTS.md](AGENTS.md).

## Pruebas y entrega

Antes de la entrega se documentarán pruebas de integración entre frontend, API, PostgreSQL y S3, junto con un video de demostración. Tras el examen, se deberá ejecutar y registrar `terraform destroy` únicamente con autorización para evitar costes.

## Pendientes de confirmación

- Imagen `sromero25/aguafix-api:latest`.
- Dominio `aguafix-equipo1.ddns.net`.
- Compatibilidad de la API con roles IAM y URLs prefirmadas de S3.
- Método seguro para secretos y SSH desde GitHub Actions.
