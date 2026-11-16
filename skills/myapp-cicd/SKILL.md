---
name: myapp-cicd
description: Deprecated and retained for compatibility. Use myapps-factory for new MyApp development, testing, deployment, or troubleshooting work.
compatibility: Requires Bash, Python 3, authenticated `gh` (`GH_TOKEN` or `GITHUB_TOKEN`), SSH, and `MYAPP_*` variables. The agent has VM-only access; Project 7 writes require the authorized Zosia identity.
---

# MyApp CI/CD

> Deprecated: use `myapps-factory` for new work. This package remains available for compatibility with existing users.

The workflow and its helpers are in this package; app code and templates are in
`daschy/server-myapps`. No chat history or external skill is required. Set
`MYAPP_SKILL_DIR` to this directory before running scripts.

## Invariants

- Edit `/mnt/server/workspace/` on dev only. Never edit source on prod.
- Start each app change from a Project 7 story and non-`main` branch. Push through
  `scripts/dev-git.sh`; verify a normal, non-draft PR before deploying to dev. It
  must match the candidate branch, `main` base, app path, and exact head SHA before
  any dev Compose mutation. Never auto-mark a draft ready.
- Only Zosia writes Project 7 items. Set `Test` after dev is healthy and before
  requesting testing; set `Done` only after LLM checks and explicit human approval.
- Dev and prod VMs are always running. Never manage VM lifecycle or access the
  macOS host or its Docker socket.
- Dev commands are approved by default. Prod deploy and rollback require
  `MYAPP_DEPLOY_APPROVED=1` and `MYAPP_ROLLBACK_APPROVED=1`, respectively.
- Dev ports use `19001-19999`; preserve prod ports or allocate `18000-18999`.
- Production uses the merged PR and GHCR image with `linux/amd64` and
  `linux/arm64` manifests. Secrets stay in the owning VM's `/mnt/server/vm/.env`;
  never print or copy them.
- Scripts lock app operations and shared checkout, Compose, port, and Caddy
  mutations. Do not run those mutations concurrently across apps.

## Run or resume

1. Run `"$MYAPP_SKILL_DIR/scripts/preflight.sh dev"` for dev-only work; run
   `preflight.sh` (all targets) before a release stage. Stop on failure.
2. Read `references/cicd-state-machine.md` and inspect the current Git, PR,
   Actions, GHCR, Compose, Caddy, deployment, and cleanup state.
3. Create or update the Project 7 story and verify `In Progress` before mutation.
4. Continue from the earliest unmet gate. Use the bundled scripts; never replay a
   completed mutation.

## Develop and test

For a new app, follow `references/operations.md#new-app-bootstrap`. Work in the
dev VM checkout and use optional stack-specific harness skills only when useful.

```bash
source "$MYAPP_SKILL_DIR/scripts/myapp-lib.sh"
myapp_ssh dev bash -lc 'cd /mnt/server/workspace && bash .agents/skills/myapp-cicd/scripts/validate-app.sh <name>'
bash "$MYAPP_SKILL_DIR/scripts/develop.sh" <name> --branch <story-branch> \
  --health-marker '<health response text>' \
  --root-marker '<landing-page text>'
```

`develop.sh` tests, commits and pushes the candidate, creates or verifies a normal,
non-draft PR, and validates its branch/base/app path/head SHA before dev Compose.
When `app-<name>/compose.dev.template.yml` exists, the dev workflow renders and
passes it only to dev Compose validation/startup; cleanup removes the generated
override. Production deployment does not read this file.
Choose stable markers from the app README or tests. Add `--root-path <path>` to
both `develop.sh` and `accept.sh` when the landing page is not `/`. If Caddy
changes, `develop.sh` stops with `awaiting-caddy-reload`. Wait for the user to
reload it, then resume the same branch with
`--confirm-caddy-reload`; the pending candidate preserves its markers.

After dev is healthy, move the story to `Test` before asking for LLM or human
testing. After testing, record acceptance:

```bash
bash "$MYAPP_SKILL_DIR/scripts/accept.sh" <name> \
  --health-marker '<health response text>' \
  --root-marker '<landing-page text>'
```

