#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

unset MYAPP_CADDY_RELOADED

name=${1:-}
shift || true
version=''
confirm_caddy_reload=0
keep_dev=0
keep_dev_arg=0
preserve_prod_config=0
preserve_prod_config_arg=0
health_marker_arg=''
root_marker_arg=''
root_path_arg=''
while (($#)); do
  case "$1" in
    --confirm-caddy-reload) confirm_caddy_reload=1 ;;
    --keep-dev) keep_dev=1; keep_dev_arg=1 ;;
    --preserve-prod-config) preserve_prod_config=1; preserve_prod_config_arg=1 ;;
    --health-marker) health_marker_arg=${2:?missing value for --health-marker}; shift ;;
    --root-marker) root_marker_arg=${2:?missing value for --root-marker}; shift ;;
    --root-path) root_path_arg=${2:?missing value for --root-path}; shift ;;
    --*) printf 'Unknown deploy option: %s\n' "$1" >&2; exit 2 ;;
    *)
      [[ -z "$version" ]] || { printf 'Only one version may be specified\n' >&2; exit 2; }
      version=$1
      ;;
  esac
  shift
done
myapp_validate_name "$name"
pending_file="/opt/data/myapp-deploy-pending-$name.json"
pending_at_start=0
pending_state_matches=0
caddy_reload_pending=0
post_deploy_verification_started=0
[[ ! -f "$pending_file" ]] || pending_at_start=1
if [[ "$confirm_caddy_reload" == 1 && "$pending_at_start" == 0 ]]; then
  printf 'No pending Caddy reload exists for %s; acknowledgement rejected\n' "$name" >&2
  exit 1
fi
[[ "${MYAPP_DEPLOY_APPROVED:-0}" == 1 ]] || { printf 'Explicit deployment approval is required\n' >&2; exit 1; }
myapp_take_local_lock "$name"
myapp_take_shared_lock

if [[ "$pending_at_start" == 1 ]]; then
  release_json=$(cat "$pending_file")
  myapp_json validate release "$name" <<< "$release_json"
  pending_version=$(myapp_json get .version <<< "$release_json")
  pending_digest=$(myapp_json get .digest <<< "$release_json")
  committed_state=$(myapp_ssh prod cat "/mnt/apps-my/$name/state/deployment.json" 2>/dev/null || true)
  if [[ "$(myapp_json get .version --empty <<< "$committed_state" 2>/dev/null || true)" == "$pending_version" && \
        "$(myapp_json get .digest --empty <<< "$committed_state" 2>/dev/null || true)" == "$pending_digest" ]]; then
    if [[ "$(myapp_json get .caddy_reload_pending --empty <<< "$committed_state" 2>/dev/null || true)" == true ]]; then
      pending_state_matches=1
    else
      rm -f "$pending_file"
      pending_at_start=0
      if [[ -z "$version" || "$version" == "$pending_version" ]]; then
        printf 'Production already has %s %s; deployment is complete\n' "$name" "$pending_version"
        exit 0
      fi
    fi
  fi
fi
if [[ "$pending_state_matches" == 1 ]]; then
  caddy_reload_pending=1
  post_deploy_verification_started=1
fi

