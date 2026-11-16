#!/usr/bin/env bash
set -euo pipefail

MYAPP_SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
export GH_TOKEN=${GH_TOKEN:-${GITHUB_TOKEN:-}}

myapp_json() {
  python3 "$MYAPP_SCRIPT_DIR/json-helper.py" "$@"
}

myapp_validate_name() {
  local name=${1:-}
  [[ "$name" =~ ^[a-z][a-z0-9-]{0,31}$ ]] || {
    printf 'Invalid MyApp name: %s\n' "$name" >&2
    return 1
  }
  case "$name" in
    caddy|pihole|homarr|workspace|myapps|server)
      printf 'Reserved MyApp name: %s\n' "$name" >&2
      return 1
      ;;
  esac
}

myapp_ensure_development_pr() {
  local repo=${1:-}
  local name=${2:-}
  local branch=${3:-}
  local candidate_commit=${4:-}
  local pull_requests pr_number pr_url pr count

  myapp_validate_name "$name"
  [[ "$repo" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || {
    printf 'Invalid development PR repository: %s\n' "$repo" >&2
    return 2
  }
  [[ -n "$branch" ]] || { printf 'Development PR branch is required\n' >&2; return 2; }
  [[ "$candidate_commit" =~ ^[0-9a-f]{40}$ ]] || {
    printf 'Invalid development candidate commit: %s\n' "$candidate_commit" >&2
    return 2
  }

  pull_requests=$(gh pr list --repo "$repo" --state open --head "$branch" --json number) || return $?
  count=$(jq 'length' <<< "$pull_requests") || return 1
  case "$count" in
    0)
      pr_url=$(gh pr create --repo "$repo" --head "daschy:$branch" --base main \
        --title "[myapp:$name] Development candidate" \
        --body "Development candidate for app-$name. Review and test before merging.") || return $?
      pr_number=${pr_url##*/}
      [[ "$pr_number" =~ ^[0-9]+$ ]] || {
        printf 'GitHub did not return a PR number for the development candidate\n' >&2
        return 1
      }
      ;;
    1)
      pr_number=$(jq -r '.[0].number // empty' <<< "$pull_requests")
      [[ "$pr_number" =~ ^[0-9]+$ ]] || {
        printf 'Open development PR is missing its number\n' >&2
        return 1
      }
      ;;
    *)
      printf 'Multiple open PRs exist for development branch %s; refusing to choose\n' "$branch" >&2
      return 1
      ;;
  esac

  pr=$(gh pr view "$pr_number" --repo "$repo" \
    --json number,state,headRefName,baseRefName,headRefOid,isDraft,changedFiles,files) || return $?
  if ! jq -e --arg name "$name" --arg branch "$branch" --arg commit "$candidate_commit" \
      '.state == "OPEN" and .isDraft == false and .headRefName == $branch and
       .baseRefName == "main" and .headRefOid == $commit and
       .changedFiles == (.files | length) and (.files | length > 0) and
       all(.files[]; (.path | type == "string") and
         (.path | startswith("app-" + $name + "/")))' \
      <<< "$pr" >/dev/null; then
    printf 'Development PR does not match the open, normal, exact candidate for app-%s\n' "$name" >&2
    return 1
  fi
  printf '%s\n' "$pr"
}

