# AguaFix-Infra

Infraestructura como código para desplegar la API NestJS de AguaFix y PostgreSQL en AWS con Terraform.

## Alcance previsto

- AWS en `us-east-2`.
- EC2 `t3.micro` con Ubuntu 22.04 amd64.
- API Dockerizada en el puerto público 80 (puerto interno 3000).
- PostgreSQL 15 en red interna, con volumen persistente y sin exposición pública.
- Bucket S3 con lectura pública limitada a fotografías ficticias de demostración.
- Actualización dinámica de No-IP.
- Actualizaciones remotas compatibles con GitHub Actions mediante Docker Compose.

La configuración Terraform declara los recursos de red, EC2, S3 e IAM, pero no los provisiona hasta que se autorice explícitamente `terraform apply`.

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
- El bucket S3 bloquea ACL públicas y solo permite lectura pública de objetos de demostración mediante su política.
- Se evaluará el uso de roles IAM con privilegios mínimos antes de usar credenciales estáticas.
- Las imágenes deberán exponerse mediante URLs prefirmadas u otro mecanismo autorizado compatible con la API.
- No se deben versionar estados Terraform, variables privadas, secretos, llaves privadas ni planes.

## Fotografías y acceso S3

El bucket de fotografías usa cifrado SSE-S3 (`AES256`), propiedad `BucketOwnerEnforced` y no tiene borrado forzado. Una política permite exclusivamente `s3:GetObject` público sobre sus objetos de demostración; no permite escritura, borrado ni listado público. El bloqueo de ACL públicas se conserva, mientras que las opciones necesarias para que la política de lectura pública funcione se desactivan.

La instancia EC2 recibe un rol IAM con permisos únicamente para cargar (`s3:PutObject`) y leer (`s3:GetObject`) objetos del bucket. No se crean usuarios ni access keys IAM. Esta configuración mantiene la compatibilidad de `photoUrl` con el frontend existente sin URLs prefirmadas. Solo se usarán fotografías ficticias o de prueba, sin datos personales.

El bloqueo de acceso público configurado a nivel de cuenta AWS puede impedir esta política aunque el bucket la permita. Antes de la demostración, comprueba esa configuración con el responsable de la cuenta; no la modifiques sin autorización.

## Despliegue automatizado

`user_data.sh.tftpl` instala Docker y Docker Compose en Ubuntu 22.04, crea `/home/ubuntu/aguafix` y deja un `compose.yaml` con API y PostgreSQL. Solo publica `80:3000`; PostgreSQL usa un volumen persistente, healthcheck y una red interna sin puertos publicados. Docker queda habilitado al arranque.

El arranque requiere que un operador aprovisiona de forma segura `/etc/aguafix/runtime.env` (propietario `root`, permisos `0600`) con los secretos de base de datos y correo. Terraform no guarda esos valores ni los incluye en `user_data`. Hasta confirmar soporte de IAM en la API, las credenciales AWS estáticas siguen siendo una alternativa compatible pendiente; si se usan, deben obtenerse fuera de Terraform y almacenarse únicamente en ese archivo protegido. El rol IAM de EC2 ya está disponible para una futura integración compatible.

El script deja `aguafix-deploy` para ejecutar `docker compose pull` y `docker compose up -d` desde `/home/ubuntu/aguafix`; GitHub Actions debe invocarlo solo después de garantizar que el archivo de secretos existe, sin ampliar SSH. Las migraciones TypeORM no se ejecutan automáticamente: primero debe verificarse el comando exacto y su idempotencia en la imagen de la API.

No-IP se actualiza cada cinco minutos mediante el endpoint oficial de actualización dinámica y credenciales en `/etc/aguafix/noip.env` con permisos `0600`. El timer no revela secretos en sus logs y espera el aprovisionamiento seguro de ese archivo.

## Integración de la API

La solución debe ser compatible con `POST /auth/register`, `POST /auth/login`, `POST /reports` y `GET /reports`. El contrato detallado, decisiones y elementos pendientes se encuentran en [AGENTS.md](AGENTS.md).

## Pruebas y entrega

Antes de la entrega se documentarán pruebas de integración entre frontend, API, PostgreSQL y S3, junto con un video de demostración. Tras el examen, se deberá ejecutar y registrar `terraform destroy` únicamente con autorización para evitar costes.

## Pendientes de confirmación

- Imagen `sromero25/aguafix-api:latest`.
- Dominio `aguafix-equipo1.ddns.net`.
- Compatibilidad de la API con roles IAM y URLs prefirmadas de S3.
- Método seguro para secretos y SSH desde GitHub Actions.
