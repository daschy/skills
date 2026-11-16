#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

name=${1:-}
environment=${2:-}
myapp_validate_name "$name"
myapp_take_local_lock "$name"
[[ "$environment" == dev || "$environment" == prod ]] || { printf 'Environment must be dev or prod\n' >&2; exit 2; }
myapp_with_lock "$environment" "$name" bash -lc "cd /mnt/server/compose; docker compose --env-file /mnt/server/vm/.env config --quiet"
mapfile -t app_services < <(myapp_services "$environment" "$name")
(( ${#app_services[@]} > 0 )) || { printf 'No services found for MyApp: %s\n' "$name" >&2; exit 1; }
myapp_compose_locked "$environment" "$name" up -d --no-build --pull never --force-recreate "${app_services[@]}"
myapp_wait_health "$environment" "$name"
printf 'Restarted and healthy: %s (%s)\n' "$name" "$environment"