if [[ "$pending_at_start" == 1 ]]; then
  pending_keep_dev=$(myapp_json get .keep_dev --empty <<< "$release_json")
  pending_preserve=$(jq -r '.preserve_prod_config // false' <<< "$release_json")
  case "$pending_preserve" in
    true) pending_preserve=1 ;;
    false) pending_preserve=0 ;;
    *) printf 'Invalid pending configuration policy\n' >&2; exit 1 ;;
  esac
  [[ "$preserve_prod_config_arg" == 0 || "$preserve_prod_config" == "$pending_preserve" ]] || {
    printf 'Pending configuration policy is frozen\n' >&2; exit 1;
  }
  preserve_prod_config=$pending_preserve
  case "$pending_keep_dev" in
    true) pending_keep_dev=1 ;;
    false|'') pending_keep_dev=0 ;;
    *) printf 'Pending deployment has an invalid keep-dev choice\n' >&2; exit 1 ;;
  esac
  if [[ "$keep_dev_arg" == 1 && "$keep_dev" != "$pending_keep_dev" ]]; then
    printf 'Pending deployment keep-dev choice is frozen\n' >&2
    exit 1
  fi
  keep_dev=$pending_keep_dev
  backup_dir=$(myapp_json get .backup_dir --empty <<< "$release_json")
  MYAPP_CADDY_ORIGINAL=$(myapp_json get .caddy_original --empty <<< "$release_json")
  myapp_validate_pending_paths "$name" deploy "$backup_dir" "$MYAPP_CADDY_ORIGINAL" || exit 1
  export MYAPP_CADDY_ORIGINAL
  if [[ -n "$version" && "$version" != "$(myapp_json get .version <<< "$release_json")" ]]; then
    printf 'Pending deployment is for a different version\n' >&2
    exit 1
  fi
else
  release_options=()
  [[ "$preserve_prod_config" == 0 ]] || release_options+=(--preserve-prod-config)
  inspection=$(bash "$SCRIPT_DIR/inspect-release.sh" "$name" "$version" "${release_options[@]}")
  resolved_version=$(myapp_json get .version <<< "$inspection")
  export MYAPP_LATEST_VERSION="$resolved_version"
  export MYAPP_RELEASE_COMMIT="$(myapp_json get .release_commit <<< "$inspection")"
  export MYAPP_RELEASE_TREE="$(myapp_json get .release_tree <<< "$inspection")"
  export MYAPP_VERSION_DIGEST="$(myapp_json get .version_digest <<< "$inspection")"
  export MYAPP_LATEST_DIGEST="$(myapp_json get .latest_digest <<< "$inspection")"
  export MYAPP_VERSION_PLATFORMS="$(myapp_json get .version_platforms <<< "$inspection")"
  export MYAPP_LATEST_PLATFORMS="$(myapp_json get .latest_platforms <<< "$inspection")"
  export MYAPP_RELEASE_PR_JSON="$(jq -c '.release_pr // {}' <<< "$inspection")"
  export MYAPP_IMAGE_PROVENANCE="$(jq -c '.image_provenance // {}' <<< "$inspection")"
  release_json=$(bash "$SCRIPT_DIR/verify-release.sh" "$name" "$resolved_version" "${release_options[@]}")
fi
version=$(myapp_json get .version <<< "$release_json")
digest=$(myapp_json get .digest <<< "$release_json")
dev_port=$(myapp_json get .dev_port --empty <<< "$release_json")
[[ -n "$dev_port" ]] || dev_port=$(myapp_json get .port --empty <<< "$release_json")
[[ "$dev_port" =~ ^[0-9]+$ && "$dev_port" -gt 0 ]] || {
  printf 'Accepted development port is invalid: %s\n' "$dev_port" >&2
  exit 1
}
accepted_commit=$(myapp_json get .accepted_commit --empty <<< "$release_json")
release_commit=$(myapp_json get .release_commit <<< "$release_json")
app_tree=$(myapp_json get .app_tree <<< "$release_json")
accepted_config_sha=$(myapp_json get .config_sha256 <<< "$release_json")
platforms=$(myapp_json get .platforms <<< "$release_json")
health_marker=$(myapp_json get .public_health_marker --empty <<< "$release_json")
root_marker=$(myapp_json get .public_root_marker --empty <<< "$release_json")
root_path=$(myapp_json get .public_root_path --empty <<< "$release_json")
[[ -n "$root_path" ]] || root_path=/
if [[ -n "$health_marker_arg" ]]; then
  [[ -z "$health_marker" || "$health_marker" == "$health_marker_arg" ]] || {
    printf 'Health identity marker differs from the frozen release\n' >&2
    exit 1
  }
  health_marker=$health_marker_arg
