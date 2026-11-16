#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

name=${1:-}
shift || true
health_marker=''
root_marker=''
root_path='/'
while (($#)); do
  case "$1" in
    --health-marker) health_marker=${2:?missing value for --health-marker}; shift 2 ;;
    --root-marker) root_marker=${2:?missing value for --root-marker}; shift 2 ;;
    --root-path) root_path=${2:?missing value for --root-path}; shift 2 ;;
    *) printf 'Unknown acceptance option: %s\n' "$1" >&2; exit 2 ;;
  esac
done
myapp_validate_name "$name"
myapp_take_local_lock "$name"
myapp_take_shared_lock
[[ -n "$health_marker" && -n "$root_marker" ]] || {
  printf 'Expected public health and root identity markers are required\n' >&2
  exit 2
}
myapp_validate_root_path "$root_path"
myapp_ssh dev true >/dev/null
clean_tree=$(myapp_ssh dev bash -lc 'cd /mnt/server/workspace && git -c safe.directory=/mnt/server/workspace status --porcelain')
[[ -z "$clean_tree" ]] || { printf 'Development checkout is dirty; acceptance requires a clean commit\n' >&2; exit 1; }
myapp_wait_health dev "$name"
myapp_verify_public "$name" dev "$health_marker" "$root_marker" "$root_path"

commit=$(myapp_ssh dev bash -lc 'cd /mnt/server/workspace && git -c safe.directory=/mnt/server/workspace rev-parse HEAD')
tree=$(myapp_ssh dev bash -lc "cd /mnt/server/workspace && git -c safe.directory=/mnt/server/workspace rev-parse HEAD:app-$name")
container_id=$(myapp_running_id dev "$name")
image_commit=$(myapp_ssh dev docker inspect --format '{{index .Config.Labels "io.ertola.myapp.commit"}}' "$container_id")
image_tree=$(myapp_ssh dev docker inspect --format '{{index .Config.Labels "io.ertola.myapp.app-tree"}}' "$container_id")
[[ "$image_commit" == "$commit" && "$image_tree" == "$tree" ]] || { printf 'Running dev image provenance does not match checkout\n' >&2; exit 1; }
version=$(myapp_ssh dev bash -lc "tr -d '[:space:]' < /mnt/server/workspace/app-$name/VERSION")
dev_port=$(myapp_ssh dev awk -F: '/- "[0-9]+:/ {gsub(/[^0-9]/, "", $1); print $1; exit}' "/mnt/server/compose/compose.$name.yml")
[[ "$dev_port" =~ ^[0-9]+$ && "$dev_port" -ge 19001 && "$dev_port" -le 19999 ]] || { printf 'Could not determine valid dev port for %s\n' "$name" >&2; exit 1; }
config_sha=$(myapp_ssh dev bash -lc "tar -C /mnt/apps-my/$name/config -cf - . 2>/dev/null | sha256sum | awk '{print \$1}'")
accepted_at=$(date -u +%Y-%m-%dT%H:%M:%SZ)
json=$(myapp_json make acceptance \
  --name "$name" --commit "$commit" --tree "$tree" --version "$version" \
  --config "$config_sha" --accepted "$accepted_at" --dev-port "$dev_port" \
  --public-health-marker "$health_marker" --public-root-marker "$root_marker" \
  --public-root-path "$root_path")
printf -v quoted_json '%q' "$json"
myapp_with_lock dev "$name" bash -lc "set -euo pipefail; mkdir -p /mnt/apps-my/$name/state; state_tmp=\$(mktemp /mnt/apps-my/$name/state/.acceptance.json.XXXXXX); printf '%s' $quoted_json > \"\$state_tmp\"; mv -f \"\$state_tmp\" /mnt/apps-my/$name/state/acceptance.json"
printf 'Development accepted: %s commit=%s tree=%s\n' "$name" "$commit" "$tree"
