#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
CICD_SKILL="$REPO_ROOT/skills/myapp-cicd"
PREFLIGHT="$CICD_SKILL/scripts/preflight.sh"
TEST_DIR=$(mktemp -d)
SSH_LOG="$TEST_DIR/ssh.log"
trap 'rm -rf "$TEST_DIR"' EXIT

mkdir -p "$TEST_DIR/bin"
cat > "$TEST_DIR/bin/ssh" <<'FAKE_SSH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$MYAPP_TEST_SSH_LOG"
FAKE_SSH
cat > "$TEST_DIR/bin/gh" <<'FAKE_GH'
#!/usr/bin/env bash
set -euo pipefail
if [[ "${1:-}" == auth && "${2:-}" == status ]]; then
  exit 0
fi
printf 'unexpected gh call: %s\n' "$*" >&2
exit 91
FAKE_GH
cat > "$TEST_DIR/bin/flock" <<'FAKE_FLOCK'
#!/usr/bin/env bash
exit 0
FAKE_FLOCK
chmod +x "$TEST_DIR/bin/ssh" "$TEST_DIR/bin/gh" "$TEST_DIR/bin/flock"

common_env=(
  "PATH=$TEST_DIR/bin:$PATH"
  "MYAPP_SKILL_DIR=$CICD_SKILL"
  "MYAPP_DEV_HOST=dev.example"
  "MYAPP_SSH_USER=runner"
  "MYAPP_SSH_KEY=$TEST_DIR/key"
  "MYAPP_KNOWN_HOSTS=$TEST_DIR/known_hosts"
  "MYAPP_CADDY_IMAGE=caddy:local"
  "MYAPP_TEST_SSH_LOG=$SSH_LOG"
  "GH_TOKEN=unit-test-token"
)

: > "$SSH_LOG"
dev_output=$(env -u MYAPP_PROD_HOST "${common_env[@]}" bash "$PREFLIGHT" dev)
[[ "$dev_output" == *'MyApp CI/CD preflight: ready'* ]] || {
  printf 'FAIL: dev-only preflight did not report ready\n%s\n' "$dev_output" >&2
  exit 1
}
rg -Fq -- 'runner@dev.example' "$SSH_LOG" || {
  printf 'FAIL: dev-only preflight did not probe dev SSH\n' >&2
  exit 1
}
if rg -Fq -- 'prod.example' "$SSH_LOG"; then
  printf 'FAIL: dev-only preflight probed production SSH\n' >&2
  exit 1
fi

: > "$SSH_LOG"
all_output=$(env "${common_env[@]}" MYAPP_PROD_HOST=prod.example bash "$PREFLIGHT")
[[ "$all_output" == *'MyApp CI/CD preflight: ready'* ]] || {
  printf 'FAIL: default preflight did not report ready\n%s\n' "$all_output" >&2
  exit 1
}
rg -Fq -- 'runner@dev.example' "$SSH_LOG"
rg -Fq -- 'runner@prod.example' "$SSH_LOG"

: > "$SSH_LOG"
explicit_all_output=$(env "${common_env[@]}" MYAPP_PROD_HOST=prod.example bash "$PREFLIGHT" all)
[[ "$explicit_all_output" == *'MyApp CI/CD preflight: ready'* ]] || {
  printf 'FAIL: all-target preflight did not report ready\n%s\n' "$explicit_all_output" >&2
  exit 1
}
rg -Fq -- 'runner@dev.example' "$SSH_LOG"
rg -Fq -- 'runner@prod.example' "$SSH_LOG"

printf 'PASS stage-scoped preflight contract\n'
