#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
HELPER="$REPO_ROOT/skills/myapp-cicd/scripts/json-helper.py"
LIB="$REPO_ROOT/skills/myapp-cicd/scripts/myapp-lib.sh"

candidate=$(python3 "$HELPER" make candidate \
  --name weather --branch feature/myapp-weather-149-test --commit commit --tree tree --image myapp-weather-dev:local \
  --dev-port 19001)
[[ "$(jq -r .dev_port <<< "$candidate")" == 19001 ]] || exit 1
[[ "$(jq -r '.port // ""' <<< "$candidate")" == '' ]] || exit 1
python3 "$HELPER" validate candidate weather <<< "$candidate"

acceptance=$(python3 "$HELPER" make acceptance \
  --name weather --commit commit --tree tree --version 0.1.0 \
  --config checksum --accepted 2026-09-23T00:00:00Z --dev-port 19001 \
  --public-health-marker HEALTH_OK --public-root-marker Weather \
  --public-root-path /dashboard)
[[ "$(jq -r .dev_port <<< "$acceptance")" == 19001 ]] || exit 1
[[ "$(jq -r .public_health_marker <<< "$acceptance")" == HEALTH_OK ]] || exit 1
python3 "$HELPER" validate acceptance weather <<< "$acceptance"

release=$(python3 "$HELPER" make release \
  --name weather --version 0.1.0 --accepted-commit commit \
  --release-commit release --app-tree tree --config-sha256 checksum \
  --digest sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  --platforms linux/amd64,linux/arm64 --dev-port 19001 \
  --public-health-marker HEALTH_OK --public-root-marker Weather \
  --public-root-path /dashboard)
release=$(python3 "$HELPER" set-prod-port 18000 <<< "$release")
release=$(python3 "$HELPER" set-caddy /tmp/caddy /tmp/backup <<< "$release")
[[ "$(jq -r .dev_port <<< "$release")" == 19001 ]] || exit 1
[[ "$(jq -r .prod_port <<< "$release")" == 18000 ]] || exit 1
[[ "$(jq -r .backup_dir <<< "$release")" == /tmp/backup ]] || exit 1
[[ "$(jq -r .public_root_marker <<< "$release")" == Weather ]] || exit 1
[[ "$(jq -r .public_root_path <<< "$release")" == /dashboard ]] || exit 1
python3 "$HELPER" validate release weather <<< "$release"

state=$(python3 "$HELPER" make state \
  --name weather --version 0.1.0 --accepted commit --release release \
  --tree tree --image ghcr.io/daschy/weather:latest \
  --digest sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
  --platforms '["linux/amd64","linux/arm64"]' --deployed 2026-09-23T00:00:00Z \
  --config checksum --dev-port 19001 --prod-port 18000 \
  --public-health-marker HEALTH_OK --public-root-marker Weather \
  --public-root-path /dashboard --previous-public-health-marker OLD_HEALTH \
  --previous-public-root-marker OldApp --previous-public-root-path /old \
  --homarr-status complete)
[[ "$(jq -r .dev_port <<< "$state")" == 19001 ]] || exit 1
[[ "$(jq -r .prod_port <<< "$state")" == 18000 ]] || exit 1
[[ "$(jq -r .homarr_sync <<< "$state")" == complete ]] || exit 1
rolled_back=$(python3 "$HELPER" rollback-record 0.0.9 sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb <<< "$state")
[[ "$(jq -r .public_root_marker <<< "$rolled_back")" == OldApp ]] || exit 1
[[ "$(jq -r .public_root_path <<< "$rolled_back")" == /old ]] || exit 1
[[ "$(jq -r .previous_public_root_marker <<< "$rolled_back")" == Weather ]] || exit 1

fake_bin=$(mktemp -d)
cleanup() { rm -rf "$fake_bin"; }
trap cleanup EXIT
cat > "$fake_bin/ssh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *python3*) [[ ${MYAPP_TEST_PORT_PROBE_FAIL:-0} != 1 ]] || exit 72; printf '19001\n' ;;
  *) exit 73 ;;
esac
EOF
chmod +x "$fake_bin/ssh"
source "$LIB"
export MYAPP_DEV_HOST=192.168.0.6 MYAPP_SSH_USER=zosia
export MYAPP_SSH_KEY=/mnt/ssh/id_ed25519 MYAPP_KNOWN_HOSTS=/mnt/ssh/known_hosts
allocated=$(PATH="$fake_bin:$PATH" myapp_allocate_port dev 19001 19003)
[[ "$allocated" == 19002 ]] || { printf 'FAIL: allocated port: %s\n' "$allocated" >&2; exit 1; }

if PATH="$fake_bin:$PATH" MYAPP_TEST_PORT_PROBE_FAIL=1 myapp_allocate_port dev 19001 19003 >/dev/null; then
  printf 'FAIL: failed port probe must not allocate a port\n' >&2
  exit 1
fi
printf 'PASS port policy contract\n'
