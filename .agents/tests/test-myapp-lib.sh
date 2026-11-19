#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
LIB="$REPO_ROOT/skills/myapp-cicd/scripts/myapp-lib.sh"

[[ -f "$LIB" ]] || { printf 'FAIL: operations library missing\n' >&2; exit 1; }
# shellcheck disable=SC1090
source "$LIB"

MYAPP_DEV_HOST=192.168.0.6
MYAPP_PROD_HOST=192.168.0.5
MYAPP_SSH_USER=zosia
MYAPP_SSH_KEY=/mnt/ssh/id_ed25519
MYAPP_KNOWN_HOSTS=/mnt/ssh/known_hosts
MYAPP_TEST_SSH_LOG=$(mktemp)
MYAPP_TEST_BIN=$(mktemp -d)
export MYAPP_TEST_SSH_LOG
cleanup() { rm -rf "$MYAPP_TEST_BIN"; rm -f "$MYAPP_TEST_SSH_LOG"; }
trap cleanup EXIT

[[ "$(myapp_host dev)" == 192.168.0.6 ]] || exit 1
[[ "$(myapp_host prod)" == 192.168.0.5 ]] || exit 1
myapp_validate_name weather
myapp_validate_name notes-2
if myapp_validate_name Weather; then exit 1; fi
if myapp_validate_name ../prod; then exit 1; fi
if myapp_validate_name caddy; then exit 1; fi

printf '%s\n' '#!/usr/bin/env bash' 'printf "%s\\n" "$*" >> "$MYAPP_TEST_SSH_LOG"' > "$MYAPP_TEST_BIN/ssh"
chmod +x "$MYAPP_TEST_BIN/ssh"
PATH="$MYAPP_TEST_BIN:$PATH" myapp_ssh dev printf ok
rg -Fq -- '-o BatchMode=yes' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- '-o IdentitiesOnly=yes' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- '-o StrictHostKeyChecking=yes' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- '/mnt/ssh/known_hosts' "$MYAPP_TEST_SSH_LOG"
PATH="$MYAPP_TEST_BIN:$PATH" myapp_ssh_reverse dev '127.0.0.1:30001:127.0.0.1:30001' true
rg -Fq -- '-R 127.0.0.1:30001:127.0.0.1:30001' "$MYAPP_TEST_SSH_LOG"
PATH="$MYAPP_TEST_BIN:$PATH" myapp_with_lock dev weather true
rg -Fq -- 'flock' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- '/tmp/myapp-cicd-locks-' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- 'weather.lock' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- 'shared.lock' "$MYAPP_TEST_SSH_LOG"
PATH="$MYAPP_TEST_BIN:$PATH" myapp_with_all_locks dev weather true
rg -Fq -- '/tmp/myapp-cicd-locks-' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- 'weather.lock' "$MYAPP_TEST_SSH_LOG"
rg -Fq -- 'shared.lock' "$MYAPP_TEST_SSH_LOG"
export MYAPP_LOCAL_LOCK_DIR="$MYAPP_TEST_BIN/locks"
rg -Fq -- 'flock -n 7' "$LIB"
rg -Fq -- 'flock -n 8' "$LIB"
PATH="$MYAPP_TEST_BIN:$PATH" myapp_compose dev ps -q weather
rg -Fq -- 'docker\ compose' "$MYAPP_TEST_SSH_LOG"
PATH="$MYAPP_TEST_BIN:$PATH" myapp_compose_locked dev weather ps -q weather
rg -Fq -- 'cd\ /mnt/server/compose' "$MYAPP_TEST_SSH_LOG"
PATH="$MYAPP_TEST_BIN:$PATH" myapp_services dev weather
rg -Fq -- 'config\ --format\ json' "$MYAPP_TEST_SSH_LOG"

