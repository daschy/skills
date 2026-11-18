#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)
REPO_ROOT=$(cd "$SCRIPT_DIR/../.." && pwd -P)
DEPLOY_SKILL="$REPO_ROOT/skills/myapp-cicd"

for path in \
  "$DEPLOY_SKILL/SKILL.md" \
  "$DEPLOY_SKILL/scripts/verify-release.sh" \
  "$DEPLOY_SKILL/scripts/inspect-release.sh" \
  "$DEPLOY_SKILL/scripts/preflight.sh" \
  "$DEPLOY_SKILL/scripts/promote-config.sh" \
  "$DEPLOY_SKILL/scripts/deploy.sh" \
  "$DEPLOY_SKILL/scripts/cleanup-dev.sh" \
  "$DEPLOY_SKILL/references/deployment-state.md"; do
  [[ -f "$path" ]] || { printf 'FAIL: missing %s\n' "$path" >&2; exit 1; }
done

if output=$(env -u MYAPP_DEPLOY_APPROVED bash "$DEPLOY_SKILL/scripts/deploy.sh" kidslottery --keep-dev 2>&1); then
  printf 'FAIL: deployment unexpectedly passed without explicit approval\n' >&2
  exit 1
fi
rg -Fq 'Explicit deployment approval is required' <<< "$output" || {
  printf 'FAIL: deploy.sh did not accept --keep-dev before the approval gate\n' >&2
  printf '%s\n' "$output" >&2
  exit 1
}

health_line=$(python3 -c 'import pathlib,sys; print(max(i for i,line in enumerate(pathlib.Path(sys.argv[1]).read_text().splitlines(),1) if line == "myapp_wait_health prod \"$name\""))' "$DEPLOY_SKILL/scripts/deploy.sh")
caddy_route_line=$(rg -n 'python3 "\$SCRIPT_DIR/caddy-routes.py" ensure' "$DEPLOY_SKILL/scripts/deploy.sh" | sed -n '1p' | cut -d: -f1 || true)
manifest_line=$(rg -n 'mv -f "\$pending_tmp" "\$pending_file"' "$DEPLOY_SKILL/scripts/deploy.sh" | cut -d: -f1 || true)
pending_write_line=$(rg -n 'write_deployment_state "\$state"' "$DEPLOY_SKILL/scripts/deploy.sh" | sed -n '1p' | cut -d: -f1 || true)
reload_pause_line=$(rg -n 'awaiting-caddy-reload:' "$DEPLOY_SKILL/scripts/deploy.sh" | sed -n '1p' | cut -d: -f1 || true)
[[ -n "$health_line" && -n "$caddy_route_line" && -n "$manifest_line" && -n "$pending_write_line" && -n "$reload_pause_line" && \
   "$health_line" -lt "$caddy_route_line" && "$caddy_route_line" -lt "$manifest_line" && \
   "$manifest_line" -lt "$pending_write_line" && \
   "$pending_write_line" -lt "$reload_pause_line" ]] || {
  printf 'FAIL: pending release must be saved before deployment.json is marked pending and the reload pause\n' >&2
  exit 1
}

for needle in \
  'description: Deprecated and retained for compatibility. Use myapps-factory for new MyApp development, testing, deployment, or troubleshooting work.' \
  'This package remains available for compatibility with existing users.' \
  'verify a normal, non-draft PR before deploying to dev' \
  'preflight.sh dev' \
  'merged PR' \
  'linux/amd64' \
  'linux/arm64' \
  'MYAPP_DEPLOY_APPROVED' \
  '--keep-dev' \
  'MYAPP_ROLLBACK_APPROVED' \
  'verify-release.sh' \
  'inspect-release.sh' \
  'awaiting-caddy-reload' \
  '--confirm-caddy-reload' \
  'caddy_reload_pending' \
  'cleanup-dev.sh' \
  'references/operations.md' \
  'references/homarr.md'; do
  rg -Fq -- "$needle" "$DEPLOY_SKILL/SKILL.md" || {
    printf 'FAIL: deployment skill missing %s\n' "$needle" >&2
    exit 1
  }
