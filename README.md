# AguaFix-Infra

Infraestructura como código para la API NestJS de AguaFix y PostgreSQL en AWS mediante Terraform.

## Estado y configuración confirmada

La infraestructura está desplegada en `us-east-2`.

- EC2: `3.144.255.207` (IP pública actual; puede cambiar sin Elastic IP).
- No-IP: `http://aguafix-eq1.ddns.net`.
- API: `sromero25/aguafix-api:latest`.
- PostgreSQL: `postgres:15-alpine`, base `aguafix_db`.
- S3: `aguafix-fotos-us-east-2-eq1-2026`.
- Secretos de ejecución: `/etc/aguafix/runtime.env` y `/etc/aguafix/noip.env`.

Se confirmaron `terraform fmt -check`, `terraform validate`, `terraform state list` y outputs. Las pruebas de API, migraciones y GitHub Actions siguen pendientes.

## Arquitectura

- EC2 `t3.micro`, Ubuntu 22.04, volumen raíz `gp3` cifrado e IMDSv2 obligatorio.
- HTTP público en `80`; SSH en `22` solo desde `ssh_allowed_cidr`. Los puertos `3000` y `5432` no se publican.
- Docker Compose publica API en `80:3000`; PostgreSQL usa la red interna `database`.
- PostgreSQL usa `postgres_data`, healthcheck y reinicio `unless-stopped`.
- S3 usa SSE-S3, `BucketOwnerEnforced` y `force_destroy = false`.
- El rol de EC2 permite lectura y carga de objetos S3; no hay usuarios IAM ni access keys creadas por Terraform.

## Fotografías S3

Para la demostración académica, S3 permite únicamente lectura pública (`s3:GetObject`) de fotografías ficticias o de prueba. No permite escritura, eliminación ni listado públicos. No se usan URLs prefirmadas en esta etapa y no se deben cargar datos personales.

El bloqueo de acceso público a nivel de cuenta AWS puede impedir esta política. Verificarlo antes de la demostración, sin modificarlo sin autorización.

## Requisitos y configuración Terraform

- Terraform compatible con `providers.tf`.
- AWS CLI solo para operaciones autorizadas.
- Una clave SSH pública; la clave privada de despliegue queda fuera del repositorio.

1. Copia `terraform.tfvars.example` como `terraform.tfvars`.
2. Completa solo valores de infraestructura no secretos, como CIDR SSH, clave pública y red existente si aplica.
3. Ejecuta `terraform init`, `terraform fmt -check`, `terraform validate` y `terraform plan` antes de cualquier cambio autorizado.

`terraform.tfvars`, estados, planes, claves y `.terraform` están ignorados; `.terraform.lock.hcl` se versiona. No ejecutar `apply` ni `destroy` sin autorización expresa.

## Despliegue, Docker Compose y secretos

`user_data.sh.tftpl` instala Docker y Docker Compose, habilita Docker al arranque y crea `/home/ubuntu/aguafix/compose.yaml`. El servicio `aguafix-deploy` ejecuta desde ese directorio:

```bash
docker compose --env-file /etc/aguafix/runtime.env pull
docker compose --env-file /etc/aguafix/runtime.env up -d
```

Antes de ejecutarlo, un operador debe crear manualmente los archivos de secretos sin copiarlos al repositorio, Terraform ni GitHub Actions. Los siguientes comandos fallan si el archivo ya existe y, por tanto, no lo sobrescriben:

```bash
sudo test ! -e /etc/aguafix/runtime.env
sudo install -o root -g root -m 0600 /dev/null /etc/aguafix/runtime.env
sudoedit /etc/aguafix/runtime.env

sudo test ! -e /etc/aguafix/noip.env
sudo install -o root -g root -m 0600 /dev/null /etc/aguafix/noip.env
sudoedit /etc/aguafix/noip.env
```

`runtime.env` contiene variables de base de datos, correo y, solo mientras la API no soporte IAM, credenciales AWS requeridas por la API. `noip.env` contiene usuario, contraseña y hostname de No-IP. No registrar ni mostrar sus valores. El rol IAM ya está asociado a EC2; retirar credenciales estáticas depende de la validación de la API.

No-IP usa su endpoint oficial mediante `aguafix-noip.timer`. GitHub Actions debe tener acceso restringido y ejecutar Compose solo cuando los secretos ya existan; no debe ampliar el Security Group. Las migraciones TypeORM no se ejecutan automáticamente hasta confirmar comando e idempotencia.

Las operaciones Compose que leen `/etc/aguafix/runtime.env` requieren permisos autorizados. Usar el servicio o script de despliegue autorizado; no copiar el archivo ni ampliar sus permisos para facilitar ejecuciones manuales. Las variables sensibles heredadas existen solo para compatibilidad con tfvars privados anteriores y no deben recibir credenciales reales en `terraform.tfvars`.

## Persistencia, respaldo y restauración PostgreSQL

El volumen `postgres_data` conserva datos al recrear contenedores, pero **no reemplaza un respaldo** y se perdería al destruir la instancia.

1. Antes de una operación riesgosa, crear un volcado con `pg_dump` dentro del contenedor `db`.
2. Copiar el respaldo fuera de EC2 y verificar que no esté vacío.
3. Para restaurar, detener temporalmente la API, ejecutar `psql` dentro de `db` contra `aguafix_db` usando el volcado verificado y reiniciar la API.
4. Probar los endpoints afectados antes de considerar terminada la restauración.

Estas acciones deben ejecutarse solo por un operador autorizado, sin exponer la contraseña ni versionar respaldos.

## Pruebas iniciales exitosas

Se verificaron inicialmente el registro, la creación de reportes, la consulta de reportes y la carga de una imagen de prueba a S3. Estas evidencias deben conservarse sin exponer datos personales ni secretos.

## Pruebas finales pendientes

- Healthcheck, reinicio de contenedores y conservación de datos.
- Actualización No-IP y acceso por dominio.
- Lectura pública de una fotografía ficticia mediante `photoUrl` desde el frontend.
- Flujo restringido de GitHub Actions, migraciones TypeORM e IAM cuando el compañero de API termine sus cambios.
- Correo de notificación recibido durante el flujo completo.

## Video de entrega

Mostrar sin secretos y en este orden:

1. `terraform apply` autorizado y outputs.
2. Cambio en la API, commit y push.
3. GitHub Actions exitoso.
4. Imagen actualizada en Docker Hub.
5. Cambio visible en la API mediante No-IP.
6. Frontend: registro/login, creación y listado de reportes con imagen.
7. Objeto en S3 y correo recibido.
8. `terraform destroy` autorizado después del examen.

Explicar SSH restringido, ausencia de puertos 3000/5432 públicos y lectura S3 limitada a datos ficticios.

## Destrucción controlada posterior al examen

No ejecutar durante el examen ni sin autorización.

1. Obtener autorización y realizar/verificar un respaldo PostgreSQL fuera de EC2.
2. Documentar evidencias requeridas para la entrega.
3. Obtener autorización adicional para vaciar el bucket y eliminar únicamente objetos de prueba; el bucket no usa borrado forzado.
4. Confirmar que el bucket está vacío y ejecutar/revisar `terraform plan -destroy`.
5. Con autorización explícita, ejecutar `terraform destroy`.
6. Confirmar que no quedan recursos facturables y registrar la operación.
