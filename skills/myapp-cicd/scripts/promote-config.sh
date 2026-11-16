#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

name=${1:-}
myapp_validate_name "$name"
temporary_dir=$(mktemp -d)
cleanup() { rm -rf "$temporary_dir"; }
trap cleanup EXIT
archive="$temporary_dir/$name-config.tar.gz"

# Only config is transferred. Never copy data, logs, backups, state, or .env.
myapp_ssh dev tar -C "/mnt/apps-my/$name/config" -czf - . > "$archive"
tar -tzf "$archive" | while IFS= read -r entry; do
  [[ "$entry" != /* && "$entry" != *'../'* && "$entry" != *'/.env'* && "$entry" != '.env'* ]] || {
    printf 'Unsafe configuration entry: %s\n' "$entry" >&2
    exit 1
  }
done
tar -xzf "$archive" -C "$temporary_dir"
if find "$temporary_dir" -type l -print -quit | rg -q .; then
  printf 'Configuration contains a symlink\n' >&2
  exit 1
fi

scp_opts=(
  -q
  -o BatchMode=yes
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=yes
  -o "UserKnownHostsFile=${MYAPP_KNOWN_HOSTS:?MYAPP_KNOWN_HOSTS is required}"
  -i "${MYAPP_SSH_KEY:?MYAPP_SSH_KEY is required}"
)
prod_host=$(myapp_host prod)
remote_archive="/tmp/myapp-${name}-config.tar.gz"
scp "${scp_opts[@]}" "$archive" "${MYAPP_SSH_USER:?MYAPP_SSH_USER is required}@$prod_host:$remote_archive"
timestamp=$(date -u +%Y%m%dT%H%M%SZ)
myapp_with_lock prod "$name" bash -lc "set -euo pipefail; mkdir -p /mnt/apps-my/$name/backups/config-$timestamp /mnt/apps-my/$name/config; if [[ -d /mnt/apps-my/$name/config ]]; then cp -a /mnt/apps-my/$name/config/. /mnt/apps-my/$name/backups/config-$timestamp/; fi; find /mnt/apps-my/$name/config -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +; tar -xzf '$remote_archive' -C /mnt/apps-my/$name/config; rm -f '$remote_archive'; tar -C /mnt/apps-my/$name/config -cf - . | sha256sum | awk '{print \$1}' > /tmp/myapp-$name-config.sha256"
config_sha=$(myapp_ssh prod cat "/tmp/myapp-$name-config.sha256")
myapp_ssh prod rm -f "/tmp/myapp-$name-config.sha256"
printf '%s\n' "$config_sha"
