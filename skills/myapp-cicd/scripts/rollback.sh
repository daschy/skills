#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

unset MYAPP_CADDY_RELOADED

name=${1:-}
shift || true
requested_version=''
confirm_caddy_reload=0
health_marker_arg=''
root_marker_arg=''
root_path_arg=''
while (($#)); do
  case "$1" in
    --confirm-caddy-reload) confirm_caddy_reload=1 ;;
    --health-marker) health_marker_arg=${2:?missing value for --health-marker}; shift ;;
    --root-marker) root_marker_arg=${2:?missing value for --root-marker}; shift ;;
    --root-path) root_path_arg=${2:?missing value for --root-path}; shift ;;
    --*) printf 'Unknown rollback option: %s\n' "$1" >&2; exit 2 ;;
    *)
      [[ -z "$requested_version" ]] || { printf 'Only one rollback version may be specified\n' >&2; exit 2; }
      requested_version=$1
      ;;
  esac
  shift
done
myapp_validate_name "$name"
pending_file="/opt/data/myapp-rollback-pending-$name.json"
pending_at_start=0
[[ ! -f "$pending_file" ]] || pending_at_start=1
if [[ "$confirm_caddy_reload" == 1 && "$pending_at_start" == 0 ]]; then
  printf 'No pending rollback Caddy reload exists for %s; acknowledgement rejected\n' "$name" >&2
  exit 1
fi
[[ "${MYAPP_ROLLBACK_APPROVED:-0}" == 1 ]] || { printf 'Explicit rollback approval is required\n' >&2; exit 1; }
myapp_take_local_lock "$name"
myapp_take_shared_lock
pending_deploy_file="/opt/data/myapp-deploy-pending-$name.json"
pending_deploy_state=$(myapp_with_lock prod "$name" bash -lc "jq -r .caddy_reload_pending /mnt/apps-my/$name/state/deployment.json 2>/dev/null || printf false")
if [[ -e "$pending_deploy_file" || "$pending_deploy_state" == true ]]; then
  printf 'Cannot roll back while a deployment is awaiting Caddy reload; resume or complete that deployment first\n' >&2
  exit 1
fi

pending_json=''
if [[ -f "$pending_file" ]]; then
  pending_json=$(cat "$pending_file")
  myapp_json validate rollback "$name" <<< "$pending_json"
  backup_dir=$(myapp_json get .backup_dir --empty <<< "$pending_json")
  MYAPP_CADDY_ORIGINAL=$(myapp_json get .caddy_original --empty <<< "$pending_json")
  myapp_validate_pending_paths "$name" rollback "$backup_dir" "$MYAPP_CADDY_ORIGINAL" || exit 1
  export MYAPP_CADDY_ORIGINAL
  [[ "$confirm_caddy_reload" == 1 ]] || {
    printf 'awaiting-caddy-reload: reload host Caddy, then rerun rollback %s --confirm-caddy-reload\n' "$name" >&2
    exit 75
  }
