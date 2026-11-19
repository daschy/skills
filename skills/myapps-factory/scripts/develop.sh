#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

unset MYAPP_CADDY_RELOADED

name=${1:-}
shift || true
branch=''
confirm_caddy_reload=0
prepare_only=0
health_marker_arg=''
root_marker_arg=''
root_path_arg=''
while (($#)); do
  case "$1" in
    --confirm-caddy-reload) confirm_caddy_reload=1 ;;
    --prepare-only) prepare_only=1 ;;
    --branch) branch=${2:?missing value for --branch}; shift ;;
    --health-marker) health_marker_arg=${2:?missing value for --health-marker}; shift ;;
    --root-marker) root_marker_arg=${2:?missing value for --root-marker}; shift ;;
    --root-path) root_path_arg=${2:?missing value for --root-path}; shift ;;
    *) printf 'Unknown develop option: %s\n' "$1" >&2; exit 2 ;;
  esac
  shift
done
myapp_validate_name "$name"
[[ -n "$branch" ]] || {
  printf 'Pass --branch using the branch recorded in the Project 7 story\n' >&2
  exit 2
}
if [[ ! "$branch" =~ ^(feature|fix)/myapp-${name}-[0-9]+-[a-z0-9]+(-[a-z0-9]+)*$ ]]; then
  printf 'Branch must be the feature/fix branch recorded in the Project 7 story: %s\n' "$branch" >&2
  exit 2
fi
myapp_take_local_lock "$name"
myapp_take_shared_lock
dev_host=$(myapp_host dev)
myapp_ssh dev true >/dev/null
candidate_pending_file="/opt/data/myapp-dev-pending-$name.json"
caddy_pending_file="/opt/data/myapp-caddy-pending-$name-dev"
pending_caddy_at_start=0
[[ ! -e "$caddy_pending_file" ]] || pending_caddy_at_start=1
if [[ "$confirm_caddy_reload" == 1 && "$pending_caddy_at_start" == 0 ]]; then
  printf 'No pending dev Caddy reload exists for %s; acknowledgement rejected\n' "$name" >&2
  exit 1
fi
pending_json=''
pending_dev_port=''
if [[ -f "$candidate_pending_file" ]]; then
  pending_json=$(cat "$candidate_pending_file")
  myapp_json validate candidate "$name" <<< "$pending_json"
  pending_branch=$(myapp_json get .branch --empty <<< "$pending_json")
  [[ "$pending_branch" == "$branch" ]] || {
    printf 'Pending development candidate belongs to a different branch; do not resume it\n' >&2
    exit 1
  }
  pending_dev_port=$(myapp_json get .dev_port --empty <<< "$pending_json")
  [[ -n "$pending_dev_port" ]] || pending_dev_port=$(myapp_json get .port --empty <<< "$pending_json")
fi
health_marker=$(myapp_json get .public_health_marker --empty <<< "$pending_json" 2>/dev/null || true)
root_marker=$(myapp_json get .public_root_marker --empty <<< "$pending_json" 2>/dev/null || true)
pending_root_path=$(myapp_json get .public_root_path --empty <<< "$pending_json" 2>/dev/null || true)
root_path=$pending_root_path
[[ -n "$root_path" ]] || root_path=/
if [[ -n "$health_marker_arg" ]]; then
  [[ -z "$health_marker" || "$health_marker" == "$health_marker_arg" ]] || {
    printf 'Health identity marker differs from the pending development candidate\n' >&2
    exit 1
  }
  health_marker=$health_marker_arg
fi
if [[ -n "$root_marker_arg" ]]; then
  [[ -z "$root_marker" || "$root_marker" == "$root_marker_arg" ]] || {
    printf 'Root identity marker differs from the pending development candidate\n' >&2
    exit 1
  }
  root_marker=$root_marker_arg
fi
if [[ -n "$root_path_arg" ]]; then
  [[ -z "$pending_root_path" || "$pending_root_path" == "$root_path_arg" ]] || {
    printf 'Landing path differs from the pending development candidate\n' >&2
    exit 1
  }
  root_path=$root_path_arg
fi
myapp_validate_root_path "$root_path"
[[ -n "$health_marker" && -n "$root_marker" ]] || {
  printf 'Expected public health and root identity markers are required on first development deploy\n' >&2
  exit 2
}

