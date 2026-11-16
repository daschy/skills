#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
# shellcheck disable=SC1091
source "$SCRIPT_DIR/myapp-lib.sh"

scope=${1:-all}
if (($# > 1)); then
  printf 'Usage: preflight.sh [dev|prod|all]\n' >&2
  exit 2
fi
case "$scope" in
  dev|prod|all) ;;
  *) printf 'Unknown preflight scope: %s\n' "$scope" >&2; exit 2 ;;
esac

missing=()
for command in bash python3 rg curl ssh scp diff flock gh jq; do
  command -v "$command" >/dev/null 2>&1 || missing+=("$command")
done
[[ -f "$SCRIPT_DIR/json-helper.py" ]] || missing+=("MyApps Factory JSON helper")
if (( ${#missing[@]} > 0 )); then
  printf 'Harness prerequisites missing: %s\n' "${missing[*]}" >&2
  exit 1
fi
MYAPP_SKILL_DIR=${MYAPP_SKILL_DIR:-$(cd "$SCRIPT_DIR/.." && pwd -P)}
for variable in MYAPP_SSH_USER MYAPP_SSH_KEY MYAPP_KNOWN_HOSTS MYAPP_CADDY_IMAGE; do
  [[ -n "${!variable:-}" ]] || { printf 'Harness variable missing: %s\n' "$variable" >&2; exit 1; }
done
case "$scope" in
  dev) environments=(dev) ;;
  prod|all) environments=(dev prod) ;;
esac
for environment in "${environments[@]}"; do
  case "$environment" in
    dev) host_variable=MYAPP_DEV_HOST ;;
    prod) host_variable=MYAPP_PROD_HOST ;;
  esac
  [[ -n "${!host_variable:-}" ]] || { printf 'Harness variable missing: %s\n' "$host_variable" >&2; exit 1; }
done
[[ -d "$MYAPP_SKILL_DIR/scripts" ]] || { printf 'Harness skill directory is invalid: %s\n' "$MYAPP_SKILL_DIR" >&2; exit 1; }
export GH_TOKEN=${GH_TOKEN:-${GITHUB_TOKEN:-}}
[[ -n "$GH_TOKEN" ]] || { printf 'Harness must provide GH_TOKEN or GITHUB_TOKEN\n' >&2; exit 1; }
gh auth status --hostname github.com >/dev/null 2>&1 || { printf 'GitHub CLI authentication unavailable\n' >&2; exit 1; }
for environment in "${environments[@]}"; do
  myapp_ssh "$environment" true >/dev/null
  myapp_ssh "$environment" bash -lc 'command -v jq >/dev/null'
done
if [[ "$scope" == all && $# -eq 0 ]]; then
  printf 'MyApp CI/CD preflight: ready\n'
else
  printf 'MyApp CI/CD preflight: ready (%s)\n' "$scope"
fi
