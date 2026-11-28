#!/usr/bin/env bash
# Shared root-only installation functions. Required inputs:
# AGUAFIX_INITIAL_IMAGE, AGUAFIX_HEALTHCHECK_URL, AGUAFIX_AWS_REGION,
# AGUAFIX_S3_BUCKET and AGUAFIX_DEPLOY_PUBLIC_KEY.
set -Eeuo pipefail

readonly AGUAFIX_APP_DIR=/opt/aguafix
readonly AGUAFIX_CONFIG_DIR=/etc/aguafix
readonly AGUAFIX_DEPLOY_USER=aguafix-deploy
readonly AGUAFIX_IMAGE_PATTERN='^sromero25/aguafix-api@sha256:[a-f0-9]{64}$'

require_root() { [[ "$EUID" -eq 0 ]] || { echo 'Must run as root.' >&2; exit 1; }; }
require_install_inputs() {
  [[ "$AGUAFIX_INITIAL_IMAGE" == 'sromero25/aguafix-api:latest' ]] || { echo 'Unexpected initial image.' >&2; exit 1; }
  [[ "$AGUAFIX_HEALTHCHECK_URL" =~ ^http://127\.0\.0\.1:80/ ]] || { echo 'Unsafe healthcheck URL.' >&2; exit 1; }
  [[ "$AGUAFIX_DEPLOY_PUBLIC_KEY" =~ ^ssh-(ed25519|rsa|ecdsa)\  ]] || { echo 'Invalid deployment public key.' >&2; exit 1; }
}

install_secure_compose() {
  install -d -o root -g root -m 0755 "$AGUAFIX_APP_DIR"
  cat >"$AGUAFIX_APP_DIR/compose.yaml" <<'COMPOSE'
name: aguafix
services:
  db:
    image: postgres:15-alpine
    restart: unless-stopped
    environment:
      POSTGRES_USER: postgres
      POSTGRES_PASSWORD: ${DB_PASSWORD:?DB_PASSWORD is required}
      POSTGRES_DB: aguafix_db
    volumes:
      - postgres_data:/var/lib/postgresql/data
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres -d aguafix_db"]
      interval: 10s
      timeout: 5s
      retries: 5
      start_period: 10s
    networks: [database]
  api:
    image: ${AGUAFIX_API_IMAGE:-${INITIAL_API_IMAGE:?INITIAL_API_IMAGE is required}}
    restart: unless-stopped
    depends_on:
      db: { condition: service_healthy }
    ports: ["80:3000"]
    environment:
      PORT: "3000"
      DB_HOST: db
      DB_PORT: "5432"
      DB_USERNAME: postgres
      DB_PASSWORD: ${DB_PASSWORD:?DB_PASSWORD is required}
      DB_NAME: aguafix_db
      MAILER_SERVICE: ${MAILER_SERVICE:?MAILER_SERVICE is required}
      MAILER_EMAIL: ${MAILER_EMAIL:?MAILER_EMAIL is required}
      MAILER_SECRET_KEY: ${MAILER_SECRET_KEY:?MAILER_SECRET_KEY is required}
      MAINTENANCE_EMAIL: ${MAINTENANCE_EMAIL:?MAINTENANCE_EMAIL is required}
      AWS_REGION: ${AWS_REGION:?AWS_REGION is required}
      AWS_ACCESS_KEY_ID: ${AWS_ACCESS_KEY_ID:-}
      AWS_SECRET_ACCESS_KEY: ${AWS_SECRET_ACCESS_KEY:-}
      AWS_S3_BUCKET: ${AWS_S3_BUCKET:?AWS_S3_BUCKET is required}
    networks: [application, database]
volumes:
  postgres_data:
networks:
  application:
  database: { internal: true }
COMPOSE
  chown root:root "$AGUAFIX_APP_DIR/compose.yaml"
  chmod 0644 "$AGUAFIX_APP_DIR/compose.yaml"
}

install_deployment_environment() {
  install -d -o root -g root -m 0700 "$AGUAFIX_CONFIG_DIR"
  cat >"$AGUAFIX_CONFIG_DIR/deployment.env" <<EOF
INITIAL_API_IMAGE=$AGUAFIX_INITIAL_IMAGE
API_HEALTHCHECK_URL=$AGUAFIX_HEALTHCHECK_URL
AWS_REGION=$AGUAFIX_AWS_REGION
AWS_S3_BUCKET=$AGUAFIX_S3_BUCKET
EOF
  chown root:root "$AGUAFIX_CONFIG_DIR/deployment.env"
  chmod 0600 "$AGUAFIX_CONFIG_DIR/deployment.env"
}

install_deployment_wrapper() {
  install -d -o root -g root -m 0755 /usr/local/libexec
  cat >/usr/local/sbin/aguafix-deploy <<'DEPLOY_SCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail
readonly APP_DIR=/opt/aguafix COMPOSE_FILE=/opt/aguafix/compose.yaml RUNTIME_ENV=/etc/aguafix/runtime.env DEPLOYMENT_ENV=/etc/aguafix/deployment.env STATE_FILE=/etc/aguafix/deployed-image.env LOCK_FILE=/run/lock/aguafix-deploy.lock IMAGE_PATTERN='^sromero25/aguafix-api@sha256:[a-f0-9]{64}$'
fail() { logger -t aguafix-deploy -- "$1"; exit 1; }
require_file() { [[ -f "$1" && "$(stat -c '%U:%G:%a' "$1")" == "$2" ]] || fail 'Unsafe required file'; }
require_dir() { [[ -d "$1" && "$(stat -c '%U:%G:%a' "$1")" == "$2" ]] || fail 'Unsafe required directory'; }
compose() { env -i PATH=/usr/bin:/bin HOME=/root AGUAFIX_API_IMAGE="$1" /usr/bin/docker compose --project-name aguafix --env-file "$RUNTIME_ENV" --env-file "$DEPLOYMENT_ENV" -f "$COMPOSE_FILE" "${@:2}"; }
value() { sed -n "s/^$1=//p" "$2"; }
write_state() { local tmp; tmp="$(mktemp "$STATE_FILE.XXXXXX")"; umask 077; printf 'AGUAFIX_API_IMAGE=%s\n' "$1" >"$tmp"; chown root:root "$tmp"; chmod 0600 "$tmp"; mv -f "$tmp" "$STATE_FILE"; }
healthy() { local url attempts=30; url="$(value API_HEALTHCHECK_URL "$DEPLOYMENT_ENV")"; [[ "$url" =~ ^http://127\.0\.0\.1:80/ ]] || return 1; while (( attempts-- > 0 )); do curl --fail --silent --show-error --max-time 5 "$url" >/dev/null 2>&1 && return 0; sleep 2; done; return 1; }
[[ "$EUID" -eq 0 && "$#" -eq 1 && "$1" =~ $IMAGE_PATTERN ]] || fail 'Invalid image reference'
require_dir /opt root:root:755; require_dir "$APP_DIR" root:root:755; require_dir /etc root:root:755; require_dir /etc/aguafix root:root:700
require_file "$COMPOSE_FILE" root:root:644; require_file "$RUNTIME_ENV" root:root:600; require_file "$DEPLOYMENT_ENV" root:root:600
exec 9>"$LOCK_FILE"; flock -n 9 || fail 'Another deployment is running'
requested="$1"; previous="$(value AGUAFIX_API_IMAGE "$STATE_FILE" 2>/dev/null || value INITIAL_API_IMAGE "$DEPLOYMENT_ENV")"
[[ "$previous" == 'sromero25/aguafix-api:latest' || "$previous" =~ $IMAGE_PATTERN ]] || fail 'Invalid saved image reference'
compose "$requested" pull api; compose "$requested" up -d --no-deps api
if healthy; then write_state "$requested"; logger -t aguafix-deploy -- 'API deployment completed'; exit 0; fi
logger -t aguafix-deploy -- 'Health verification failed; rolling back'; compose "$previous" up -d --no-deps api || true; fail 'Deployment failed'
DEPLOY_SCRIPT
  chown root:root /usr/local/sbin/aguafix-deploy
  chmod 0750 /usr/local/sbin/aguafix-deploy
}

install_ssh_restrictions() {
  id -u "$AGUAFIX_DEPLOY_USER" >/dev/null 2>&1 || useradd --no-create-home --shell /bin/bash "$AGUAFIX_DEPLOY_USER"
  gpasswd -d "$AGUAFIX_DEPLOY_USER" docker 2>/dev/null || true
  gpasswd -d ubuntu docker 2>/dev/null || true
  install -d -o root -g root -m 0700 /etc/ssh/authorized_keys
  printf '%s\n' "$AGUAFIX_DEPLOY_PUBLIC_KEY" >/etc/ssh/authorized_keys/aguafix-deploy
  chown root:root /etc/ssh/authorized_keys/aguafix-deploy
  chmod 0644 /etc/ssh/authorized_keys/aguafix-deploy
  cat >/usr/local/libexec/aguafix-ssh-command <<'SSH_COMMAND'
#!/usr/bin/env bash
set -Eeuo pipefail
readonly pattern='^sudo -n /usr/local/sbin/aguafix-deploy (sromero25/aguafix-api@sha256:[a-f0-9]{64})$'
[[ "${SSH_ORIGINAL_COMMAND:-}" =~ $pattern ]] || exit 126
exec /usr/bin/sudo -n /usr/local/sbin/aguafix-deploy "${BASH_REMATCH[1]}"
SSH_COMMAND
  chown root:root /usr/local/libexec/aguafix-ssh-command
  chmod 0755 /usr/local/libexec/aguafix-ssh-command
  cat >/etc/sudoers.d/aguafix-deploy <<'SUDOERS'
Defaults:aguafix-deploy !setenv
aguafix-deploy ALL=(root) NOPASSWD: /usr/local/sbin/aguafix-deploy *
SUDOERS
  chmod 0440 /etc/sudoers.d/aguafix-deploy
  visudo -cf /etc/sudoers.d/aguafix-deploy
  cat >/etc/ssh/sshd_config.d/60-aguafix-deploy.conf <<'SSHD_CONFIG'
Match User aguafix-deploy
    AuthorizedKeysFile /etc/ssh/authorized_keys/%u
    PasswordAuthentication no
    KbdInteractiveAuthentication no
    PermitTTY no
    AllowTcpForwarding no
    X11Forwarding no
    PermitTunnel no
    GatewayPorts no
    ForceCommand /usr/local/libexec/aguafix-ssh-command
SSHD_CONFIG
  sshd -t
  systemctl reload ssh
}

install_compose_start_service() {
  cat >/usr/local/sbin/aguafix-compose-start <<'START_SCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail
state=/etc/aguafix/deployed-image.env deployment=/etc/aguafix/deployment.env runtime=/etc/aguafix/runtime.env compose=/opt/aguafix/compose.yaml
[[ -f "$runtime" ]] || exit 0
image="$(sed -n 's/^AGUAFIX_API_IMAGE=//p' "$state" 2>/dev/null || true)"; [[ -n "$image" ]] || image="$(sed -n 's/^INITIAL_API_IMAGE=//p' "$deployment")"
env -i PATH=/usr/bin:/bin HOME=/root AGUAFIX_API_IMAGE="$image" /usr/bin/docker compose --project-name aguafix --env-file "$runtime" --env-file "$deployment" -f "$compose" up -d
START_SCRIPT
  chown root:root /usr/local/sbin/aguafix-compose-start
  chmod 0750 /usr/local/sbin/aguafix-compose-start
  if systemctl cat aguafix-deploy.service >/dev/null 2>&1; then
    systemctl disable --now aguafix-deploy.service || true
  fi
  cat >/etc/systemd/system/aguafix-compose-start.service <<'UNIT'
[Unit]
Description=Start AguaFix Compose stack with the persisted API image
After=docker.service network-online.target
Wants=network-online.target
Requires=docker.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/aguafix-compose-start
RemainAfterExit=yes
[Install]
WantedBy=multi-user.target
UNIT
  systemctl daemon-reload
  systemctl enable aguafix-compose-start.service
}

install_secure_deployment_assets() {
  require_root
  require_install_inputs
  install_secure_compose
  install_deployment_environment
  install_deployment_wrapper
  install_ssh_restrictions
  install_compose_start_service
}