`accept.sh` rechecks health, public identity, image provenance, and config before
writing `acceptance.json`. Any source or accepted-config change requires a new
acceptance. An HTTP success code alone does not prove app identity.

## Release and deploy

Require checks and review on the normal PR, then wait for explicit human approval
before merging to `main`. Never convert a draft automatically. Verify the merged app tree, immutable version
and `:latest` digest, and both image platforms with `inspect-release.sh` and
`verify-release.sh`. If no version is specified, deployment uses the latest
eligible version.

Only an explicit prod request authorizes deployment. For an image-only update
that must retain existing production settings and database, pass
`--preserve-prod-config --keep-dev`. Specify the approved strict semantic version explicitly for this image-only path.
Eligibility is its app-changing PR merged to main and a version newer than the
actual deployed release, with matching immutable digest, both platforms and OCI
source/version/app-tree labels. Historical Dev acceptance is preserved, not
rewritten or required to match the newer image. The release records merged-PR
provenance with no fabricated `accepted_commit`. Ordinary configuration promotion
still requires candidate-bound Dev acceptance. This skips dev-to-prod config promotion,
checks the live production config checksum against its deployment record and
again after startup, and leaves production config untouched during recovery.
The configuration-preservation choice is frozen across a pending-route resume.
Do not use ordinary config promotion when dev contains synthetic selections or
runtime databases that belong only to dev.

```bash
env -u MYAPP_CADDY_RELOADED MYAPP_DEPLOY_APPROVED=1 \
  bash "$MYAPP_SKILL_DIR/scripts/deploy.sh" <name> [version] [--keep-dev]
```

The script backs up prod Compose/config/state, deploys only owned services, and
checks digest and health. A Caddy reload is required only for a configuration
change not yet activated. An existing, unchanged active route needs no reload
for an image update; verify its public response directly. When a route change
requires a pause, record the running release with `caddy_reload_pending: true`;
clear the flag after activation and public checks. A failed deploy restores the backed-up record. On
the first prod deploy, it syncs the Homarr MyApps tile before Caddy changes; a
failed sync is pending and does not block a healthy deployment. It preserves an
existing prod Caddy route, adds one only on first deploy, and removes the dev
route by default. Pass
`--keep-dev` to preserve the dev runtime and ensure both dev and prod routes;
that choice is frozen across a Caddy-reload resume. The script pauses for a user
Caddy reload when needed. Resume only that pending release with
`--confirm-caddy-reload` after the user confirms the reload. Scripts ignore the
legacy `MYAPP_CADDY_RELOADED` variable; it cannot acknowledge a reload.
Track dev-route activation separately from production feature acceptance: a
dev-only route change does not make an approved, tested, publicly verified prod
feature unfinished. Keep the route follow-up on its operational story. A route
in the file is not proof that Caddy has loaded it; retain a real pending change
until activation is verified.
If DNS, HTTPS, or identity checks fail after reload, keep the running release
and pending record for troubleshooting; do not start a fresh deploy or rollback.

After public verification, the script runs `cleanup-dev.sh`. Retry cleanup alone
if it fails; do not roll back healthy prod. After an app is removed from prod,
run `scripts/homarr-sync.sh remove <name>` to remove its tile.

## Operations

- `status.sh` and `logs.sh`: bounded, read-only inspection.
- `restart.sh`: explicit request; named services only, then health check.
- `rollback.sh`: requires `MYAPP_ROLLBACK_APPROVED=1` and restores the recorded
  previous release. Rollback is blocked while a deployment is awaiting Caddy
  reload; resume or complete that frozen deployment first.

Use `references/cicd-state-machine.md` for recovery. A pending activation is
incomplete for its changed routes; report prod acceptance and dev activation
separately. Preserve prod data and release
identity on failure; report any restore or cleanup that remains pending.

## Report

Report the Project 7 story, phase, PR and commits, version/digest/platforms,
dev/prod ports, Compose and health results, Caddy/DNS/HTTPS, Homarr sync, rollback,
and dev cleanup status.

## References

- `references/operations.md` — app bootstrap, release, and operation details
- `references/cicd-state-machine.md` — resumable states and recovery
- `references/project-stories.md` — Project 7 story rules
- `references/homarr.md` — Homarr add/remove behavior
- `references/deployment-state.md` — deployment record fields