fi
if [[ -n "$root_marker_arg" ]]; then
  [[ -z "$root_marker" || "$root_marker" == "$root_marker_arg" ]] || {
    printf 'Root identity marker differs from the frozen release\n' >&2
    exit 1
  }
  root_marker=$root_marker_arg
fi
if [[ -n "$root_path_arg" ]]; then
  [[ "$root_path" == "$root_path_arg" ]] || {
    printf 'Landing path differs from the frozen release\n' >&2
    exit 1
  }
  root_path=$root_path_arg
fi
myapp_validate_root_path "$root_path"
[[ -n "$health_marker" && -n "$root_marker" ]] || {
  printf 'Accepted release lacks public identity markers; accept the dev app with markers before deploying\n' >&2
  exit 1
}
release_json=$(myapp_json set-public-markers "$health_marker" "$root_marker" "$root_path" <<< "$release_json")
release_json=$(jq --argjson preserve "$preserve_prod_config" '.preserve_prod_config = ($preserve == 1)' <<< "$release_json")
if [[ "$keep_dev" == 1 ]]; then
  release_json=$(jq '.keep_dev = true' <<< "$release_json")
else
  release_json=$(jq '.keep_dev = false' <<< "$release_json")
fi

previous=$(myapp_ssh prod cat "/mnt/apps-my/$name/state/deployment.json" 2>/dev/null || true)
if [[ "$pending_at_start" == 1 ]] && ! myapp_ssh prod test -f "$backup_dir/state/deployment.json"; then
  if [[ "$pending_state_matches" == 1 ]]; then
    printf 'Pending deployment is missing the prior-state snapshot; do not resume it\n' >&2
    exit 1
  fi
  myapp_with_lock prod "$name" bash -lc "set -euo pipefail; mkdir -p $backup_dir/state; if [[ -f /mnt/apps-my/$name/state/deployment.json ]]; then cp -p /mnt/apps-my/$name/state/deployment.json $backup_dir/state/deployment.json; fi"
fi
if [[ "$pending_state_matches" == 1 ]]; then
  previous=$(myapp_ssh prod cat "$backup_dir/state/deployment.json" 2>/dev/null || true)
  [[ -n "$previous" ]] || previous='{}'
