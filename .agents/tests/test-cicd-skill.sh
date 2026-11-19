#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
CICD_SKILL="$REPO_ROOT/skills/myapp-cicd"

[[ -f "$CICD_SKILL/SKILL.md" ]] || {
  printf 'FAIL: legacy MyApp CI/CD skill missing\n' >&2
  exit 1
}

for legacy in myapp-development myapp-deployment myapp-operations; do
  [[ ! -e "$REPO_ROOT/skills/$legacy" ]] || {
    printf 'FAIL: legacy skill directory remains: %s\n' "$legacy" >&2
    exit 1
  }
done
[[ ! -d "$CICD_SKILL/templates" ]] || {
  printf 'FAIL: runtime templates belong to server-myapps, not the CI/CD skill\n' >&2
  exit 1
}

for needle in \
  'name: myapp-cicd' \
  'Deprecated and retained for compatibility. Use myapps-factory for new MyApp development, testing, deployment, or troubleshooting work.' \
  'This package remains available for compatibility with existing users.' \
  'GH_TOKEN' \
  'MYAPP_SKILL_DIR' \
  'Only Zosia writes Project 7 items' \
  'verify a normal, non-draft PR before deploying to dev' \
  'preflight.sh dev' \
  'compose.dev.template.yml' \
  'exact head SHA' \
  'scripts/dev-git.sh' \
  'preflight.sh' \
  'validate-app.sh' \
  'develop.sh' \
  'accept.sh' \
  'deploy.sh' \
  'cleanup-dev.sh' \
  'linux/amd64' \
  'linux/arm64' \
  'awaiting-caddy-reload' \
  '--confirm-caddy-reload' \
  'HTTP success code alone does not prove app identity' \
  'MYAPP_DEPLOY_APPROVED=1' \
  'MYAPP_ROLLBACK_APPROVED=1' \
  '19001-19999' \
  '18000-18999' \
  'references/homarr.md' \
  'homarr-sync.sh' \
  '--root-path' \
  'GHCR image with'; do
  rg -Fq -- "$needle" "$CICD_SKILL/SKILL.md" || {
    printf 'FAIL: legacy CI/CD skill missing %s\n' "$needle" >&2
    exit 1
  }
done

for path in \
  "$CICD_SKILL/references/cicd-state-machine.md" \
  "$CICD_SKILL/references/deployment-state.md" \
  "$CICD_SKILL/references/project-stories.md" \
  "$CICD_SKILL/references/homarr.md" \
  "$CICD_SKILL/scripts/develop.sh" \
  "$CICD_SKILL/scripts/preflight.sh" \
  "$CICD_SKILL/scripts/accept.sh" \
  "$CICD_SKILL/scripts/deploy.sh" \
  "$CICD_SKILL/scripts/rollback.sh" \
  "$CICD_SKILL/scripts/status.sh" \
  "$CICD_SKILL/scripts/logs.sh" \
  "$CICD_SKILL/scripts/dev-git.sh" \
  "$CICD_SKILL/scripts/homarr-sync.sh" \
  "$CICD_SKILL/scripts/restart.sh"; do
  [[ -f "$path" ]] || { printf 'FAIL: legacy skill missing %s\n' "$path" >&2; exit 1; }
done
if rg -n -- '/opt/data/skills/|HERMES_HOME|GH_AUTH_METHOD' "$CICD_SKILL/scripts" "$CICD_SKILL/references"; then
  printf 'FAIL: core MyApp workflow depends on a harness-specific external skill\n' >&2
  exit 1
fi
for needle in 'QEMU' 'SIGSEGV' 'Cross-compile' 'Run tests natively'; do
  rg -Fq -- "$needle" "$CICD_SKILL/references/operations.md" || {
    printf 'FAIL: multi-architecture guidance missing %s\n' "$needle" >&2
    exit 1
  }
done
printf 'PASS unified MyApp CI/CD skill contract\n'
