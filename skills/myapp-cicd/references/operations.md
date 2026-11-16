# App setup and operational details

## New app

Create the Project 7 story and branch before editing. Source is in the dev VM
checkout `/mnt/server/workspace`; app code and templates are in
`daschy/server-myapps`. Use the harness SSH/file tools for that VM, never a host
or prod checkout.

```bash
branch=feature/myapp-<name>-<issue>-<slug>
bash "$MYAPP_SKILL_DIR/scripts/dev-git.sh" --repo /mnt/server/workspace -- git fetch origin
bash "$MYAPP_SKILL_DIR/scripts/dev-git.sh" --repo /mnt/server/workspace -- git switch -c "$branch" origin/main
```

Create `app-<name>/` from the repo's templates. Define its arbitrary stack in
`README.md`, `app.yaml`, `compose.template.yml`, pipeline/test scripts, and
`VERSION` (starting at `0.1.0`). Label each owned Compose service
`com.ertola.myapp=<name>` and give each a real healthcheck. Document stable
health and landing-page identity markers. Do not assume a language or runtime.

`develop.sh` validates/tests, commits and pushes through `dev-git.sh`, then creates
or verifies a normal, non-draft PR with the expected branch, `main` base, app path,
and exact head SHA before any dev Compose mutation. It never marks a draft ready.
When present, `app-<name>/compose.dev.template.yml` is rendered as a separate,
read-only dev override for Compose validation/startup; cleanup removes that generated
file, and the production deploy path ignores it. Use `preflight.sh dev` to check
only the dev target; the no-argument preflight continues to check both targets.
No separate PR creation is needed. A failed push or PR check stops before dev
deployment. Never bump `VERSION` only to trigger CI.

## Release checks

Before prod changes, require passing PR checks, merged app tree matching the
accepted dev tree, an immutable semantic version, a successful workflow for the
exact release commit, both `linux/amd64` and `linux/arm64` manifests, and equal
digests for the version tag and `:latest`. `inspect-release.sh` resolves the
latest eligible version when omitted; `verify-release.sh` checks the accepted
tree, digest, version, and platforms.

For Rust multi-arch builds, treat QEMU `SIGSEGV` as a possible emulation/build
platform symptom, not proof of a compiler defect. Cross-compile from
`BUILDPLATFORM` and map `TARGETARCH` to its target triple and linker.
Run tests natively. Verify the copied binary path and both registry manifests.

## Production deployment

`deploy.sh` preserves or allocates the prod port, backs up the root/app Compose
files, non-secret config, and the previous deployment record, promotes only
accepted config, renders Compose from the merged release, and pulls/starts only
owned services using prod credentials. It never copies `.env`, data, logs, or
app backups. An unchanged active Caddy route requires no reload for an image
update: check public DNS, HTTPS and accepted health/landing markers directly.
For a route change requiring activation, record the running release with
`caddy_reload_pending: true` before the pause, then clear it after reload and
public checks. A deployment failure restores the saved record with
Compose/config/Caddy.

On the first prod deploy, `homarr-sync.sh add <name>` creates the catalog entry
if needed, adds one MyApps tile, and verifies the board before Caddy changes.
Failure is non-blocking but recorded as pending and retried on a later prod
operation. Later releases leave the tile unchanged. After prod removal, use
`homarr-sync.sh remove <name>`; it removes only the tile, not the catalog entry.

Production Caddy updates use `ensure`: preserve an existing prod route and add
only on first deploy. Remove the dev route by default; `--keep-dev` instead
ensures the dev route and preserves its runtime. The choice is frozen in the
pending release. If Caddy changes, persist the original Caddy and Compose/config
snapshots and pause for the user to reload. Resume the same pending release;
never replace its backup. After resume, check public DNS, HTTPS, and response
markers, then clear `caddy_reload_pending` in `deployment.json`. A changed route
on resume requires another user reload. If public verification fails after a
confirmed reload, leave the release and pending manifest for troubleshooting;
the running Caddy process cannot be restored by editing its file alone.

A pending dev-only route activation belongs to an operational follow-up, not
the acceptance gate of an already approved and publicly verified prod feature.
Do not clear an actual pending activation merely because the route is now in
the Caddyfile: verify the loaded route, not just its source file.

Caddy validation uses the reviewed local image with syntax-only values for
`ACME_EMAIL`, `DOMAIN`, and `CLOUDFLARE_API_TOKEN`. Never give real credentials
to the validator.

## Operations and recovery

- `status.sh <name> <dev|prod>`: read-only service, route, and DNS status.
- `logs.sh <name> <dev|prod>`: bounded, redacted logs; read-only.
- `restart.sh <name> <dev|prod>`: explicit request, named services only, then
  health check.
- `rollback.sh <name> [version]`: explicit approval; only the recorded previous
  release is allowed.
- `rollback.sh` stops while a deployment is pending Caddy reload; resume that
  frozen deployment before starting a rollback.
- `cleanup-dev.sh <name>`: removes only the named dev services, Compose fragment,
  runtime, acceptance record, and dev route. It runs after verified prod; a
  failure leaves prod deployed and is retried separately.

Dev/prod per-app and shared remote locks use a writable per-user directory under
`/tmp`; they do not depend on privileged `/run/lock` setup. On failures restore
Compose/config/Caddy and deployment identity together when safe, preserve prod
data, and retain pending state if restoration is incomplete. See
`cicd-state-machine.md` for resume rules.