myapp_validate_root_path() {
  local path=${1:-}
  [[ "$path" == /* && "$path" != *[[:space:]]* && "$path" != *'?'* && "$path" != *'#'* ]] || {
    printf 'Invalid public landing path: %s\n' "$path" >&2
    return 2
  }
  case "$path" in
    *'/../'*|'/..'|*/..) printf 'Invalid public landing path: %s\n' "$path" >&2; return 2 ;;
  esac
}

myapp_validate_pending_paths() {
  local name=${1:-} operation=${2:-} backup_dir=${3:-} caddy_original=${4:-}
  local backup_pattern caddy_pattern caddy_suffix backup_stamp caddy_stamp
  myapp_validate_name "$name" || return 1
  case "$operation" in
    deploy) caddy_suffix="myapp-caddy-original-$name-" ;;
    rollback) caddy_suffix="myapp-caddy-original-$name-rollback-" ;;
    *) printf 'Unknown pending operation: %s\n' "$operation" >&2; return 2 ;;
  esac
  backup_pattern="^/mnt/apps-my/${name}/backups/${operation}-([0-9]{8}T[0-9]{6}Z)$"
  [[ "$backup_dir" =~ $backup_pattern ]] || {
    printf 'Pending %s has an invalid backup path\n' "$operation" >&2
    return 1
  }
  backup_stamp=${BASH_REMATCH[1]}
  caddy_pattern="^/opt/data/${caddy_suffix}([0-9]{8}T[0-9]{6}Z)$"
  [[ "$caddy_original" =~ $caddy_pattern ]] || {
    printf 'Pending %s has an invalid Caddy snapshot path\n' "$operation" >&2
    return 1
  }
  caddy_stamp=${BASH_REMATCH[1]}
  [[ -f "$caddy_original" && ! -L "$caddy_original" ]] || {
    printf 'Pending %s has an invalid Caddy snapshot\n' "$operation" >&2
    return 1
  }
  [[ "$backup_stamp" == "$caddy_stamp" ]] || {
    printf 'Pending %s snapshot identities do not match\n' "$operation" >&2
    return 1
  }
}

myapp_host() {
  case "${1:-}" in
    dev) printf '%s\n' "${MYAPP_DEV_HOST:?MYAPP_DEV_HOST is required}" ;;
    prod) printf '%s\n' "${MYAPP_PROD_HOST:?MYAPP_PROD_HOST is required}" ;;
    *) printf 'Unknown MyApp environment: %s\n' "${1:-}" >&2; return 2 ;;
  esac
}

myapp_compose_port() {
  local environment=${1:-}
  local name=${2:-}
  myapp_validate_name "$name"
  myapp_ssh "$environment" awk -F: '/- "[0-9]+:/ {gsub(/[^0-9]/, "", $1); print $1; exit}' \
    "/mnt/server/compose/compose.$name.yml" 2>/dev/null || true
}

myapp_used_ports() {
  local environment=${1:-}
  myapp_ssh "$environment" python3 -c '
import glob, pathlib, re, subprocess
ports = set()
for name in glob.glob("/mnt/server/compose/compose.*.yml"):
    text = pathlib.Path(name).read_text()
    ports.update(re.findall(r"(?<![0-9])([0-9]{1,5}):[0-9]{1,5}(?![0-9])", text))
result = subprocess.run(["ss", "-ltnH"], text=True, capture_output=True, check=True)
for line in result.stdout.splitlines():
    fields = line.split()
    if len(fields) < 4:
        raise RuntimeError("Unexpected listener output")
    ports.add(fields[3].rsplit(":", 1)[-1])
print("\n".join(sorted(ports)))
'
}

myapp_allocate_port() {
  local environment=${1:-}
  local start=${2:-0}
  local end=${3:-0}
  [[ "$start" =~ ^[0-9]+$ && "$end" =~ ^[0-9]+$ && "$start" -le "$end" ]] || {
    printf 'Invalid port range: %s-%s\n' "$start" "$end" >&2
    return 2
  }
  local used_ports candidate
  used_ports=$(myapp_used_ports "$environment") || return $?
  for candidate in $(seq "$start" "$end"); do
    if ! printf '%s\n' "$used_ports" | rg -q -- "(^|[^0-9])${candidate}([^0-9]|$)"; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  printf 'No free MyApp port in %s-%s on %s\n' "$start" "$end" "$environment" >&2
  return 1
}

