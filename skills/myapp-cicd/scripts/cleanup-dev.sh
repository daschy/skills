#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

unset MYAPP_CADDY_RELOADED

name=${1:-}
shift || true
confirm_caddy_reload=0
while (($#)); do
  case "$1" in
    --confirm-caddy-reload) confirm_caddy_reload=1 ;;
    *) printf 'Unknown cleanup option: %s\n' "$1" >&2; exit 2 ;;
  esac
  shift
done
myapp_validate_name "$name"
myapp_take_local_lock "$name"
myapp_take_shared_lock
cleanup_pending="/opt/data/myapp-caddy-pending-$name-dev-cleanup"
pending_caddy_at_start=0
[[ ! -e "$cleanup_pending" ]] || pending_caddy_at_start=1
if [[ "$confirm_caddy_reload" == 1 && "$pending_caddy_at_start" == 0 ]]; then
  printf 'No pending dev cleanup Caddy reload exists for %s; acknowledgement rejected\n' "$name" >&2
  exit 1
fi
dev_compose_args=(-f /mnt/server/compose/compose.yml)
dev_override_state=$(myapp_ssh dev bash -lc "if [[ -f /mnt/server/compose/compose.$name.dev.yml ]]; then printf present; else printf absent; fi")
case "$dev_override_state" in
  present) dev_compose_args+=(-f "/mnt/server/compose/compose.$name.dev.yml") ;;
  absent) ;;
  *) printf 'Unexpected dev override status: %s\n' "$dev_override_state" >&2; exit 1 ;;
esac
mapfile -t app_services < <(myapp_services dev "$name")
if (( ${#app_services[@]} > 0 )); then
  myapp_compose_locked dev "$name" "${dev_compose_args[@]}" rm -sf "${app_services[@]}"
fi
myapp_with_all_locks dev "$name" bash -lc "set -euo pipefail; cd /mnt/server/compose; rm -f -- '/mnt/server/compose/compose.$name.yml' '/mnt/server/compose/compose.$name.dev.yml'; python3 - '$name' <<'PY'
import pathlib
import sys

name = sys.argv[1]
root = pathlib.Path('/mnt/server/compose/compose.yml')
line = f'  - compose.{name}.yml\\n'
text = root.read_text().replace(line, '')
root.write_text(text)
PY
runtime='/mnt/apps-my/$name'
if [[ -d \"\$runtime\" ]]; then
  find \"\$runtime\" -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +
  rmdir \"\$runtime\"
fi
docker compose --env-file /mnt/server/vm/.env config --quiet"
rm -f "/opt/data/myapp-dev-pending-$name.json" "/opt/data/myapp-caddy-pending-$name-dev"

caddy_file=${MYAPP_CADDYFILE:-/mnt/caddy/Caddyfile}
route_result=$(MYAPP_CADDYFILE="$caddy_file" python3 "$SCRIPT_DIR/caddy-routes.py" remove "$name" dev)
printf '%s\n' "$route_result"
if ! MYAPP_CADDYFILE="$caddy_file" myapp_validate_caddy; then
  [[ ! -f "$caddy_file.bak" ]] || cp -a "$caddy_file.bak" "$caddy_file"
  printf 'Caddy validation failed during dev cleanup; route restored\n' >&2
  exit 1
fi
if rg -q '"changed": true' <<< "$route_result"; then
  diff -u "$caddy_file.bak" "$caddy_file" || true
  : > "$cleanup_pending"
  if [[ "$pending_caddy_at_start" == 1 ]]; then
    printf 'Caddy changed during cleanup resume; reload host Caddy again, then rerun dev cleanup %s --confirm-caddy-reload\n' "$name" >&2
    exit 75
  fi
fi
if [[ -e "$cleanup_pending" && "$confirm_caddy_reload" != 1 ]]; then
  printf 'awaiting-caddy-reload: reload host Caddy, then rerun dev cleanup %s --confirm-caddy-reload\n' "$name" >&2
  exit 75
fi
rm -f "$cleanup_pending"
printf 'Dev cleanup: complete %s\n' "$name"
