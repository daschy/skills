#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

name=${1:-}
environment=${2:-}
myapp_validate_name "$name"
[[ "$environment" == dev || "$environment" == prod ]] || { printf 'Environment must be dev or prod\n' >&2; exit 2; }
record=$(myapp_ssh "$environment" cat "/mnt/apps-my/$name/state/deployment.json" 2>/dev/null || printf '{}')
container_id=$(myapp_running_id "$environment" "$name" 2>/dev/null || true)
container_state='{}'
if [[ -n "$container_id" ]]; then
  container_state=$(myapp_ssh "$environment" docker inspect --format '{{json .State}}' "$container_id" 2>/dev/null || printf '{}')
fi
caddy_route=$(rg -n "@myapp_${name}_(dev|prod) host" /mnt/caddy/Caddyfile 2>/dev/null || true)
hostname="${name}.lab.ertola.com"
[[ "$environment" == dev ]] && hostname="${name}-dev.lab.ertola.com"
dns_answer=$(getent ahostsv4 "$hostname" 2>/dev/null | awk 'NR == 1 {print $1}' || true)
myapp_json make status \
  --name "$name" --environment "$environment" --hostname "$hostname" \
  --dns "$dns_answer" --route "$caddy_route" \
  --record "$record" --state "$container_state"
