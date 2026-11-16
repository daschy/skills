#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
OPS="$REPO_ROOT/skills/myapp-cicd"

for path in "$OPS/scripts/status.sh" "$OPS/scripts/logs.sh" "$OPS/scripts/redact-logs.py" "$OPS/scripts/restart.sh" "$OPS/scripts/rollback.sh"; do
  [[ -f "$path" ]] || { printf 'FAIL: missing %s\n' "$path" >&2; exit 1; }
done

for needle in \
  'troubleshoot' \
  '24h' \
  '2000' \
  '1048576' \
  'timeout 10s' \
  '--pull never' \
  '--force-recreate' \
  'myapp_wait_health' \
  'MYAPP_CADDY_IMAGE' \
  '--pull never' \
  'deployment.json' \
  'previous_version' \
  'previous_digest' \
  'rollback_on_error' \
  'myapp_take_local_lock' \
  'myapp-rollback-pending-' \
  '--confirm-caddy-reload' \
  'backup' \
  'Explicit rollback approval'; do
  rg -Fq -- "$needle" "$OPS/SKILL.md" "$OPS/scripts/myapp-lib.sh" "$OPS/scripts/status.sh" "$OPS/scripts/logs.sh" "$OPS/scripts/restart.sh" "$OPS/scripts/rollback.sh" || {
    printf 'FAIL: operations scripts missing %s\n' "$needle" >&2
    exit 1
  }
done
if rg -n -- 'limactl|docker system prune|rm -rf[[:space:]]+/mnt/apps-my($|[[:space:]])|rm -rf[[:space:]]+/mnt/server($|[[:space:]])' \
  "$OPS/scripts/status.sh" \
  "$OPS/scripts/logs.sh" \
  "$OPS/scripts/restart.sh" \
  "$OPS/scripts/rollback.sh"; then
  printf 'FAIL: operations scripts contain a prohibited broad mutation\n' >&2
  exit 1
fi
bash -n "$OPS/scripts"/*.sh

fixture=$(mktemp -d)
cleanup_fixture() { rm -rf "$fixture"; }
trap cleanup_fixture EXIT
printf 'MYAPP_TEST_TOKEN=super-secret-value\n' > "$fixture/.env"
printf '%s\n' '#!/usr/bin/env bash' 'printf "token=super-secret-value safe=visible\\n"' 'python3 -c "print(\"x\" * 2000000)"' > "$fixture/docker"
chmod +x "$fixture/docker"
redacted=$(PATH="$fixture:$PATH" python3 "$OPS/scripts/redact-logs.py" weather 1h 20 "$fixture/.env")
[[ "$redacted" == *'[REDACTED]'* ]] || { printf 'FAIL: expected redaction marker\n' >&2; exit 1; }
[[ "$redacted" != *'super-secret-value'* ]] || { printf 'FAIL: secret leaked from logs\n' >&2; exit 1; }
[[ "$redacted" == *'safe=visible'* ]] || { printf 'FAIL: safe log content removed\n' >&2; exit 1; }
[[ "$redacted" == *'logs truncated at 1048576 bytes'* ]] || { printf 'FAIL: log truncation marker missing\n' >&2; exit 1; }
[[ ${#redacted} -le 1100000 ]] || { printf 'FAIL: remote log cap exceeded\n' >&2; exit 1; }

printf 'PASS operations workflow contract\n'
