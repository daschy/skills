#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
WRAPPER="$REPO_ROOT/skills/myapp-cicd/scripts/dev-git.sh"

[[ -x "$WRAPPER" ]] || { printf 'FAIL: dev Git wrapper is not executable\n' >&2; exit 1; }
bash -n "$WRAPPER"

for needle in \
  'Usage: dev-git.sh' \
  'SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)' \
  'source "$SCRIPT_DIR/myapp-lib.sh"' \
  'GITHUB_TOKEN' \
  'myapp_ssh_reverse' \
  'credential.useHttpPath=true' \
  'credential.helper=' \
  'exec git \' \
  'url.${remote_url}.insteadOf='; do
  rg -Fq -- "$needle" "$WRAPPER" || {
    printf 'FAIL: dev Git wrapper missing %s\n' "$needle" >&2
    exit 1
  }
done

# The wrapper deliberately forwards the complete Git argument vector instead
# of maintaining a command allow-list; authorization is provided by the
# calling CI/CD phase.
rg -Fq -- '"$@"' "$WRAPPER" || {
  printf 'FAIL: dev Git wrapper does not forward arbitrary Git arguments\n' >&2
  exit 1
}
[[ ! -e "$REPO_ROOT/docs/dev-git.sh" ]] || {
  printf 'FAIL: dev Git wrapper remains outside the myapp-cicd skill\n' >&2
  exit 1
}

printf 'PASS dev Git wrapper contract\n'