done

for needle in \
  'pending_state_matches=1' \
  '.caddy_reload_pending = true' \
  '.caddy_reload_pending = false' \
  'if [[ -e "$pending_file" && "$confirm_caddy_reload" == 1 ]]; then' \
  'public_verification_started=1' \
  'keep the deployment pending for troubleshooting' \
  'backup_dir/state/deployment.json'; do
  rg -Fq -- "$needle" "$DEPLOY_SKILL/scripts/deploy.sh" || {
    printf 'FAIL: deploy.sh missing pending-state recovery behavior: %s\n' "$needle" >&2
    exit 1
  }
done
rg -Fq 'myapp-deploy-pending-' "$DEPLOY_SKILL/scripts/rollback.sh" && \
rg -Fq '.caddy_reload_pending' "$DEPLOY_SKILL/scripts/rollback.sh" || {
  printf 'FAIL: rollback.sh must not act on a deployment awaiting Caddy reload\n' >&2
  exit 1
}

for needle in \
  'Explicit deployment approval' \
  '--keep-dev' \
  'keep_dev' \
  'set-caddy' \
  'verify-release.sh' \
  'promote-config.sh' \
  'compose.template.yml' \
  'ghcr.io/daschy/' \
  ':latest' \
  '--pull never' \
  'myapp_wait_health' \
  'myapp_login_registry' \
  'caddy-routes.py' \
  'accepted_config_sha' \
  'cleanup-dev.sh' \
  'myapp_services' \
  'myapp_validate_caddy' \
  'MYAPP_CADDYFILE_PATH' \
  'dev_port' \
  'prod_port' \
  'backup_dir' \
  'public_health_marker' \
  'public_root_marker' \
  'public_root_path' \
  'myapp_verify_public' \
  'flock -u 9' \
  '18000' \
  '18999' \
  'cd /mnt/server/compose' \
  'ACME_EMAIL=syntax-only@example.invalid' \
  'DOMAIN=example.invalid' \
  'CLOUDFLARE_API_TOKEN=syntax-only-token' \
  'caddy-routes.py" ensure' \
  'awaiting-caddy-reload' \
  'deployment.json' \
  'mv -f' \
  'previous_version' \
  'restore' \
  'rollback' \
  'accepted_commit' \
  'release_commit' \
  'app_tree'; do
  rg -Fq -- "$needle" "$DEPLOY_SKILL/scripts/deploy.sh" "$DEPLOY_SKILL/scripts/verify-release.sh" "$DEPLOY_SKILL/scripts/myapp-lib.sh" || {
    printf 'FAIL: deployment scripts missing %s\n' "$needle" >&2
    exit 1
  }
done
if rg -n 'caddy-routes.py" set "\$name" prod' "$DEPLOY_SKILL/scripts/deploy.sh" "$DEPLOY_SKILL/scripts/rollback.sh"; then
  printf 'FAIL: production route updates must preserve an existing route\n' >&2
  exit 1
fi
for needle in 'scp' 'data' 'logs' 'backups' '.env' 'symlink'; do
  rg -Fq -- "$needle" "$DEPLOY_SKILL/scripts/promote-config.sh" || {
    printf 'FAIL: config promotion missing %s\n' "$needle" >&2
    exit 1
  }
done
if rg -n -- 'rm -rf /mnt/apps-my|rm -rf /mnt/server' "$DEPLOY_SKILL/scripts"; then
  printf 'FAIL: deployment must not use broad fixed-root deletion\n' >&2
  exit 1