bash "$SCRIPT_DIR/dev-git.sh" --repo /mnt/server/workspace -- git fetch origin >/dev/null
myapp_with_all_locks dev "$name" bash -lc "set -euo pipefail; cd /mnt/server/workspace; if git show-ref --verify --quiet refs/heads/$branch && git show-ref --verify --quiet refs/remotes/origin/$branch; then [[ -z \"\$(git status --porcelain)\" ]] || { printf 'Local development checkout is dirty; reconcile it before refreshing the PR branch\\n' >&2; exit 1; }; git switch $branch; git merge --ff-only origin/$branch; fi"
remote_setup="set -euo pipefail; cd /mnt/server/workspace; branch=$branch; if git show-ref --verify --quiet refs/heads/\$branch; then git switch \"\$branch\"; elif git show-ref --verify --quiet refs/remotes/origin/\$branch; then git switch -c \"\$branch\" \"origin/\$branch\"; else git switch -c \"\$branch\" origin/main; fi; base_commit=\$(git rev-parse origin/main); if git cat-file -e \"\$base_commit:app-$name/VERSION\" 2>/dev/null; then base_version=\$(git show \"\$base_commit:app-$name/VERSION\" | tr -d '[:space:]'); current_version=\$(tr -d '[:space:]' < app-$name/VERSION); if [[ \"\$current_version\" == \"\$base_version\" ]]; then IFS=. read -r major minor patch <<< \"\$current_version\"; printf '%s.%s.%s\\n' \"\$major\" \"\$minor\" \"\$((patch + 1))\" > app-$name/VERSION; fi; fi; bash .agents/skills/myapps-factory/scripts/validate-app.sh $name \"\$base_commit\"; version=\$(tr -d '[:space:]' < app-$name/VERSION); bash app-$name/pipeline/test.sh; git add app-$name; if ! git diff --cached --quiet; then git commit -m \"feat($name): update development candidate\"; fi; [[ -z \"\$(git status --porcelain)\" ]]; commit=\$(git rev-parse HEAD); tree=\$(git rev-parse HEAD:app-$name); printf 'validated VERSION=%s commit=%s tree=%s\\n' \"\$version\" \"\$commit\" \"\$tree\"; mkdir -p /mnt/apps-my/$name/config /mnt/apps-my/$name/data /mnt/apps-my/$name/logs /mnt/apps-my/$name/backups /mnt/apps-my/$name/state"
myapp_with_all_locks dev "$name" bash -lc "$remote_setup"
bash "$SCRIPT_DIR/dev-git.sh" --repo /mnt/server/workspace -- git push --set-upstream origin "$branch" >/dev/null
app_repo=daschy/server-myapps
candidate_commit=$(myapp_ssh dev bash -lc 'cd /mnt/server/workspace && git rev-parse HEAD')
candidate_tree=$(myapp_ssh dev bash -lc "cd /mnt/server/workspace && git rev-parse HEAD:app-$name")
pr=$(myapp_ensure_development_pr "$app_repo" "$name" "$branch" "$candidate_commit")
pr_number=$(jq -r '.number' <<< "$pr")
printf 'Verified normal development PR #%s at %s\n' "$pr_number" "$candidate_commit"
if [[ -n "$pending_json" ]]; then
  current_commit=$candidate_commit
  current_tree=$candidate_tree
  [[ "$current_commit" == "$(myapp_json get .commit <<< "$pending_json")" && "$current_tree" == "$(myapp_json get .tree <<< "$pending_json")" ]] || {
    printf 'Pending development candidate changed; re-accept is required\n' >&2
    exit 1
  }
fi
if [[ "$prepare_only" == 1 ]]; then
  printf 'QA handoff pending for PR #%s at %s; dev deployment not started\n' "$pr_number" "$candidate_commit"
  exit 0
fi

dev_port="$pending_dev_port"
if [[ -z "$dev_port" ]]; then
  dev_port=$(myapp_allocate_port dev 18000 18999)
fi
[[ "$dev_port" =~ ^[0-9]+$ && "$dev_port" -ge 18000 && "$dev_port" -le 18999 ]] || {
  printf 'Invalid dev MyApp port: %s\n' "$dev_port" >&2
  exit 1
}

