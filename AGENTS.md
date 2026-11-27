# AguaFix-Infra — Contexto para agentes

## Propósito

Este repositorio contiene la infraestructura como código para desplegar la API NestJS de AguaFix y PostgreSQL en AWS mediante Terraform. El alcance es exclusivo de este repositorio; no modificar otros repositorios del proyecto.

## Requisitos de infraestructura

- Región: `us-east-2`.
- Instancia: EC2 `t3.micro` con Ubuntu 22.04 amd64.
- Usuario SSH: `ubuntu`.
- Directorio de despliegue: `/home/ubuntu/aguafix`.
- API: imagen propuesta `sromero25/aguafix-api:latest`, puerto interno `3000` y público `80`.
- Base de datos: `postgres:15-alpine`, puerto interno `5432`, sin exposición pública y con volumen persistente.
- Recursos previstos: EC2, Security Group, Key Pair y bucket S3.
- No-IP propuesto: `aguafix-equipo1.ddns.net`; requiere confirmación.

## Contrato de integración

La infraestructura debe permitir a la API atender:

- `POST /auth/register`
- `POST /auth/login`
- `POST /reports`
- `GET /reports`

Variables esperadas por la API:

`PORT`, `DB_HOST`, `DB_PORT`, `DB_USERNAME`, `DB_PASSWORD`, `DB_NAME`, `MAILER_SERVICE`, `MAILER_EMAIL`, `MAILER_SECRET_KEY`, `MAINTENANCE_EMAIL`, `AWS_REGION`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_S3_BUCKET`.

Valores de base de datos acordados: `DB_HOST=db`, `DB_USERNAME=postgres`, `DB_NAME=aguafix_db`.

Para la demostración, las fotografías ficticias o de prueba sin datos personales se leerán públicamente desde S3 mediante `photoUrl`. No se usarán URLs prefirmadas en esta etapa.

## Decisiones de seguridad y operación

- SSH se restringirá mediante un CIDR configurable; no se abrirá indiscriminadamente.
- El acceso SSH desde GitHub Actions requerirá un mecanismo acotado y documentado; no se implementará sin definirlo.
- S3 no permitirá escritura pública, eliminación ni listado públicos. Para la demostración se permite únicamente `s3:GetObject` público mediante política de bucket, manteniendo bloqueadas las ACL públicas.
- Se preferirán roles IAM con permisos mínimos para EC2 si la API es compatible; verificar antes de retirar credenciales estáticas.
- No incluir secretos reales en el repositorio, Terraform, `user_data` ni estado cuando exista alternativa segura.
- Excluir estados, variables privadas, llaves privadas, planes y `.terraform`; conservar `.terraform.lock.hcl`.
- No ejecutar `terraform apply`, `terraform destroy` ni crear recursos AWS sin autorización explícita.

## Flujo esperado

GitHub Actions actualizará la instancia en `/home/ubuntu/aguafix` con `docker compose pull` y `docker compose up -d`. La instalación de Docker y Docker Compose, servicios, healthchecks y No-IP se abordarán en fases posteriores.

## Progreso

- Fase 1 completada: documentación base, ejemplo de variables y exclusiones de archivos sensibles.
- Fase 2 completada: versiones de Terraform/AWS provider, variables validadas y etiquetas comunes; aún no se declaran recursos AWS ni outputs.
- Fase 3 completada: AMI oficial dinámica de Ubuntu 22.04, VPC/subred predeterminadas o existentes configurables, Security Group, Key Pair, EC2 endurecida y outputs no sensibles.
- Fase 4 completada: bucket S3 con SSE-S3, propiedad reforzada y lectura pública solo de fotos de demostración; rol e Instance Profile de EC2 limitados a leer y cargar objetos.
- Fase 5 completada: plantilla de inicio para Docker/Compose, API y PostgreSQL, despliegue protegido por secretos en tiempo de ejecución y actualización periódica de No-IP.

## Pendientes

- Confirmar que la imagen `sromero25/aguafix-api:latest` existe, es pública y funciona.
- Confirmar el dominio No-IP.
- Confirmar que la API obtiene credenciales del rol IAM en EC2 para cargar fotografías y que el frontend consume `photoUrl` público sin URLs prefirmadas.
- Verificar el bloqueo de acceso público a nivel de cuenta AWS antes de la demostración; puede anular la política pública del bucket.
- Definir mecanismo de secretos y acceso SSH desde GitHub Actions.
- Confirmar el mecanismo de aprovisionamiento de `/etc/aguafix/runtime.env` y `/etc/aguafix/noip.env` sin exponer secretos en Terraform, `user_data` o GitHub Actions.
- Para GitHub Actions, definir SSM Session Manager o una regla SSH temporal y restringida; no ampliar el CIDR permanente del Security Group.
- Verificar soporte de IAM en la API antes de sustituir credenciales AWS estáticas y confirmar el comando de migraciones TypeORM antes de automatizarlo.
- Definir clave pública SSH, CIDR permitido y nombre único del bucket.
- Documentar pruebas de integración, video de demostración y `terraform destroy` posterior al examen.