curl() {
  case "$*" in
    *weather-dev.lab.ertola.com/healthz*) printf '{"status":"ok","service":"weather"}' ;;
    *weather-dev.lab.ertola.com/dashboard*) printf '<title>Weather</title>' ;;
    *weather-dev.lab.ertola.com/*) printf '<title>Weather</title>' ;;
    *) printf 'unexpected URL: %s\n' "$*" >&2; return 2 ;;
  esac
}
myapp_verify_public weather dev '"service":"weather"' 'Weather'
myapp_verify_public weather dev '"service":"weather"' 'Weather' /dashboard
if myapp_verify_public weather dev '"service":"other"' 'Weather'; then
  printf 'FAIL: wrong health identity accepted\n' >&2
  exit 1
fi
if myapp_validate_root_path '/app?debug=1'; then
  printf 'FAIL: query-bearing public path accepted\n' >&2
  exit 1
fi

MYAPP_TEST_GH_LOG="$MYAPP_TEST_BIN/gh.log"
export MYAPP_TEST_GH_LOG
cat > "$MYAPP_TEST_BIN/gh" <<'FAKE_GH'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >> "$MYAPP_TEST_GH_LOG"
if [[ "${1:-}" == pr && "${2:-}" == list ]]; then
  if [[ "${MYAPP_TEST_GH_MODE:-existing}" == create || " $* " == *" --head daschy:"* || \
        ( " $* " == *" --base main "* && "${MYAPP_TEST_GH_BASE:-main}" != main ) ]]; then
    printf '[]\n'
  else
    printf '[{"number":76}]\n'
  fi
  exit 0
fi
if [[ "${1:-}" == pr && "${2:-}" == create ]]; then
  if [[ " $* " == *" --draft "* ]]; then
    printf 'draft PR creation is forbidden\n' >&2
    exit 91
  fi
  printf '%s\n' 'https://github.com/daschy/server-myapps/pull/76'
  exit 0
fi
if [[ "${1:-}" == pr && "${2:-}" == view ]]; then
  jq -cn \
    --arg branch "${MYAPP_TEST_GH_BRANCH:-feature/myapp-portfolio-75-performance-file-freshness}" \
    --arg base "${MYAPP_TEST_GH_BASE:-main}" \
    --arg sha "${MYAPP_TEST_GH_SHA:-0123456789abcdef0123456789abcdef01234567}" \
    --arg path "${MYAPP_TEST_GH_PATH:-app-portfolio/README.md}" \
    --arg state "${MYAPP_TEST_GH_STATE:-OPEN}" \
    --argjson draft "${MYAPP_TEST_GH_DRAFT:-false}" \
    '{number:76,headRefName:$branch,baseRefName:$base,headRefOid:$sha,isDraft:$draft,state:$state,changedFiles:1,files:[{path:$path}]}'
  exit 0
fi
printf 'unexpected gh call: %s\n' "$*" >&2
exit 92
FAKE_GH
chmod +x "$MYAPP_TEST_BIN/gh"

PR_BRANCH=feature/myapp-portfolio-75-performance-file-freshness
PR_SHA=0123456789abcdef0123456789abcdef01234567
valid_pr=$(PATH="$MYAPP_TEST_BIN:$PATH" MYAPP_TEST_GH_MODE=existing \
  myapp_ensure_development_pr daschy/server-myapps portfolio "$PR_BRANCH" "$PR_SHA")
jq -e --arg branch "$PR_BRANCH" --arg sha "$PR_SHA" \
  '.headRefName == $branch and .baseRefName == "main" and .headRefOid == $sha and .isDraft == false and .state == "OPEN"' \
  <<< "$valid_pr" >/dev/null
rg -Fq -- "--head $PR_BRANCH" "$MYAPP_TEST_GH_LOG" || {
  printf 'FAIL: existing PR lookup must use the same-repository branch without an owner prefix\n' >&2
  exit 1
}
if rg -Fq -- '--head daschy:' "$MYAPP_TEST_GH_LOG" || rg -Fq -- 'pr create' "$MYAPP_TEST_GH_LOG"; then
  printf 'FAIL: existing PR lookup attempted duplicate PR creation\n' >&2
  exit 1
fi

: > "$MYAPP_TEST_GH_LOG"
created_pr=$(PATH="$MYAPP_TEST_BIN:$PATH" MYAPP_TEST_GH_MODE=create \
  myapp_ensure_development_pr daschy/server-myapps portfolio "$PR_BRANCH" "$PR_SHA")
jq -e '.number == 76 and .isDraft == false' <<< "$created_pr" >/dev/null
rg -Fq -- 'pr create' "$MYAPP_TEST_GH_LOG"
if rg -Fq -- '--draft' "$MYAPP_TEST_GH_LOG"; then
  printf 'FAIL: normal candidate PR was created as a draft\n' >&2
  exit 1
fi

assert_pr_rejected() {
  local reason=$1
  shift
  : > "$MYAPP_TEST_GH_LOG"
  if env "PATH=$MYAPP_TEST_BIN:$PATH" "MYAPP_TEST_GH_LOG=$MYAPP_TEST_GH_LOG" \
      MYAPP_TEST_GH_MODE=existing MYAPP_TEST_LIB="$LIB" "$@" \
      bash -c 'source "$MYAPP_TEST_LIB"; myapp_ensure_development_pr "$@"' \
      bash daschy/server-myapps portfolio "$PR_BRANCH" "$PR_SHA" >/dev/null 2>&1; then
    printf 'FAIL: PR helper accepted %s\n' "$reason" >&2
    exit 1
  fi
  if rg -Fq -- 'pr create' "$MYAPP_TEST_GH_LOG"; then
    printf 'FAIL: invalid %s caused creation of another PR\n' "$reason" >&2
    exit 1
  fi
}
assert_pr_rejected 'draft PR' MYAPP_TEST_GH_DRAFT=true
assert_pr_rejected 'wrong base' MYAPP_TEST_GH_BASE=develop
if rg -Fq -- '--base main' "$MYAPP_TEST_GH_LOG"; then
  printf 'FAIL: PR listing filtered out a wrong-base PR before validation\n' >&2
  exit 1
fi
assert_pr_rejected 'wrong branch' MYAPP_TEST_GH_BRANCH=feature/myapp-portfolio-75-wrong
assert_pr_rejected 'stale head SHA' MYAPP_TEST_GH_SHA=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
assert_pr_rejected 'missing app path' MYAPP_TEST_GH_PATH=README.md
assert_pr_rejected 'closed PR' MYAPP_TEST_GH_STATE=CLOSED

myapp_running_id() { printf 'test-container'; }
myapp_ssh() {
  shift
  case "$*" in
    'docker inspect --format {{.Image}} test-container') printf 'sha256:config-id' ;;
    'docker image inspect --format {{index .RepoDigests 0}} sha256:config-id')
      [[ ${MYAPP_TEST_DIGEST_FAIL:-0} != 1 ]] || return 73
      printf 'ghcr.io/daschy/portfolio@sha256:manifest-id' ;;
    'docker inspect --format {{index .RepoDigests 0}} test-container') return 74 ;;
    *) printf 'unexpected image lookup: %s\n' "$*" >&2; return 75 ;;
  esac
}
[[ $(myapp_running_digest prod portfolio) == ghcr.io/daschy/portfolio@sha256:manifest-id ]] || {
  printf 'FAIL: running digest must inspect the container image, not return its config ID\n' >&2; exit 1;
}
if MYAPP_TEST_DIGEST_FAIL=1 myapp_running_digest prod portfolio >/dev/null; then
  printf 'FAIL: registry digest lookup failure must not become a config-ID fallback\n' >&2; exit 1;
fi
printf 'PASS operations library contract\n'