remote_render="set -euo pipefail; cd /mnt/server/workspace; image=myapp-$name-dev:local; container_port=\$(awk -F: '/container_port:/ {gsub(/[[:space:]]/,\"\",\$2); print \$2}' app-$name/app.yaml); expected_commit=$candidate_commit; commit=\$(git rev-parse HEAD); [[ \"\$commit\" == \"\$expected_commit\" ]] || { printf '%s\\n' 'Dev checkout changed after PR validation' >&2; exit 1; }; tree=\$(git rev-parse HEAD:app-$name); sed -e 's/__APP_NAME__/$name/g' -e \"s/__IMAGE__/\$image/g\" -e \"s/__HOST_PORT__/$dev_port/g\" -e \"s/__CONTAINER_PORT__/\$container_port/g\" -e \"s#__RUNTIME_ROOT__#/mnt/apps-my/$name#g\" app-$name/compose.template.yml > /mnt/server/compose/compose.$name.yml; docker build --label io.ertola.myapp.commit=\"\$commit\" --label io.ertola.myapp.app-tree=\"\$tree\" -t \"\$image\" app-$name; python3 -c 'import pathlib,sys; n=sys.argv[1]; p=pathlib.Path(\"/mnt/server/compose/compose.yml\"); t=p.read_text(); l=f\"  - compose.{n}.yml\\n\"; p.write_text(t if l in t else (\"include:\\n\"+l+t if \"include:\\n\" not in t else t.replace(\"include:\\n\",\"include:\\n\"+l,1)))' $name; dev_override=/mnt/server/compose/compose.$name.dev.yml; compose_files=(-f /mnt/server/compose/compose.yml); if [[ -f app-$name/compose.dev.template.yml ]]; then sed -e 's/__APP_NAME__/$name/g' app-$name/compose.dev.template.yml > \"\$dev_override\"; compose_files+=(-f \"\$dev_override\"); else rm -f -- \"\$dev_override\"; fi; base_services=\$(docker compose --env-file /mnt/server/vm/.env -f /mnt/server/compose/compose.yml config --services | sort); dev_services=\$(docker compose --env-file /mnt/server/vm/.env \"\${compose_files[@]}\" config --services | sort); [[ \"\$base_services\" == \"\$dev_services\" ]] || { printf 'Dev Compose override may not add or remove services\\n' >&2; exit 1; }; docker compose --env-file /mnt/server/vm/.env \"\${compose_files[@]}\" config --quiet"
myapp_with_all_locks dev "$name" bash -lc "$remote_render"
mapfile -t app_services < <(myapp_services dev "$name")
(( ${#app_services[@]} > 0 )) || { printf 'No services found for MyApp: %s\n' "$name" >&2; exit 1; }
candidate_commit_before_start=$(myapp_ssh dev bash -lc 'cd /mnt/server/workspace && git rev-parse HEAD')
candidate_tree_before_start=$(myapp_ssh dev bash -lc "cd /mnt/server/workspace && git rev-parse HEAD:app-$name")
[[ "$candidate_commit_before_start" == "$candidate_commit" && "$candidate_tree_before_start" == "$candidate_tree" ]] || {
  printf 'Dev checkout changed after candidate validation; refusing to start it\n' >&2
  exit 1
}
compose_args=(-f /mnt/server/compose/compose.yml)
dev_override_state=$(myapp_ssh dev bash -lc "if [[ -f /mnt/server/compose/compose.$name.dev.yml ]]; then printf present; else printf absent; fi")
case "$dev_override_state" in
  present) compose_args+=(-f "/mnt/server/compose/compose.$name.dev.yml") ;;
  absent) ;;
  *) printf 'Unexpected dev override status: %s\n' "$dev_override_state" >&2; exit 1 ;;
esac
myapp_compose_locked dev "$name" "${compose_args[@]}" up -d --no-build --pull never "${app_services[@]}"
MYAPP_CADDYFILE_PATH=${MYAPP_CADDYFILE:-/mnt/caddy/Caddyfile}
route_result=$(MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" \
  python3 "$SCRIPT_DIR/caddy-routes.py" set "$name" dev "$dev_host" "$dev_port")
printf '%s\n' "$route_result"
if ! MYAPP_CADDYFILE="$MYAPP_CADDYFILE_PATH" myapp_validate_caddy; then
  [[ ! -f "$MYAPP_CADDYFILE_PATH.bak" ]] || cp -a "$MYAPP_CADDYFILE_PATH.bak" "$MYAPP_CADDYFILE_PATH"
  printf 'Caddy validation failed; route restored\n' >&2
  exit 1
fi
if rg -q '"changed": true' <<< "$route_result"; then
  diff -u "$MYAPP_CADDYFILE_PATH.bak" "$MYAPP_CADDYFILE_PATH" || true
  candidate_commit=$(myapp_ssh dev bash -lc 'cd /mnt/server/workspace && git rev-parse HEAD')
  candidate_tree=$(myapp_ssh dev bash -lc "cd /mnt/server/workspace && git rev-parse HEAD:app-$name")
  pending_json=$(myapp_json make candidate \
    --name "$name" --branch "$branch" --commit "$candidate_commit" --tree "$candidate_tree" \
    --image "myapp-$name-dev:local" --dev-port "$dev_port" \
    --public-health-marker "$health_marker" --public-root-marker "$root_marker" \
    --public-root-path "$root_path")
  pending_tmp=$(mktemp "$candidate_pending_file.tmp.XXXXXX")
  printf '%s\n' "$pending_json" > "$pending_tmp"
  mv -f "$pending_tmp" "$candidate_pending_file"
  : > "$caddy_pending_file"
  if [[ "$pending_caddy_at_start" == 1 ]]; then
    printf 'Caddy changed during development resume; reload host Caddy again, then resume the same candidate with --confirm-caddy-reload\n' >&2
    exit 75
  fi
fi
if [[ -e "$caddy_pending_file" && "$confirm_caddy_reload" != 1 ]]; then
  printf 'awaiting-caddy-reload: reload host Caddy, then resume develop %s --confirm-caddy-reload\n' "$name" >&2
  exit 75
fi
myapp_wait_health dev "$name"
myapp_verify_public "$name" dev "$health_marker" "$root_marker" "$root_path"
if [[ -e "$caddy_pending_file" ]]; then
  rm -f "$caddy_pending_file" "$candidate_pending_file"
fi
printf 'Development instance ready: %s-dev.lab.ertola.com:%s\n' "$name" "$dev_port"