fi
record=$(myapp_ssh prod cat "/mnt/apps-my/$name/state/deployment.json")
current_version=$(myapp_json get .version --empty <<< "$record")
current_digest=$(myapp_json get .digest --empty <<< "$record")
if [[ -n "$current_version" && ! "$current_version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  printf 'Production deployment record has an invalid current version\n' >&2
  exit 1
fi
previous_version=$(myapp_json get .previous_version --empty <<< "$record")
previous_digest=$(myapp_json get .previous_digest --empty <<< "$record")
health_marker=$(myapp_json get .previous_public_health_marker --empty <<< "$record")
root_marker=$(myapp_json get .previous_public_root_marker --empty <<< "$record")
root_path=$(myapp_json get .previous_public_root_path --empty <<< "$record")
prod_port=$(myapp_json get .prod_port --empty <<< "$record")
[[ -n "$prod_port" ]] || prod_port=$(myapp_json get .port --empty <<< "$record")
[[ "$prod_port" =~ ^[0-9]+$ ]] || { printf 'Recorded production port is missing\n' >&2; exit 1; }
version=${requested_version:-$previous_version}
if [[ -n "$pending_json" ]]; then
  [[ "$version" == "$(myapp_json get .version <<< "$pending_json")" && "$previous_digest" == "$(myapp_json get .digest <<< "$pending_json")" ]] || {
    printf 'Pending rollback identity no longer matches production state\n' >&2
    exit 1
  }
  health_marker=$(myapp_json get .public_health_marker --empty <<< "$pending_json")
  root_marker=$(myapp_json get .public_root_marker --empty <<< "$pending_json")
  root_path=$(myapp_json get .public_root_path --empty <<< "$pending_json")
fi
[[ -n "$previous_version" && "$version" == "$previous_version" ]] || {
  printf 'Rollback is restricted to the recorded previous version\n' >&2
  exit 1
}
[[ "$previous_digest" == sha256:* ]] || { printf 'Recorded previous digest is missing\n' >&2; exit 1; }
if [[ -n "$health_marker_arg" ]]; then
  [[ -z "$health_marker" || "$health_marker" == "$health_marker_arg" ]] || { printf 'Health marker differs from the recorded previous deployment\n' >&2; exit 1; }
  health_marker=$health_marker_arg
fi
if [[ -n "$root_marker_arg" ]]; then
  [[ -z "$root_marker" || "$root_marker" == "$root_marker_arg" ]] || { printf 'Root marker differs from the recorded previous deployment\n' >&2; exit 1; }
  root_marker=$root_marker_arg
fi
if [[ -n "$root_path_arg" ]]; then
  [[ -z "$root_path" || "$root_path" == "$root_path_arg" ]] || { printf 'Landing path differs from the recorded previous deployment\n' >&2; exit 1; }
  root_path=$root_path_arg
fi
[[ -n "$root_path" ]] || root_path=/
myapp_validate_root_path "$root_path"
[[ -n "$health_marker" && -n "$root_marker" ]] || { printf 'Expected previous-release health and root markers are required\n' >&2; exit 1; }
[[ "$version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || {
  printf 'No eligible previous semantic version\n' >&2
  exit 1
}

timestamp=$(date -u +%Y%m%dT%H%M%SZ)
if [[ "$pending_at_start" != 1 ]]; then
  backup_dir="/mnt/apps-my/$name/backups/rollback-$timestamp"
  myapp_with_all_locks prod "$name" bash -lc "set -euo pipefail; mkdir -p $backup_dir/compose $backup_dir/config; if [[ -f /mnt/server/compose/compose.$name.yml ]]; then cp -a /mnt/server/compose/compose.$name.yml $backup_dir/compose/; fi; cp -a /mnt/server/compose/compose.yml $backup_dir/compose/; if [[ -d /mnt/apps-my/$name/config ]]; then cp -a /mnt/apps-my/$name/config/. $backup_dir/config/; fi"
fi

MYAPP_CADDYFILE_PATH=${MYAPP_CADDYFILE:-/mnt/caddy/Caddyfile}
if [[ -n "$pending_json" ]]; then
  [[ -f "$MYAPP_CADDY_ORIGINAL" ]] || { printf 'Frozen rollback Caddy snapshot is missing\n' >&2; exit 1; }
else
  MYAPP_CADDY_ORIGINAL="/opt/data/myapp-caddy-original-$name-rollback-$timestamp"
  cp -a "$MYAPP_CADDYFILE_PATH" "$MYAPP_CADDY_ORIGINAL"
fi
export MYAPP_CADDY_ORIGINAL
mutation_started=1
rollback_on_error() {
  local failure_status=${1:-$?}
  trap - ERR
  if [[ "$mutation_started" == 1 ]]; then
    printf 'Rollback failed; restoring previous production state for %s\n' "$name" >&2
    myapp_with_lock prod "$name" bash -lc "set -euo pipefail; if [[ -f $backup_dir/compose/compose.$name.yml ]]; then cp -a $backup_dir/compose/compose.$name.yml /mnt/server/compose/compose.$name.yml; else rm -f /mnt/server/compose/compose.$name.yml; fi; cp -a $backup_dir/compose/compose.yml /mnt/server/compose/compose.yml; find /mnt/apps-my/$name/config -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +; if [[ -d $backup_dir/config ]]; then cp -a $backup_dir/config/. /mnt/apps-my/$name/config/; fi; if [[ -n '$current_version' ]]; then sed -i 's#ghcr.io/daschy/$name:latest#ghcr.io/daschy/$name:'"'$current_version'"'#g' /mnt/server/compose/compose.$name.yml; services=\$(docker compose --env-file /mnt/server/vm/.env config --services | sed -n '/^$name\\(-.*\\)\\?$/p'); docker compose --env-file /mnt/server/vm/.env up -d --no-build --pull never \$services; else docker compose --env-file /mnt/server/vm/.env rm -sf '$name' || true; fi; docker compose --env-file /mnt/server/vm/.env config --quiet"
    cp -a "$MYAPP_CADDY_ORIGINAL" "$MYAPP_CADDYFILE_PATH"
    rm -f "$pending_file"
  fi
  exit "$failure_status"
}
trap rollback_on_error ERR

myapp_with_lock prod "$name" bash -lc "set -euo pipefail; sed -i 's#ghcr.io/daschy/$name:latest#ghcr.io/daschy/$name:$version#g' /mnt/server/compose/compose.$name.yml; docker compose --env-file /mnt/server/vm/.env config --quiet"
mapfile -t app_services < <(myapp_services prod "$name")
(( ${#app_services[@]} > 0 )) || { printf 'No services found for MyApp: %s\n' "$name" >&2; rollback_on_error 1; }
myapp_login_registry prod
myapp_compose_locked prod "$name" pull "${app_services[@]}"
myapp_compose_locked prod "$name" up -d --no-build --pull never "${app_services[@]}"
running_digest=$(myapp_running_digest prod "$name")
[[ "$running_digest" == *"@$previous_digest" || "$running_digest" == "$previous_digest" ]] || {
  printf 'Rollback digest mismatch: expected %s got %s\n' "$previous_digest" "$running_digest" >&2
  rollback_on_error 1
}
myapp_wait_health prod "$name"

MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" \
  python3 "$SCRIPT_DIR/caddy-routes.py" ensure "$name" prod "$(myapp_host prod)" "$prod_port" >/tmp/myapp-rollback-caddy-result
MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" \
  python3 "$SCRIPT_DIR/caddy-routes.py" remove "$name" dev >/tmp/myapp-rollback-caddy-dev-result
MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" myapp_validate_caddy
if rg -q '"changed": true' /tmp/myapp-rollback-caddy-result /tmp/myapp-rollback-caddy-dev-result; then
  diff -u "$MYAPP_CADDY_ORIGINAL" "$MYAPP_CADDYFILE_PATH" || true
  pending_json=$(myapp_json make rollback-pending \
    --name "$name" --version "$version" --digest "$previous_digest" \
    --caddy-original "$MYAPP_CADDY_ORIGINAL" --backup-dir "$backup_dir" \
    --public-health-marker "$health_marker" --public-root-marker "$root_marker" \
    --public-root-path "$root_path")
  pending_tmp=$(mktemp "$pending_file.tmp.XXXXXX")
  printf '%s\n' "$pending_json" > "$pending_tmp"
  mv -f "$pending_tmp" "$pending_file"
  if [[ "$pending_at_start" == 1 ]]; then
    printf 'Caddy changed during rollback resume; reload host Caddy again, then rerun rollback %s --confirm-caddy-reload\n' "$name" >&2
    exit 75
  fi
  if [[ "$confirm_caddy_reload" != 1 ]]; then
    printf 'awaiting-caddy-reload: reload host Caddy, then rerun rollback %s --confirm-caddy-reload\n' "$name" >&2
    exit 75
  fi
  rm -f "$pending_file"
fi

caddy_host=${MYAPP_CADDY_HOST:-192.168.0.10}
dns_answer=$(getent ahostsv4 "$name.lab.ertola.com" | awk 'NR == 1 {print $1}')
[[ "$dns_answer" == "$caddy_host" ]] || { printf 'Unexpected DNS answer during rollback: %s\n' "$name" >&2; rollback_on_error 1; }
myapp_verify_public "$name" prod "$health_marker" "$root_marker" "$root_path"

new_record=$(myapp_json rollback-record "$version" "$previous_digest" <<< "$record")
printf -v quoted_record '%q' "$new_record"
myapp_with_lock prod "$name" bash -lc "set -euo pipefail; mkdir -p /mnt/apps-my/$name/state; state_tmp=\$(mktemp /mnt/apps-my/$name/state/.deployment.json.XXXXXX); printf '%s' $quoted_record > \"\$state_tmp\"; mv -f \"\$state_tmp\" /mnt/apps-my/$name/state/deployment.json"
mutation_started=0
rm -f "$pending_file"
printf 'Rollback healthy: %s %s digest=%s\n' "$name" "$version" "$previous_digest"
