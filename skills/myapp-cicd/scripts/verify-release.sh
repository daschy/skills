#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

name=${1:-}
requested_version=${2:-}
myapp_validate_name "$name"
if [[ "${3:-}" == --preserve-prod-config ]]; then
  requested_version=${requested_version:-${MYAPP_LATEST_VERSION:?Latest release version required}}
  if [[ -n "${MYAPP_PRODUCTION_FILE:-}" ]]; then
    production=$(cat "$MYAPP_PRODUCTION_FILE")
  else
    production=$(myapp_ssh prod cat "/mnt/apps-my/$name/state/deployment.json")
  fi
  myapp_json merged-release "$name" "$requested_version" <<< "$production"
  exit
fi
[[ $# -le 2 ]] || { printf 'Unknown release verification option\n' >&2; exit 2; }

if [[ -n "${MYAPP_ACCEPTANCE_FILE:-}" ]]; then
  acceptance=$(cat "$MYAPP_ACCEPTANCE_FILE")
else
  acceptance=$(myapp_ssh dev cat "/mnt/apps-my/$name/state/acceptance.json")
fi
myapp_json validate acceptance "$name" <<< "$acceptance"

accepted_version=$(myapp_json get .version <<< "$acceptance")
[[ "$accepted_version" =~ ^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]] || {
  printf 'Accepted version is not strict SemVer: %s\n' "$accepted_version" >&2
  exit 1
}
if [[ -z "$requested_version" ]]; then
  requested_version=${MYAPP_LATEST_VERSION:?MYAPP_LATEST_VERSION must identify the current latest eligible release}
fi
if [[ -n "$requested_version" && "$requested_version" != "$accepted_version" ]]; then
  printf 'Requested version %s is not the accepted version %s\n' "$requested_version" "$accepted_version" >&2
  exit 1
fi
version=$accepted_version
accepted_commit=$(myapp_json get .accepted_commit <<< "$acceptance")
accepted_tree=$(myapp_json get .app_tree <<< "$acceptance")
config_sha256=$(myapp_json get .config_sha256 <<< "$acceptance")
public_health_marker=$(myapp_json get .public_health_marker --empty <<< "$acceptance")
public_root_marker=$(myapp_json get .public_root_marker --empty <<< "$acceptance")
public_root_path=$(myapp_json get .public_root_path --empty <<< "$acceptance")
[[ -n "$public_root_path" ]] || public_root_path=/
dev_port=$(myapp_json get .dev_port --empty <<< "$acceptance")
legacy_dev_port=0
if [[ -z "$dev_port" ]]; then
  dev_port=$(myapp_json get .port --empty <<< "$acceptance")
  legacy_dev_port=1
fi
if [[ "$legacy_dev_port" == 0 && ! ( "$dev_port" =~ ^[0-9]+$ && "$dev_port" -ge 19001 && "$dev_port" -le 19999 ) ]]; then
  printf 'Accepted development port is outside 19001-19999: %s\n' "$dev_port" >&2
  exit 1
fi
[[ "$dev_port" =~ ^[0-9]+$ && "$dev_port" -gt 0 ]] || {
  printf 'Accepted development port is invalid: %s\n' "$dev_port" >&2
  exit 1
}
if [[ -n "${MYAPP_RELEASE_COMMIT:-}" ]]; then
  release_commit=$MYAPP_RELEASE_COMMIT
else
  bash "$SCRIPT_DIR/dev-git.sh" --repo /mnt/server/workspace -- git fetch origin main >/dev/null
  release_commit=$(myapp_ssh dev bash -lc 'cd /mnt/server/workspace && git rev-parse origin/main')
fi
release_tree=${MYAPP_RELEASE_TREE:?MYAPP_RELEASE_TREE must identify the app tree at release_commit}
version_digest=${MYAPP_VERSION_DIGEST:?MYAPP_VERSION_DIGEST must be supplied by GHCR inspection}
latest_digest=${MYAPP_LATEST_DIGEST:?MYAPP_LATEST_DIGEST must be supplied by GHCR inspection}
version_platforms=${MYAPP_VERSION_PLATFORMS:?MYAPP_VERSION_PLATFORMS must be supplied by GHCR inspection}
latest_platforms=${MYAPP_LATEST_PLATFORMS:?MYAPP_LATEST_PLATFORMS must be supplied by GHCR inspection}

[[ "$accepted_tree" == "$release_tree" ]] || { printf 'Accepted app tree differs from main release tree\n' >&2; exit 1; }
[[ "$version_digest" == "$latest_digest" ]] || { printf 'latest does not point to approved version digest\n' >&2; exit 1; }
[[ "$version_digest" == sha256:* ]] || { printf 'Expected sha256 image digest\n' >&2; exit 1; }
for required_platform in linux/amd64 linux/arm64; do
  [[ ",$version_platforms," == *",$required_platform,"* ]] || {
    printf 'Version manifest missing required platform: %s\n' "$required_platform" >&2
    exit 1
  }
  [[ ",$latest_platforms," == *",$required_platform,"* ]] || {
    printf 'Latest manifest missing required platform: %s\n' "$required_platform" >&2
    exit 1
  }
done

myapp_json make release \
  --name "$name" --version "$version" --accepted-commit "$accepted_commit" \
  --release-commit "$release_commit" --app-tree "$accepted_tree" \
  --config-sha256 "$config_sha256" --digest "$version_digest" \
  --platforms "$version_platforms" --dev-port "$dev_port" \
  --public-health-marker "$public_health_marker" --public-root-marker "$public_root_marker" \
  --public-root-path "$public_root_path"
