#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
DEV_SKILL="$REPO_ROOT/skills/myapp-cicd"

for path in \
  "$DEV_SKILL/SKILL.md" \
  "$DEV_SKILL/scripts/develop.sh" \
  "$DEV_SKILL/scripts/accept.sh"; do
  [[ -f "$path" ]] || { printf 'FAIL: missing %s\n' "$path" >&2; exit 1; }
done

for script in "$DEV_SKILL/scripts/develop.sh" "$DEV_SKILL/scripts/accept.sh"; do
  if rg -Fq -- 'limactl' "$script"; then
    printf 'FAIL: development skill must not control VM lifecycle\n' >&2
    exit 1
  fi
done
for needle in 'dev-git.sh' 'git fetch origin' 'git push --set-upstream origin' 'myapp_ensure_development_pr' '--branch' '--health-marker' '--root-marker' '--root-path' 'VERSION' 'git commit' 'git status --porcelain' 'git rev-parse HEAD' 'git rev-parse HEAD:app-' '19001 19999' 'dev_port' 'docker build' 'docker compose' 'myapp_services' 'myapp-dev-pending-' '--confirm-caddy-reload' 'awaiting-caddy-reload' 'myapp_wait_health' 'myapp_verify_public' 'diff -u' '-dev.lab.ertola.com'; do
  rg -Fq -- "$needle" "$DEV_SKILL/scripts/develop.sh" || {
    printf 'FAIL: develop.sh missing %s\n' "$needle" >&2
    exit 1
  }
done
for needle in 'myapp_ensure_development_pr' 'candidate_commit' 'headRefOid' 'isDraft'; do
  rg -Fq -- "$needle" "$DEV_SKILL/scripts/develop.sh" "$DEV_SKILL/scripts/myapp-lib.sh" || {
    printf 'FAIL: exact normal-PR validation missing %s\n' "$needle" >&2
    exit 1
  }
done
if rg -Fq -- '--draft' "$DEV_SKILL/scripts/develop.sh"; then
  printf 'FAIL: dev workflow must not create or require a draft PR\n' >&2
  exit 1
fi
for needle in 'compose.dev.template.yml' 'compose.$name.dev.yml' 'compose_files' 'config --services' 'dev_override_state' 'rm -f --'; do
  rg -Fq -- "$needle" "$DEV_SKILL/scripts/develop.sh" || {
    printf 'FAIL: dev Compose override handling missing %s\n' "$needle" >&2
    exit 1
  }
done
for needle in 'compose.$name.dev.yml' 'dev_compose_args' 'dev_override_state' 'rm -sf'; do
  rg -Fq -- "$needle" "$DEV_SKILL/scripts/cleanup-dev.sh" || {
    printf 'FAIL: dev cleanup override handling missing %s\n' "$needle" >&2
    exit 1
  }
done

for needle in '--commit' '--tree' '--config' 'acceptance.json' '--health-marker' '--root-marker' '--root-path' 'myapp_verify_public'; do
  rg -Fq -- "$needle" "$DEV_SKILL/scripts/accept.sh" || {
    printf 'FAIL: accept.sh missing %s\n' "$needle" >&2
    exit 1
  }
done
for needle in 'compose.template.yml' '__APP_NAME__' '__IMAGE__' '__HOST_PORT__' '__CONTAINER_PORT__'; do
  rg -Fq -- "$needle" "$DEV_SKILL/scripts/develop.sh" || {
    printf 'FAIL: development renderer missing %s\n' "$needle" >&2
    exit 1
  }
done

printf 'PASS development workflow contract\n'
