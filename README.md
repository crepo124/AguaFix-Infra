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

`user_data.sh.tftpl` instala Docker y Docker Compose, habilita Docker al arranque y crea `/opt/aguafix/compose.yaml` root-owned. La ruta `/home/ubuntu/aguafix` solo corresponde a la instalación anterior y se usa como origen durante la migración existente.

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

No-IP usa su endpoint oficial mediante `aguafix-noip.timer`. GitHub Actions debe tener acceso restringido y ejecutar Compose solo cuando los secretos ya existan; no debe ampliar el Security Group. Las migraciones TypeORM se ejecutan en el inicio de la imagen API; validar su compatibilidad antes de un rollback.

Las operaciones Compose que leen `/etc/aguafix/runtime.env` requieren permisos autorizados. Usar el servicio o script de despliegue autorizado; no copiar el archivo ni ampliar sus permisos para facilitar ejecuciones manuales. Las variables sensibles heredadas existen solo para compatibilidad con tfvars privados anteriores y no deben recibir credenciales reales en `terraform.tfvars`.

## Despliegue inmutable y CI/CD

Las instancias nuevas usan `/opt/aguafix/compose.yaml`, propiedad de `root:root`. El proyecto Compose se llama explícitamente `aguafix`, por lo que conserva el volumen efectivo `aguafix_postgres_data` y la red existente al mover la configuración desde la ruta histórica.

La imagen inicial configurable sigue siendo `sromero25/aguafix-api:latest`. Cada actualización CI/CD debe usar exclusivamente un digest inmutable y ejecutar exactamente:

```bash
sudo -n /usr/local/sbin/aguafix-deploy sromero25/aguafix-api@sha256:<digest-de-64-hexadecimales-minusculas>
```

El wrapper root-owned rechaza cualquier otra forma de argumento, bloquea despliegues simultáneos, ejecuta solamente `docker compose pull api` y `docker compose up -d --no-deps api`, verifica la URL local configurada y conserva el digest anterior si falla. El digest confirmado se guarda atómicamente en `/etc/aguafix/deployed-image.env`; el servicio de inicio lo reutiliza tras reiniciar EC2. Un rollback se realiza desplegando de nuevo el digest anterior conocido. Las migraciones automáticas pueden impedir un rollback compatible si modificaron el esquema de forma no reversible; respaldar PostgreSQL antes de actualizaciones de riesgo.

`aguafix-deploy` es un usuario exclusivo de CI/CD: no pertenece al grupo `docker`, no tiene sudo general y su clave pública es independiente de la clave administrativa. Su sudoers permite solo el wrapper. El usuario `ubuntu` conserva administración mediante sudo; por ello no se debe presentar la restricción del usuario CI/CD como protección frente a un administrador comprometido.

GitHub Actions debe conectarse como `aguafix-deploy`, usar su clave exclusiva y enviar únicamente el contrato anterior. El acceso SSH debe limitarse a un runner con CIDR de salida fijo o sustituirse por GitHub OIDC + SSM. Los runners hospedados por GitHub no proporcionan un CIDR fijo adecuado para abrir SSH de forma permanente.

El rol IAM de EC2 se mantiene disponible para la API. IMDSv2 es obligatorio y el hop limit se configura en `2` para permitir solicitudes desde Docker. La API debe usar el proveedor de credenciales por defecto cuando se retiren las credenciales estáticas de `runtime.env`.

## Actualización de la instancia existente

No se debe confiar en una modificación de `user_data` para actualizar la EC2 existente: AWS no reejecuta esa plantilla automáticamente y su actualización puede requerir detener la instancia. Antes de migrar, realizar un respaldo PostgreSQL, conservar el acceso SSH administrativo de `ubuntu`, disponer de la clave pública exclusiva de `aguafix-deploy` y comprobar que la API histórica responde `GET /reports` en la instancia.

El instalador versionado `scripts/upgrade-existing-instance.sh --deploy-key-file <clave-publica>` usa la biblioteca revisable `scripts/secure-deployment-common.sh`, respalda Compose y la unidad heredada en `/var/backups/aguafix`, identifica el contenedor API por etiquetas Compose (con compatibilidad para sus nombres antiguos), conserva su digest exacto y reemplaza controladamente la unidad heredada `aguafix-deploy.service`. No sobrescribe `runtime.env` ni `noip.env`, no ejecuta Compose, no elimina contenedores/volúmenes/redes y conserva No-IP. Debe ejecutarse manualmente por un administrador autorizado, nunca desde Terraform ni GitHub Actions.

La actualización de IMDSv2 es independiente: el cambio `http_put_response_hop_limit = 2` se aplica a los metadatos de la instancia existente mediante una operación AWS autorizada. Antes de aplicarla, revisar un plan para confirmar que no reemplaza EC2; después comprobar credenciales IAM desde el contenedor. No forma parte del instalador ni debe mezclarse con la migración Compose.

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