fi
bash -n "$DEPLOY_SKILL/scripts"/*.sh
python3 -c 'from pathlib import Path; compile(Path("skills/myapp-cicd/scripts/caddy-routes.py").read_text(), "caddy-routes.py", "exec")'

fixture=$(mktemp)
trap 'rm -f "$fixture"' EXIT
jq -n '{schema:1,name:"weather",accepted_commit:"accepted",app_tree:"tree",version:"1.2.3",config_sha256:"config",dev_port:19001,accepted_at:"2026-09-08T00:00:00Z",public_health_marker:"HEALTH_OK",public_root_marker:"Weather",public_root_path:"/"}' > "$fixture"
if MYAPP_ACCEPTANCE_FILE="$fixture" MYAPP_RELEASE_COMMIT=release MYAPP_RELEASE_TREE=tree MYAPP_VERSION_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_LATEST_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_VERSION_PLATFORMS=linux/amd64,linux/arm64 MYAPP_LATEST_PLATFORMS=linux/amd64,linux/arm64 bash "$DEPLOY_SKILL/scripts/verify-release.sh" weather; then
  printf 'FAIL: omitted version accepted without latest resolution\n' >&2
  exit 1
fi
latest_verified=$(MYAPP_ACCEPTANCE_FILE="$fixture" MYAPP_LATEST_VERSION=1.2.3 MYAPP_RELEASE_COMMIT=release MYAPP_RELEASE_TREE=tree MYAPP_VERSION_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_LATEST_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_VERSION_PLATFORMS=linux/amd64,linux/arm64 MYAPP_LATEST_PLATFORMS=linux/amd64,linux/arm64 bash "$DEPLOY_SKILL/scripts/verify-release.sh" weather)
[[ "$(jq -r .version <<< "$latest_verified")" == 1.2.3 ]] || exit 1
verified=$(MYAPP_ACCEPTANCE_FILE="$fixture" MYAPP_RELEASE_COMMIT=release MYAPP_RELEASE_TREE=tree MYAPP_VERSION_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_LATEST_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_VERSION_PLATFORMS=linux/amd64,linux/arm64 MYAPP_LATEST_PLATFORMS=linux/amd64,linux/arm64 bash "$DEPLOY_SKILL/scripts/verify-release.sh" weather 1.2.3)
[[ "$(jq -r .digest <<< "$verified")" == sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa ]] || exit 1
[[ "$(jq -r '.platforms | index("linux/arm64")' <<< "$verified")" != null ]] || exit 1
if MYAPP_ACCEPTANCE_FILE="$fixture" MYAPP_RELEASE_COMMIT=release MYAPP_RELEASE_TREE=other MYAPP_VERSION_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_LATEST_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_VERSION_PLATFORMS=linux/amd64,linux/arm64 MYAPP_LATEST_PLATFORMS=linux/amd64,linux/arm64 bash "$DEPLOY_SKILL/scripts/verify-release.sh" weather 1.2.3; then
  printf 'FAIL: mismatched app tree accepted\n' >&2
  exit 1
fi
if MYAPP_ACCEPTANCE_FILE="$fixture" MYAPP_RELEASE_COMMIT=release MYAPP_RELEASE_TREE=tree MYAPP_VERSION_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_LATEST_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_VERSION_PLATFORMS=linux/amd64,linux/arm64 MYAPP_LATEST_PLATFORMS=linux/amd64,linux/arm64 bash "$DEPLOY_SKILL/scripts/verify-release.sh" weather 1.2.4; then
  printf 'FAIL: unaccepted version accepted\n' >&2
  exit 1
fi
if MYAPP_ACCEPTANCE_FILE="$fixture" MYAPP_RELEASE_COMMIT=release MYAPP_RELEASE_TREE=tree MYAPP_VERSION_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_LATEST_DIGEST=sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa MYAPP_VERSION_PLATFORMS=linux/amd64 MYAPP_LATEST_PLATFORMS=linux/amd64 bash "$DEPLOY_SKILL/scripts/verify-release.sh" weather 1.2.3; then
  printf 'FAIL: amd64-only release accepted\n' >&2
  exit 1
fi

if rg -n -- 'compose.dev.template.yml|compose\.\$name\.dev\.yml|dev_override' "$DEPLOY_SKILL/scripts/deploy.sh"; then
  printf 'FAIL: production deploy must not read or pass a dev Compose override\n' >&2
  exit 1
fi

printf 'PASS deployment workflow contract\n'