myapp_ssh() {
  local environment=${1:-}
  shift || true
  [[ $# -gt 0 ]] || { printf 'myapp_ssh requires a remote command\n' >&2; return 2; }
  local host remote_command
  host=$(myapp_host "$environment")
  printf -v remote_command '%q ' "$@"
  ssh -o BatchMode=yes \
    -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=yes \
    -o "UserKnownHostsFile=${MYAPP_KNOWN_HOSTS:?MYAPP_KNOWN_HOSTS is required}" \
    -i "${MYAPP_SSH_KEY:?MYAPP_SSH_KEY is required}" \
    "${MYAPP_SSH_USER:?MYAPP_SSH_USER is required}@$host" "$remote_command"
}

myapp_with_lock() {
  local environment=${1:-}
  local name=${2:-}
  shift 2 || true
  myapp_validate_name "$name"
  [[ $# -gt 0 ]] || { printf 'myapp_with_lock requires a command\n' >&2; return 2; }
  if [[ "${1:-}" == bash && "${2:-}" == -lc && "${3:-}" == *'docker compose'* && "${3:-}" != *'cd /mnt/server/compose'* ]]; then
    set -- bash -lc "cd /mnt/server/compose; ${3}"
  fi
  local escaped_command remote_script
  printf -v escaped_command '%q ' "$@"
  remote_script="set -euo pipefail; lock_dir=/run/lock/myapps; [[ -d \"\$lock_dir\" && -w \"\$lock_dir\" ]] || { printf 'MyApps lock directory is unavailable\\n' >&2; exit 1; }; exec 9>\"\$lock_dir/$name.lock\"; flock -n 9 || { printf 'MyApp busy: $name\\n' >&2; exit 75; }; exec 8>\"\$lock_dir/shared.lock\"; flock -n 8 || { printf 'Shared MyApp state busy\\n' >&2; exit 75; }; $escaped_command"
  myapp_ssh "$environment" bash -lc "$remote_script"
}

myapp_with_all_locks() {
  myapp_with_lock "$@"
}

myapp_ssh_reverse() {
  local environment=$1
  local forward_spec=$2
  shift 2 || true
  [[ $# -gt 0 ]] || { printf 'myapp_ssh_reverse requires a remote command\n' >&2; return 2; }
  [[ "$forward_spec" =~ ^127\.0\.0\.1:[0-9]+:127\.0\.0\.1:[0-9]+$ ]] || {
    printf 'Invalid reverse-forward specification\n' >&2
    return 2
  }
  local host remote_command
  host=$(myapp_host "$environment")
  printf -v remote_command '%q ' "$@"
  ssh -o BatchMode=yes \
    -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=yes \
    -o ExitOnForwardFailure=yes \
    -o "UserKnownHostsFile=$MYAPP_KNOWN_HOSTS" \
    -R "$forward_spec" \
    -i "$MYAPP_SSH_KEY" \
    "$MYAPP_SSH_USER@$host" "$remote_command"
}

myapp_take_local_lock() {
  local name=${1:-}
  myapp_validate_name "$name"
  mkdir -p /opt/data
  exec 9>"/opt/data/myapp-$name.lock"
  flock -n 9 || { printf 'MyApp busy: %s\n' "$name" >&2; return 75; }
}

myapp_take_shared_lock() {
  local lock_dir=${MYAPP_LOCAL_LOCK_DIR:-/opt/data}
  mkdir -p "$lock_dir"
  exec 8>"$lock_dir/myapp-shared.lock"
  flock -n 8 || { printf 'Shared MyApp state busy\n' >&2; return 75; }
}

myapp_take_homarr_lock() {
  local lock_dir=${MYAPP_LOCAL_LOCK_DIR:-/opt/data}
  mkdir -p "$lock_dir"
  exec 7>"$lock_dir/myapp-homarr.lock"
  flock -n 7 || { printf 'Homarr update busy\n' >&2; return 75; }
}

myapp_services() {
  local environment=${1:-}
  local name=${2:-}
  myapp_validate_name "$name"
  myapp_ssh "$environment" bash -lc "set -euo pipefail; cd /mnt/server/compose; model=\$(docker compose --env-file /mnt/server/vm/.env config --format json); bad=\$(jq -r --arg name '$name' '.services | to_entries[] | select(.key == \$name or (.key | startswith(\$name + \"-\"))) | select((.value.labels[\"com.ertola.myapp\"] // \"\") != \$name) | .key' <<< \"\$model\"); [[ -z \"\$bad\" ]] || { printf 'Unowned services match MyApp prefix: %s\\n' \"\$bad\" >&2; exit 1; }; jq -r --arg name '$name' '.services | to_entries[] | select(.key == \$name or (.key | startswith(\$name + \"-\"))) | select((.value.labels[\"com.ertola.myapp\"] // \"\") == \$name) | .key' <<< \"\$model\""
}

myapp_validate_compose() {
  local environment=${1:-}
  myapp_ssh "$environment" bash -lc 'cd /mnt/server/compose && docker compose --env-file /mnt/server/vm/.env config --quiet'
}

myapp_validate_caddy() {
  local caddy_image=${MYAPP_CADDY_IMAGE:?MYAPP_CADDY_IMAGE must be a reviewed local Caddy image reference}
  local caddy_file=${MYAPP_CADDYFILE:-/mnt/caddy/Caddyfile}
  local caddy_dir caddy_name
  caddy_dir=$(dirname "$caddy_file")
  caddy_name=$(basename "$caddy_file")
  docker image inspect "$caddy_image" >/dev/null 2>&1 || {
    printf 'Caddy validator image is not present locally: %s\n' "$caddy_image" >&2
    return 1
  }
  docker run --rm \
    --pull never \
    -v "$caddy_dir:/work:ro" \
    --env 'ACME_EMAIL=syntax-only@example.invalid' \
    --env 'DOMAIN=example.invalid' \
    --env 'CLOUDFLARE_API_TOKEN=syntax-only-token' \
    "$caddy_image" \
    caddy adapt --config "/work/$caddy_name" --adapter caddyfile >/dev/null
}

myapp_login_registry() {
  local environment=${1:-}
  [[ "$environment" == prod ]] || { printf 'GHCR login is restricted to prod\n' >&2; return 2; }
  myapp_ssh prod bash -lc 'set -euo pipefail; set -a; source /mnt/server/vm/.env; set +a; [[ -n "${GHCR_USERNAME:-}" && -n "${GHCR_READ_TOKEN:-}" ]] || { printf "GHCR credentials are required in /mnt/server/vm/.env\\n" >&2; exit 1; }; printf "%s" "$GHCR_READ_TOKEN" | docker login ghcr.io --username "$GHCR_USERNAME" --password-stdin >/dev/null'
}

myapp_compose() {
  local environment=${1:-}
  shift || true
  [[ $# -gt 0 ]] || { printf 'myapp_compose requires arguments\n' >&2; return 2; }
  local compose_command
  printf -v compose_command '%q ' "$@"
  myapp_ssh "$environment" bash -lc "cd /mnt/server/compose && docker compose --env-file /mnt/server/vm/.env $compose_command"
}

myapp_compose_locked() {
  local environment=${1:-}
  local name=${2:-}
  shift 2 || true
  myapp_validate_name "$name"
  [[ $# -gt 0 ]] || { printf 'myapp_compose_locked requires arguments\n' >&2; return 2; }
  local compose_command
  printf -v compose_command '%q ' "$@"
  myapp_with_lock "$environment" "$name" bash -lc "cd /mnt/server/compose && docker compose --env-file /mnt/server/vm/.env $compose_command"
}

myapp_running_id() {
  local environment=${1:-}
  local name=${2:-}
  myapp_validate_name "$name"
  myapp_ssh "$environment" bash -lc "cd /mnt/server/compose && docker compose --env-file /mnt/server/vm/.env ps -q '$name'"
}

myapp_running_digest() {
  local environment=${1:-}
  local name=${2:-}
  local container_id image_id digest
  container_id=$(myapp_running_id "$environment" "$name") || return $?
  [[ -n "$container_id" ]] || { printf 'No running primary service: %s\n' "$name" >&2; return 1; }
  image_id=$(myapp_ssh "$environment" docker inspect --format '{{.Image}}' "$container_id") || return $?
  [[ -n "$image_id" ]] || { printf 'Running container has no image identity\n' >&2; return 1; }
  digest=$(myapp_ssh "$environment" docker image inspect --format '{{index .RepoDigests 0}}' "$image_id") || return $?
  [[ -n "$digest" && "$digest" != '<no value>' ]] || {
    printf 'Running image has no registry digest\n' >&2; return 1;
  }
  printf '%s\n' "$digest"
}

myapp_wait_health() {
  local environment=${1:-}
  local name=${2:-}
  myapp_validate_name "$name"
  local sleep_command=${MYAPP_SLEEP_CMD:-sleep}
  local attempt status container_id service all_healthy
  local -a services
  for ((attempt = 1; attempt <= 30; attempt++)); do
    mapfile -t services < <(myapp_services "$environment" "$name" 2>/dev/null || true)
    (( ${#services[@]} > 0 )) || { printf 'No services found for MyApp: %s\n' "$name" >&2; return 1; }
    all_healthy=1
    for service in "${services[@]}"; do
      container_id=$(myapp_ssh "$environment" bash -lc "cd /mnt/server/compose && docker compose --env-file /mnt/server/vm/.env ps -q '$service'" 2>/dev/null || true)
      if [[ -z "$container_id" ]]; then
        all_healthy=0
        continue
      fi
      status=$(myapp_ssh "$environment" docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{else}}no-healthcheck{{end}}' "$container_id" 2>/dev/null || true)
      case "$status" in
        healthy) ;;
        starting) all_healthy=0 ;;
        unhealthy|no-healthcheck) return 1 ;;
        *) all_healthy=0 ;;
      esac
    done
    if (( all_healthy == 1 )); then
      return 0
    fi
    (( attempt < 30 )) && "$sleep_command" 10
  done
  printf 'MyApp did not become healthy within five minutes: %s\n' "$name" >&2
  return 1
}

myapp_verify_public() {
  local name=${1:-}
  local environment=${2:-}
  local health_marker=${3:-}
  local root_marker=${4:-}
  local root_path=${5:-/}
  local host health_body root_body
  myapp_validate_name "$name"
  [[ "$environment" == dev || "$environment" == prod ]] || {
    printf 'Environment must be dev or prod\n' >&2
    return 2
  }
  [[ -n "$health_marker" && -n "$root_marker" ]] || {
    printf 'Expected health and root identity markers are required\n' >&2
    return 2
  }
  myapp_validate_root_path "$root_path" || return $?
  host="$name.lab.ertola.com"
  [[ "$environment" != dev ]] || host="$name-dev.lab.ertola.com"
  health_body=$(curl --fail --silent --show-error --max-time 10 --max-filesize 262144 "https://$host/healthz") || {
    printf 'Public health request failed: %s\n' "$host" >&2
    return 1
  }
  root_body=$(curl --fail --silent --show-error --max-time 10 --max-filesize 1048576 "https://$host$root_path") || {
    printf 'Public app request failed: %s\n' "$host" >&2
    return 1
  }
  [[ "$health_body" == *"$health_marker"* ]] || {
    printf 'Public health response does not match the accepted app identity: %s\n' "$host" >&2
    return 1
  }
  [[ "$root_body" == *"$root_marker"* ]] || {
    printf 'Public landing route does not match the accepted app identity: %s\n' "$host" >&2
    return 1
  }
  printf 'Public app identity verified: %s\n' "$host"
}
