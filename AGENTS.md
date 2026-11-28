# AguaFix-Infra — Contexto para agentes

## Propósito

Este repositorio contiene la infraestructura como código para desplegar la API NestJS de AguaFix y PostgreSQL en AWS mediante Terraform. El alcance es exclusivo de este repositorio; no modificar otros repositorios del proyecto.

## Requisitos de infraestructura

- Región confirmada: `us-east-2`.
- Instancia: EC2 `t3.micro` con Ubuntu 22.04 amd64.
- Usuario SSH: `ubuntu`.
- Directorio de despliegue: `/home/ubuntu/aguafix`.
- API confirmada: `sromero25/aguafix-api:latest`, puerto interno `3000` y público `80`.
- Base de datos: `postgres:15-alpine`, puerto interno `5432`, sin exposición pública y con volumen persistente.
- Recursos previstos: EC2, Security Group, Key Pair y bucket S3.
- No-IP confirmado: `aguafix-eq1.ddns.net`.
- Bucket confirmado: `aguafix-fotos-us-east-2-eq1-2026`.
- EC2 confirmada: `3.144.255.207` (IP pública actual, no Elastic IP).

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

GitHub Actions actualizará la instancia en `/home/ubuntu/aguafix` con `docker compose pull` y `docker compose up -d`, una vez validado el flujo y definido acceso restringido. Docker, Compose, healthchecks y No-IP ya se configuran mediante `user_data`.

## Problemas detectados y decisiones aplicadas

- Durante el despliegue se ajustaron las descripciones del Security Group en `main.tf` para eliminar acentos; conservar esos dos cambios.
- Las variables secretas heredadas no son consumidas por recursos ni plantilla; se conservan para aceptar tfvars privados existentes. Los secretos operativos se proveen solo en `/etc/aguafix/runtime.env` y `/etc/aguafix/noip.env`, con propietario `root` y permisos `0600`.
- La documentación anterior aún describía S3 privado y URLs prefirmadas. La decisión vigente es lectura pública limitada a fotos ficticias mediante `photoUrl`, sin escritura, borrado ni listado públicos.

## Progreso

- Fase 1 completada: documentación base, ejemplo de variables y exclusiones de archivos sensibles.
- Fase 2 completada: versiones de Terraform/AWS provider, variables validadas y etiquetas comunes; aún no se declaran recursos AWS ni outputs.
- Fase 3 completada: AMI oficial dinámica de Ubuntu 22.04, VPC/subred predeterminadas o existentes configurables, Security Group, Key Pair, EC2 endurecida y outputs no sensibles.
- Fase 4 completada: bucket S3 con SSE-S3, propiedad reforzada y lectura pública solo de fotos de demostración; rol e Instance Profile de EC2 limitados a leer y cargar objetos.
- Fase 5 completada: plantilla de inicio para Docker/Compose, API y PostgreSQL, despliegue protegido por secretos en tiempo de ejecución y actualización periódica de No-IP.
- Fase 6 en curso: documentación operativa, respaldo/restauración y pruebas finales; API, migraciones y GitHub Actions no se declaran completados.

## Pendientes

- El compañero de API debe corregir y confirmar las migraciones TypeORM antes de automatizarlas.
- El compañero de API debe confirmar compatibilidad con el rol IAM antes de retirar credenciales AWS estáticas de `runtime.env`.
- El compañero de API debe revisar y confirmar el flujo de GitHub Actions.
- Confirmar que el frontend consume `photoUrl` público con fotos ficticias.
- Verificar el bloqueo de acceso público a nivel de cuenta AWS antes de la demostración; puede anular la política pública del bucket.
- Definir acceso SSH o SSM restringido desde GitHub Actions, sin abrir SSH públicamente.
- Para GitHub Actions, definir SSM Session Manager o una regla SSH temporal y restringida; no ampliar el CIDR permanente del Security Group.
- Mantener el aprovisionamiento de `/etc/aguafix/runtime.env` y `/etc/aguafix/noip.env` fuera de Terraform, `user_data` y GitHub Actions.
- Documentar pruebas de integración, video de demostración y `terraform destroy` posterior al examen.