fi
previous_version=$(myapp_json get .version --empty <<< "$previous" 2>/dev/null || true)
previous_digest=$(myapp_json get .digest --empty <<< "$previous" 2>/dev/null || true)
if [[ -n "$previous_version" && ! "$previous_version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]; then
  printf 'Production deployment record has an invalid previous version\n' >&2
  exit 1
fi
previous_health_marker=$(myapp_json get .public_health_marker --empty <<< "$previous" 2>/dev/null || true)
previous_root_marker=$(myapp_json get .public_root_marker --empty <<< "$previous" 2>/dev/null || true)
previous_root_path=$(myapp_json get .public_root_path --empty <<< "$previous" 2>/dev/null || true)
previous_homarr_status=$(myapp_json get .homarr_sync --empty <<< "$previous" 2>/dev/null || true)
prod_port=$(myapp_json get .prod_port --empty <<< "$release_json")
if [[ -z "$prod_port" ]]; then
  prod_port=$(myapp_json get .prod_port --empty <<< "$previous" 2>/dev/null || true)
fi
if [[ -z "$prod_port" ]]; then
  prod_port=$(myapp_json get .port --empty <<< "$previous" 2>/dev/null || true)
fi
if [[ -z "$prod_port" ]]; then
  prod_port=$(myapp_compose_port prod "$name")
fi
if [[ -z "$prod_port" ]]; then
  prod_port=$(myapp_allocate_port prod 18000 18999)
fi
[[ "$prod_port" =~ ^[0-9]+$ && "$prod_port" -ge 1 && "$prod_port" -le 65535 ]] || {
  printf 'Invalid production MyApp port: %s\n' "$prod_port" >&2
  exit 1
}
release_json=$(myapp_json set-prod-port "$prod_port" <<< "$release_json")
timestamp=$(date -u +%Y%m%dT%H%M%SZ)
if [[ "$pending_at_start" != 1 ]]; then
  backup_dir="/mnt/apps-my/$name/backups/deploy-$timestamp"
fi

if [[ "$preserve_prod_config" == 1 && "$pending_state_matches" == 0 ]]; then
  baseline_digest=$(jq -er '.release_provenance.baseline_digest // empty' <<< "$release_json")
  [[ "$previous_digest" == "$baseline_digest" ]] || { printf 'Production recovery record changed since verification\n' >&2; exit 1; }
  # Image-only recovery uses this exact previously verified image.
  recovery_running_digest=$(myapp_running_digest prod "$name")
  if [[ "$recovery_running_digest" == "$baseline_digest" || "$recovery_running_digest" == *"@$baseline_digest" ]]; then
    :
  elif [[ "$pending_at_start" == 1 ]] && \
      [[ "$recovery_running_digest" == "$digest" || "$recovery_running_digest" == *"@$digest" ]]; then
    post_deploy_verification_started=1
  else
    printf 'Production runtime differs from verified recovery baseline\n' >&2; exit 1;
  fi
fi
if [[ "$pending_at_start" != 1 ]]; then
  myapp_with_all_locks prod "$name" bash -lc "set -euo pipefail; mkdir -p $backup_dir/compose $backup_dir/config $backup_dir/state; if [[ -f /mnt/server/compose/compose.$name.yml ]]; then cp -a /mnt/server/compose/compose.$name.yml $backup_dir/compose/; fi; cp -a /mnt/server/compose/compose.yml $backup_dir/compose/; if [[ -d /mnt/apps-my/$name/config ]]; then cp -a /mnt/apps-my/$name/config/. $backup_dir/config/; fi; if [[ -f /mnt/apps-my/$name/state/deployment.json ]]; then cp -a /mnt/apps-my/$name/state/deployment.json $backup_dir/state/; fi"
fi
mutation_started=1
rollback_on_error() {
  local status=${1:-$?}
  trap - ERR
  if [[ "$post_deploy_verification_started" == 1 ]]; then
    printf 'Post-deployment verification failed; keep the deployment pending for human review\n' >&2
    exit "$status"
  fi
  if [[ "$mutation_started" == 1 ]]; then
    printf 'Deployment failed; restore previous production state for %s\n' "$name" >&2
    restore_config=':'
    if [[ "$preserve_prod_config" == 0 ]]; then
      restore_config="find /mnt/apps-my/$name/config -mindepth 1 -maxdepth 1 -exec rm -rf -- {} +; if [[ -d $backup_dir/config ]]; then cp -a $backup_dir/config/. /mnt/apps-my/$name/config/; fi"
    fi
    myapp_with_lock prod "$name" bash -lc "if [[ -f $backup_dir/state/deployment.json ]]; then mkdir -p /mnt/apps-my/$name/state; cp -a $backup_dir/state/deployment.json /mnt/apps-my/$name/state/deployment.json; else rm -f /mnt/apps-my/$name/state/deployment.json; fi"
    myapp_with_lock prod "$name" bash -lc "set -euo pipefail; cd /mnt/server/compose; if [[ -f $backup_dir/compose/compose.$name.yml ]]; then cp -a $backup_dir/compose/compose.$name.yml /mnt/server/compose/compose.$name.yml; else rm -f /mnt/server/compose/compose.$name.yml; fi; cp -a $backup_dir/compose/compose.yml /mnt/server/compose/compose.yml; $restore_config; services=\$(docker compose --env-file /mnt/server/vm/.env config --services | sed -n '/^$name\\(-.*\\)\\?$/p'); if [[ -n '$previous_version' ]]; then sed -i 's#ghcr.io/daschy/$name:latest#ghcr.io/daschy/$name:'"'$previous_version'"'#g' /mnt/server/compose/compose.$name.yml; docker compose --env-file /mnt/server/vm/.env up -d --no-build --pull never \$services; else docker compose --env-file /mnt/server/vm/.env rm -sf \$services || true; fi; docker compose --env-file /mnt/server/vm/.env config --quiet"
    if [[ -n "${MYAPP_CADDY_ORIGINAL:-}" && -f "$MYAPP_CADDY_ORIGINAL" ]]; then
      cp -a "$MYAPP_CADDY_ORIGINAL" "${MYAPP_CADDYFILE:-/mnt/caddy/Caddyfile}"
    fi
    rm -f "$pending_file"
  fi
  exit "$status"
}
trap rollback_on_error ERR

write_deployment_state() {
  local state_json=$1 quoted_state
  printf -v quoted_state '%q' "$state_json"
  myapp_with_lock prod "$name" bash -lc "set -euo pipefail; mkdir -p /mnt/apps-my/$name/state; state_tmp=\$(mktemp /mnt/apps-my/$name/state/.deployment.json.XXXXXX); printf '%s' $quoted_state > \"\$state_tmp\"; mv -f \"\$state_tmp\" /mnt/apps-my/$name/state/deployment.json"
}

write_pending_release() {
  local pending_json=$1 pending_tmp
  pending_tmp=$(mktemp "$pending_file.tmp.XXXXXX")
  printf '%s\n' "$pending_json" > "$pending_tmp"
  mv -f "$pending_tmp" "$pending_file"
}

if [[ "$preserve_prod_config" == 0 ]]; then
  dev_config_sha=$(myapp_ssh dev bash -lc "tar -C /mnt/apps-my/$name/config -cf - . | sha256sum | awk '{print \$1}'")
  [[ "$dev_config_sha" == "$accepted_config_sha" ]] || { printf 'Dev configuration differs from accepted configuration\n' >&2; rollback_on_error 1; }
fi
if [[ "$preserve_prod_config" == 1 ]]; then
  config_sha=$(myapp_ssh prod bash -lc "set -euo pipefail; tar -C /mnt/apps-my/$name/config -cf - . | sha256sum | awk '{print \$1}'")
  baseline_config_sha=$(myapp_json get .config_sha256 <<< "$previous")
  [[ -n "$baseline_config_sha" && "$config_sha" == "$baseline_config_sha" ]] || {
    printf 'Production configuration differs from verified baseline; stopping without replacing it\n' >&2; rollback_on_error 1;
  }
  printf 'Production configuration and database preserved\n'
else
  config_sha=$(bash "$SCRIPT_DIR/promote-config.sh" "$name")
  [[ "$config_sha" == "$accepted_config_sha" ]] || { printf 'Promoted configuration checksum differs from accepted configuration\n' >&2; rollback_on_error 1; }
fi

temporary_dir=$(mktemp -d)
cleanup() { rm -rf "$temporary_dir"; }
trap cleanup EXIT
myapp_ssh dev bash -lc "cd /mnt/server/workspace && git -c safe.directory=/mnt/server/workspace show '$release_commit:app-$name/compose.template.yml'" > "$temporary_dir/compose.template.yml"
myapp_ssh dev bash -lc "cd /mnt/server/workspace && git -c safe.directory=/mnt/server/workspace show '$release_commit:app-$name/app.yaml'" > "$temporary_dir/app.yaml"
container_port=$(awk -F: '/container_port:/ {gsub(/[[:space:]]/,"",$2); print $2}' "$temporary_dir/app.yaml")
[[ "$container_port" =~ ^[0-9]+$ ]] || { printf 'Invalid release container port\n' >&2; rollback_on_error 1; }
sed -e "s/__APP_NAME__/$name/g" -e 's#__IMAGE__#ghcr.io/daschy/'"$name"':latest#g' -e "s/__HOST_PORT__/$prod_port/g" \
  -e "s/__CONTAINER_PORT__/$container_port/g" \
  -e "s#__RUNTIME_ROOT__#/mnt/apps-my/$name#g" \
  "$temporary_dir/compose.template.yml" > "$temporary_dir/compose.$name.yml"

scp_opts=(
  -q
  -o BatchMode=yes
  -o IdentitiesOnly=yes
  -o StrictHostKeyChecking=yes
  -o "UserKnownHostsFile=${MYAPP_KNOWN_HOSTS:?MYAPP_KNOWN_HOSTS is required}"
  -i "${MYAPP_SSH_KEY:?MYAPP_SSH_KEY is required}"
)
prod_host=$(myapp_host prod)
scp "${scp_opts[@]}" "$temporary_dir/compose.$name.yml" "${MYAPP_SSH_USER:?MYAPP_SSH_USER is required}@$prod_host:/tmp/compose.$name.yml"
myapp_with_all_locks prod "$name" bash -lc "set -euo pipefail; mv /tmp/compose.$name.yml /mnt/server/compose/compose.$name.yml; python3 - '$name' <<'PY'
import pathlib
import sys

name = sys.argv[1]
root = pathlib.Path('/mnt/server/compose/compose.yml')
text = root.read_text()
line = f'  - compose.{name}.yml\\n'
if 'include:\\n' not in text:
    text = 'include:\\n' + line + text
elif line not in text:
    text = text.replace('include:\\n', 'include:\\n' + line, 1)
root.write_text(text)
PY
docker compose --env-file /mnt/server/vm/.env config --quiet"

mapfile -t app_services < <(myapp_services prod "$name")
(( ${#app_services[@]} > 0 )) || { printf 'No services found for MyApp: %s\n' "$name" >&2; rollback_on_error 1; }
myapp_login_registry prod
myapp_compose_locked prod "$name" pull "${app_services[@]}"
myapp_compose_locked prod "$name" up -d --no-build --pull never "${app_services[@]}"
running_digest=$(myapp_running_digest prod "$name")
[[ "$running_digest" == *"@$digest" || "$running_digest" == "$digest" ]] || {
  printf 'Running digest mismatch: expected %s got %s\n' "$digest" "$running_digest" >&2
  rollback_on_error 1
}
myapp_wait_health prod "$name"
if [[ "$preserve_prod_config" == 1 ]]; then
  actual_config_sha=$(myapp_ssh prod bash -lc "set -euo pipefail; tar -C /mnt/apps-my/$name/config -cf - . | sha256sum | awk '{print \$1}'")
  [[ "$actual_config_sha" == "$config_sha" ]] || { printf 'Production configuration changed during image-only rollout\n' >&2; rollback_on_error 1; }
fi
homarr_status=unchanged
if [[ -z "$previous_version" || -z "$previous_homarr_status" || "$previous_homarr_status" == pending ]]; then
  if bash "$SCRIPT_DIR/homarr-sync.sh" add "$name"; then
    homarr_status=complete
  else
    homarr_status=pending
    printf 'Homarr sync pending; continuing deployment\n' >&2
  fi
fi

state=$(myapp_json make state \
  --name "$name" --version "$version" --accepted "$accepted_commit" \
  --release "$release_commit" --tree "$app_tree" \
  --image "ghcr.io/daschy/$name:latest" --digest "$digest" \
  --deployed "$(date -u +%Y-%m-%dT%H:%M:%SZ)" --config "$config_sha" \
  --platforms "$platforms" --dev-port "$dev_port" --prod-port "$prod_port" \
  --previous-version "${previous_version:-}" --previous-digest "${previous_digest:-}" \
  --public-health-marker "$health_marker" --public-root-marker "$root_marker" \
  --public-root-path "$root_path" --previous-public-root-path "${previous_root_path:-}" \
  --previous-public-health-marker "${previous_health_marker:-}" \
  --previous-public-root-marker "${previous_root_marker:-}" --homarr-status "$homarr_status")

state=$(jq --argjson release "$release_json" '.accepted_commit = $release.accepted_commit | if $release.release_provenance then .release_provenance = $release.release_provenance else . end' <<< "$state")
MYAPP_CADDYFILE_PATH=${MYAPP_CADDYFILE:-/mnt/caddy/Caddyfile}
if [[ -n "$(myapp_json get .caddy_original --empty <<< "$release_json")" ]]; then
  MYAPP_CADDY_ORIGINAL=$(myapp_json get .caddy_original <<< "$release_json")
  [[ -f "$MYAPP_CADDY_ORIGINAL" ]] || { printf 'Frozen Caddy snapshot is missing\n' >&2; exit 1; }
else
  MYAPP_CADDY_ORIGINAL="/opt/data/myapp-caddy-original-$name-$timestamp"
  cp -a "$MYAPP_CADDYFILE_PATH" "$MYAPP_CADDY_ORIGINAL"
fi
export MYAPP_CADDY_ORIGINAL
MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" \
  python3 "$SCRIPT_DIR/caddy-routes.py" ensure "$name" prod "$prod_host" "$prod_port" >/tmp/myapp-caddy-result
if [[ "$keep_dev" == 1 ]]; then
  MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" \
    python3 "$SCRIPT_DIR/caddy-routes.py" ensure "$name" dev "$(myapp_host dev)" "$dev_port" >/tmp/myapp-caddy-dev-result
else
  MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" \
    python3 "$SCRIPT_DIR/caddy-routes.py" remove "$name" dev >/tmp/myapp-caddy-dev-result
fi
MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" myapp_validate_caddy || { printf 'Caddy validation failed; route file restored by rollback\n' >&2; rollback_on_error 1; }
if rg -q '"changed": true' /tmp/myapp-caddy-result /tmp/myapp-caddy-dev-result; then
  diff -u "$MYAPP_CADDY_ORIGINAL" "$MYAPP_CADDYFILE_PATH" || true
  pending_json=$(myapp_json set-caddy "$MYAPP_CADDY_ORIGINAL" "$backup_dir" <<< "$release_json")
  write_pending_release "$pending_json"
  caddy_reload_pending=1
  if [[ "$pending_at_start" == 1 ]]; then
    state=$(jq '.caddy_reload_pending = true' <<< "$state")
    write_deployment_state "$state"
    printf 'Caddy changed during deployment resume; reload host Caddy again, then resume the same release with --confirm-caddy-reload\n' >&2
    exit 75
  fi
fi
if [[ "$caddy_reload_pending" == 1 ]]; then
  state=$(jq '.caddy_reload_pending = true' <<< "$state")
  write_deployment_state "$state"
  if [[ "$confirm_caddy_reload" != 1 ]]; then
    printf 'awaiting-caddy-reload: reload host Caddy, then rerun deploy %s %s --confirm-caddy-reload\n' "$name" "$version" >&2
    exit 75
  fi
fi
if [[ "$caddy_reload_pending" == 1 && "$confirm_caddy_reload" == 1 ]]; then
  post_deploy_verification_started=1
fi
caddy_host=${MYAPP_CADDY_HOST:-192.168.0.10}
dns_answer=$(getent ahostsv4 "$name.lab.ertola.com" | awk 'NR == 1 {print $1}')
[[ "$dns_answer" == "$caddy_host" ]] || { printf 'Unexpected DNS answer: %s\n' "$dns_answer" >&2; rollback_on_error 1; }
if [[ ! -e "$pending_file" ]]; then
  pending_json=$(myapp_json set-caddy "$MYAPP_CADDY_ORIGINAL" "$backup_dir" <<< "$release_json")
  write_pending_release "$pending_json"
fi
post_deploy_verification_started=1
myapp_verify_public "$name" prod "$health_marker" "$root_marker" "$root_path"

state=$(jq '.caddy_reload_pending = false' <<< "$state")
write_deployment_state "$state"
mutation_started=0
rm -f "$pending_file"
printf 'Production: deployed %s %s digest=%s\n' "$name" "$version" "$digest"
printf 'Homarr sync: %s\n' "$homarr_status"
flock -u 9
flock -u 8
if [[ "$keep_dev" == 1 ]]; then
  printf 'Dev: preserved\n'
elif bash "$SCRIPT_DIR/cleanup-dev.sh" "$name"; then
  printf 'Dev cleanup: complete\n'
else
  printf 'Dev cleanup: pending\n'
fi
