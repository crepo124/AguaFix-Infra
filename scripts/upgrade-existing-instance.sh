#!/usr/bin/env bash
# One-time, root-only migration helper. Run only from a reviewed, pinned copy
# together with secure-deployment-common.sh; it never reads or overwrites secrets.
set -Eeuo pipefail

readonly SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
readonly CONFIG_DIR=/etc/aguafix
readonly OLD_APP_DIR=/home/ubuntu/aguafix
readonly BACKUP_DIR=/var/backups/aguafix
readonly IMAGE_PATTERN='^sromero25/aguafix-api@sha256:[a-f0-9]{64}$'

fail() { printf '%s\n' "ERROR: $*" >&2; exit 1; }
usage() { printf '%s\n' "Usage: $0 --deploy-key-file /path/to/aguafix-deploy.pub" >&2; exit 2; }

[[ "$EUID" -eq 0 ]] || fail 'Run as root.'
[[ "$#" -eq 2 && "$1" == '--deploy-key-file' ]] || usage
readonly DEPLOY_KEY_FILE="$2"
[[ -f "$DEPLOY_KEY_FILE" && ! -L "$DEPLOY_KEY_FILE" ]] || fail 'Deployment public key file is required.'
readonly AGUAFIX_DEPLOY_PUBLIC_KEY="$(<"$DEPLOY_KEY_FILE")"
[[ "$AGUAFIX_DEPLOY_PUBLIC_KEY" =~ ^ssh-(ed25519|rsa|ecdsa)\  ]] || fail 'Invalid deployment public key.'
[[ -f "$SCRIPT_DIR/secure-deployment-common.sh" ]] || fail 'Shared installer library is missing.'
[[ -f "$OLD_APP_DIR/compose.yaml" ]] || fail 'Existing Compose configuration is missing.'
[[ -f "$CONFIG_DIR/runtime.env" ]] || fail 'runtime.env is required.'
[[ "$(stat -c '%U:%G:%a' "$CONFIG_DIR/runtime.env")" == root:root:600 ]] || fail 'runtime.env must be root:root 0600.'
[[ ! -e "$CONFIG_DIR/noip.env" || "$(stat -c '%U:%G:%a' "$CONFIG_DIR/noip.env")" == root:root:600 ]] || fail 'noip.env must be root:root 0600.'

# The legacy API exposes /reports while GET / returns 404. This is checked only
# before migration; new digest deployments use the configurable root health URL.
curl --fail --silent --show-error --max-time 5 http://127.0.0.1:80/reports >/dev/null || fail 'Legacy API /reports health check failed.'

mapfile -t ids < <(docker ps -q --filter label=com.docker.compose.project=aguafix --filter label=com.docker.compose.service=api)
if [[ "${#ids[@]}" -eq 0 ]]; then
  for name in aguafix-api-1 aguafix_api; do
    id="$(docker ps -q --filter "name=^/$name$")"
    [[ -n "$id" ]] && ids+=("$id")
  done
fi
mapfile -t ids < <(printf '%s\n' "${ids[@]}" | awk 'NF && !seen[$0]++')
[[ "${#ids[@]}" -eq 1 ]] || fail 'Could not identify exactly one running AguaFix API container.'

image_id="$(docker inspect --format '{{.Image}}' "${ids[0]}")"
mapfile -t digests < <(docker image inspect --format '{{range .RepoDigests}}{{println .}}{{end}}' "$image_id" | grep -E "$IMAGE_PATTERN" | awk '!seen[$0]++')
[[ "${#digests[@]}" -eq 1 ]] || fail 'Could not determine one immutable digest for the running API; migration stopped.'

install -d -o root -g root -m 0700 "$BACKUP_DIR"
timestamp="$(date -u +%Y%m%dT%H%M%SZ)"
cp -a "$OLD_APP_DIR/compose.yaml" "$BACKUP_DIR/compose.yaml.$timestamp"
[[ ! -f /etc/systemd/system/aguafix-deploy.service ]] || cp -a /etc/systemd/system/aguafix-deploy.service "$BACKUP_DIR/aguafix-deploy.service.$timestamp"

export AGUAFIX_INITIAL_IMAGE=sromero25/aguafix-api:latest
export AGUAFIX_HEALTHCHECK_URL=http://127.0.0.1:80/
export AGUAFIX_AWS_REGION=us-east-2
export AGUAFIX_S3_BUCKET=aguafix-fotos-us-east-2-eq1-2026
# shellcheck source=secure-deployment-common.sh
source "$SCRIPT_DIR/secure-deployment-common.sh"
install_secure_deployment_assets

temporary="$(mktemp "$CONFIG_DIR/deployed-image.env.XXXXXX")"
umask 077
printf 'AGUAFIX_API_IMAGE=%s\n' "${digests[0]}" >"$temporary"
chown root:root "$temporary"
chmod 0600 "$temporary"
mv -f "$temporary" "$CONFIG_DIR/deployed-image.env"

# No docker compose command is run here: db, volume, network and running API
# remain untouched. The persisted digest is selected on the next reboot.
printf '%s\n' 'Migration completed: protected assets installed; runtime.env/noip.env and running containers were preserved.'
