# MyApp Delivery Workflow

## Purpose

Develop, test, release, deploy, troubleshoot, restart, and roll back MyApps
under user supervision. Hermes runs in Zosia2, works through SSH in the dev and
prod VMs, and delegates deterministic CI execution to a local GitHub Actions
runner in the isolated CI VM.

This document records the server-specific deployment contract for the reusable
[MyApps Factory skill](../../skills/myapps-factory/SKILL.md). It is project context,
not part of the installable skill package.

## Owner and triggers

- **Owner and approver:** server administrator.
- **CI control plane:** GitHub Actions.
- **VM operations and exception handling:** Hermes in Zosia2.
- **Develop:** `develop <name>` or an equivalent explicit request.
- **Deploy:** `deploy <name> [version]` or an equivalent explicit request.
- **Troubleshoot:** `troubleshoot <name> in <dev|prod>`.
- **Restart:** `restart <name> in <dev|prod>`.
- **Rollback:** `rollback <name> [version]`.

When deployment omits `version`, Zosia resolves the latest eligible successful
semantic version once and freezes that target. A push, merge, Actions run,
schedule, health event, or inferred intent never authorizes production.

## Inputs

The workflow consumes:

- a validated logical name mapped to `app-<name>/`;
- the exact accepted source commit, `app-<name>/` Git tree hash, and development
  configuration checksum;
- the app's `VERSION`, Dockerfile, tests, configuration contract, and pipeline
  commands;
- the root and per-app Compose files for the target VM;
- required variable presence from the target VM's ignored `.env`;
- the successful GitHub Actions run, semantic version, and GHCR digest;
- the active production deployment record and configuration backup; and
- an explicit user instruction for every deployment, rollback, destructive data
  operation, or unrelated production-system change.

The offline installation and user-gated live setup are documented in
the [server CI VM cutover guide](https://github.com/daschy/server/blob/master/docs/workflows/ci-vm-cutover.md).
No cutover step is implied by a code commit or by a successful offline test.

## Environment layout

| VM | Host source | Guest path | Mode |
|---|---|---|---|
| Dev | `/Users/Shared/server/myapps/dev` | `/mnt/server` | read/write |
| Dev | `/Users/Shared/server/myapps/dev/runtime` | `/mnt/apps-my` | read/write |
| Prod | `/Users/Shared/server/myapps/prod` | `/mnt/server` | read/write |
| Prod | `/Users/Shared/server/myapps/prod/runtime` | `/mnt/apps-my` | read/write |

`shared/vms` remains exclusive to Zosia/Zosia2 and is not mounted into either
application VM.

The `server-myapps` repository occupies `/Users/Shared/server/myapps/dev/workspace/`
directly and appears in dev as `/mnt/server/workspace/`. It is ignored by the
parent server repository and is not visible in prod.

Each VM has one Compose project at `/mnt/server/compose/compose.yml`. It includes one
tracked `/mnt/server/compose/compose.<name>.yml` fragment per active MyApp. Compose
2.20 or newer is required for `include`. All app services join the environment's
shared Docker network.

Default runtime paths are:

```text
/mnt/apps-my/<name>/
├── config/
├── data/
├── logs/
├── backups/
└── state/
```

All VM environment values are variables in `/mnt/server/vm/.env`. The tracked
`myapps/<env>/vm/.env.template` contains variable names and safe examples only.
Additional runtime files are introduced only when a MyApp requires them.

## Roles and access

### User

- Requests development and tests the dev URL.
- Authorizes all commands executed inside the dev VM by default, including
  tool/dependency installation, source edits, builds, tests, containers, and
  dev runtime changes. This does not authorize host, VM-lifecycle, or prod
  mutations.
- Accepts one exact committed revision and configuration identity.
- Explicitly authorizes deployment or rollback.
- Reloads Caddy on the macOS host when Zosia reports a validated pending
  Caddyfile change.
- May edit host-mounted dev or prod configuration and `.env` files directly.
- Approves production data deletion, database mutation, or unrelated production
  system changes.

### Hermes in Zosia2

- Connects as the dedicated `zosia` user over SSH to both VMs.
- Uses one ignored keypair from `zosia2/ssh/`; SSH host keys are pinned.
- Has full administrative access in both VMs through passwordless `sudo`.
- Has no macOS host shell or macOS Docker socket.
- Creates branches, commits source, opens or updates PRs, waits for checks, and
  completes the approved trunk-based release flow.
- Updates Compose and configuration, controls app containers, inspects bounded
  logs, verifies health, and performs rollback.
- Edits only exact MyApp route blocks in the narrowly mounted Caddyfile. It may
  validate but cannot reload host Caddy.
- Follows instruction-only production guardrails; these are not a hard security
  boundary.
- Owns MyApps story creation, linking, comments, and status changes in GitHub
  Project 7. Human review and approval remain required for `Done`; humans do
  not edit the board directly.

### Dev VM

- Is Hermes's remote development workstation.
- Holds the source checkout, dependencies, tests, and disposable dev images.
- Has no prod mount or persistent GitHub credential. Hermes forwards its
  repository-scoped GitHub credential only ephemerally for bounded fetch/push
  operations; a failed Git transport stops the flow without a version bump.
- Remains running independently of whether any MyApp is active.

### GitHub Actions

- Detects changed `app-<name>/` directories and processes only those apps.
- Does not fan out all apps for root template or workflow-only changes.
- Rejects a changed app whose `VERSION` was not incremented or whose semantic
  version tag already exists.
- Tests and builds from a clean `main` checkout.
- Publishes `ghcr.io/daschy/<name>:<version>` and
  `ghcr.io/daschy/<name>:latest` only after checks pass.
- Publishes both `linux/amd64` and `linux/arm64` variants in the same
  multi-platform manifest so either VM architecture can run the release.
- Associates packages with `daschy/server-myapps` using OCI metadata.
- Has no host, VM, Caddy, DNS, dev-secret, or prod-secret access.

### CI VM

- Is a separate ARM64 Lima VM with its own Docker daemon, Buildx/QEMU tools,
  runner workspace, and build cache.
- Runs the repository-scoped GitHub Actions self-hosted runner labelled
  `myapps-ci`.
- Receives source only by cloning from GitHub during a job; it has no source,
  runtime, Caddy, or SSH-key mount from the macOS host.
- Has outbound HTTPS access to GitHub, GHCR, package registries, and base-image
  registries; it has no SSH access to dev or prod.
- Is never started, stopped, provisioned, or recreated by GitHub or Hermes.
- Executes deterministic checks and builds. Hermes reviews PRs and handles
  failures or ambiguous decisions.

### Prod VM

- Remains running independently of whether any MyApp is active.
- Contains no application source checkout and never builds MyApp source.
- Pulls private images with a read-only GHCR package credential from its `.env`.
- Runs no custom controller, forced-command runner, event watcher, or Komodo
  agent.
- Is fully administered by Zosia through standard SSH.

## State model

```text
workspace
  -> dev-testing
  -> dev-accepted
  -> checks-running
  -> release-built | release-failed
  -> prod-deploying
  -> awaiting-caddy-reload (only if the Caddyfile changed)
  -> prod-deployed + dev-cleanup-pending
  -> prod-deployed + dev-cleanup-complete
  -> prod-failed
```

`release-failed` changes nothing in prod and preserves dev. `prod-failed`
restores the previous image, Compose state, and configuration where available,
then preserves dev for diagnosis. A cleanup failure never rolls back healthy
production.

## Development flow

1. Validate `<name>` as a lowercase safe identifier; reject traversal,
   symlinks, empty names, and collisions with existing or reserved services.
2. Verify that the always-running dev VM is reachable. Stop and report if it is
   unavailable; Zosia does not start VMs.
3. Serialize operations that mutate the shared working tree. Fetch `main` and
   create or reuse a short-lived branch in `/mnt/server/workspace/`. Run the
   fetch (and any later GitHub-facing Git command) through the installed
   MyApps Factory package's `dev-git.sh` helper; it forwards Hermes's ephemeral
   credential and leaves the checkout's SSH remote unchanged.
4. For a new app, scaffold from the monorepo's configuration and pipeline
   templates. Keep the app self-contained under `app-<name>/`.
5. Edit source and safe configuration templates. Put all secret values in
   `/mnt/server/vm/.env`, never in source or runtime config.
6. Run the app's tests. Increment `app-<name>/VERSION` for every releasable
   change; Hermes chooses patch or minor automatically and requires explicit
   approval for a major increment.
7. Commit and push through `dev-git.sh`, then create or reuse a normal, non-draft
   PR for the non-`main` branch. Verify its repository, branch, `main` base, app
   scope, and exact head. A failed push or missing matching PR stops the workflow
   before any dev image or Compose deployment.
8. Require a clean working tree, build the disposable dev image from that exact
   pushed commit, and record the commit, `app-<name>/` Git tree hash, and config
   checksum.
9. Allocate the lowest free dev port in `18000-18999` on the dev VM. Production
   uses its own port on a separate VM: preserve the app's existing production
   port, or allocate the lowest free port in `18000-18999` on first production
   deploy. Verify each environment's port is free on its own VM.
10. Render `/mnt/server/compose/compose.<name>.yml`, update the root include list, and
   validate the complete project with `docker compose config --quiet`.
11. Start or update every service belonging to the MyApp. The primary service is
    `<name>`; supporting services use `<name>-...`, all services carry a
    MyApp ownership label and Docker healthcheck, and supporting images are
    pre-published or external because the dev helper builds only the primary
    app image.
12. Add or update the exact `<name>-dev.lab.ertola.com` Caddy route to the dev
    VM IP and dev port. Validate the Caddyfile. If it changed, stop in
    `awaiting-caddy-reload` until the user reloads Caddy; resume the same
    operation with `develop.sh <name> --confirm-caddy-reload`.
13. Verify that the public health response matches the app's documented
    success body and that its root or documented landing route identifies the
    app. HTTP 200 alone is not enough. Then present the URL for user testing.
14. Repeat from source editing for every requested change. Each change creates a
    new clean commit and invalidates previous acceptance.
15. Record acceptance only for the exact running commit, app tree hash, and
    config checksum.

Dev and prod ports are intentionally independent. The dev port is recorded in
acceptance state; the production port is recorded in deployment state and is
the only port used by the production Compose fragment and Caddy route.

## Release and production flow

1. Receive `deploy <name> [version]` and freeze the accepted commit. If version
   is omitted, resolve the latest eligible successful semantic version once.
2. Require all checks and independent review on the normal PR. The explicit
   deployment instruction authorizes merging only this accepted revision to
   `main`; it authorizes no other release.
3. Wait for the clean `main` workflow. A PR merge may produce a new commit ID,
   so require its `app-<name>/` Git tree hash to equal the accepted tree hash.
   Stop without touching prod if checks fail, the version is not new, the app
   tree changed, or the image cannot be tied to both commits.
4. Record the approved semantic tag and expected digest. Confirm `latest` points
   to that digest before any production change.
5. Acquire `/run/lock/myapps/<name>.lock` in prod. Instruction policy forbids
   any overlapping Compose-changing operation, even for another app.
6. Verify the target VM, paths, app ownership labels, production port, required `.env`
   variables, available disk, and current deployment record without printing
   secret values.
7. Back up the current production Compose fragment and `config/`. Copy the
   accepted non-secret dev `config/` to prod. Never copy dev `.env`, data, logs,
   backups, or state.
8. Fetch the accepted app's `compose.template.yml` from the release commit and
   render prod `compose.<name>.yml` with
   `image: ghcr.io/daschy/<name>:latest`, no `build`, and the resolved production port.
   Preserve the app's supporting services, mounts, capabilities, and settings;
   add the fragment to the root include list on first deployment.
9. Validate the entire prod Compose project.
10. Explicitly pull `:latest` as part of this approved deployment. Start or
    replace only the MyApp's services with building disabled and implicit pulls
    disabled.
11. Inspect the running container's image digest and require it to equal the
    approved digest.
12. Check Docker health and `/healthz` every ten seconds for up to five minutes.
    `/healthz` succeeds only when the app can serve requests and required local
    dependencies are ready; optional external APIs do not control readiness.
13. Caddy has no static wildcard `/healthz` response. The exact-host MyApp route
    proxies `/healthz` to that app, preserving its status and response body; a
    missing route or unreachable backend must not appear healthy.
14. After the app health check succeeds, ensure `<name>.lab.ertola.com` exists
    and remove `<name>-dev.lab.ertola.com` in the same Caddyfile change. If the
    production route already exists, preserve its complete existing block and
    target unchanged; only add it when absent. Each route uses its environment's
    resolved port on the respective VM IP. Validate the Caddyfile; request one manual
    host reload if it changed. Resume a paused operation with
    `deploy.sh <name> [version] --confirm-caddy-reload` only after the user
    confirms that reload; the flag requires the matching pending release state.
15. After reload, verify wildcard DNS resolves to the Caddy server and verify the
    production `/healthz` response matches the app's expected success body and
    the root or documented landing route identifies the intended app. HTTP 200
    alone is insufficient; the helper's curl check is only a status/transport
    check, so perform this content and identity check independently. Do not add per-app Pi-hole
    records because the existing `*.lab.ertola.com` rule already covers them.
16. On the first verified production deployment, add the MyApp tile to
    Homarr's `MyApps` board through its official API and verify the board by
    reading it back. Leave the tile unchanged on later releases. Track a
    missing or failed sync as `Homarr sync: pending`; do not report the sync as
    complete without a successful readback. This status is separate from the
    verified production deployment result. When an approved production
    decommission workflow is implemented, it must remove the tile and verify
    the board readback.
17. Write `/mnt/apps-my/<name>/state/deployment.json` with version, accepted
    commit, release `main` commit, app tree hash, resolved digest, deployment
    time, config checksum, dev/prod ports, and previous release identity.
18. Report `Production: deployed` with the URL and verified identities. Release
    the prod app lock.
19. Automatically clean dev: stop and remove only that MyApp's dev services,
    remove its fragment and root include, and delete
    `myapps/dev/runtime/<name>/{config,data,logs,backups,state}`. Preserve the shared
    source checkout.
20. Validate dev Compose. Leave the dev VM running even when no app fragment
    remains.
21. Report `Dev cleanup: complete` or `pending`. Cleanup failure is retried
    separately and does not alter the production result.

Tracked Compose and Caddyfile changes remain uncommitted in `daschy/server` for
the user to inspect and commit. Zosia cannot commit them because it has no
access to the parent repository's `.git` directory.

## Image behavior and rollback

- Semantic-version tags are immutable; `latest` is mutable and moves only after
  a successful clean `main` build.
- An approved deployment is the only operation that pulls a new prod image.
- Restart and VM boot use the already-present image and never request a pull. If
  it is missing, the operation fails and reports instead of selecting a newer
  image implicitly.
- On deployment failure, restore the previous Compose fragment and config, set
  the image temporarily to the previously recorded semantic-version tag, start
  it without building or implicit pulling, and verify it.
- The next successful deployment restores the normal `:latest` reference.
- A failed first deployment removes its failed container and Compose inclusion
  but preserves any production data for diagnosis.
- Production data is never automatically removed or rolled back.

Manual `rollback <name> [version]` selects the recorded previous release by
default or an explicitly eligible immutable semantic version. It uses the same
preflight, five-minute health window, digest verification, Caddy verification,
and deployment-record update.

## Caddy and DNS workflow

- Zosia receives a narrow read/write mount of `edge/config/caddy/` at
  `/mnt/caddy`.
- Before editing, it backs up the Caddyfile, re-reads the current file, and
  changes only the named MyApp route block. Development adds/updates the dev
  hostname; production ensures the production hostname without rewriting an
  existing route.
- It validates with a Caddy build supporting the same modules as production.
- It restores the backup if validation fails.
- It cannot call the host Caddy Admin API or run a host command.
- If the validated file changed, it reports the exact diff and pauses for the
  user's manual reload. If it did not change, deployment continues without a
  reload gate. Therefore an existing production route plus an already-absent
  dev route requires no Caddy reload; removing an existing dev route does.
- After the user confirms reload, Zosia verifies the exact HTTPS route. A reload
  or verification failure leaves the operation incomplete and invokes the
  applicable restore/rollback path.
- Pi-hole's existing wildcard DNS is verification-only for this workflow.

## Troubleshooting and restart

Troubleshooting starts only on a user request, except that a failing deployment
collects the same bounded evidence synchronously before rollback. Production
troubleshooting is read-only until the user requests an action.

Hermes may collect:

- the deployment record, running image ID, and resolved digest;
- container state, health, uptime, exit code, and restart count;
- bounded Docker and application logs;
- Caddy route, wildcard DNS answer, and HTTPS result;
- CPU, memory, and disk usage; and
- configuration checksums and required-variable presence, never secret values.

Log retrieval defaults to a small recent window and is capped at 24 hours,
2,000 lines, 1 MiB, and 10 seconds. Compose uses rotated Docker logs, such as
`json-file` with explicit `max-size` and `max-file`. Hermes never edits logs.

An explicit restart targets only services owned by the named MyApp, disables
pulling, and applies the same five-minute health verification. A functional bug
is reproduced and fixed in dev, then released normally; production source is
never patched.

There is no scheduled health poll, custom event watcher, incident callback, or
automatic unhealthy-container restart in v1.

## Configuration and secrets

- Safe defaults and templates live in `server-myapps`.
- Runtime configuration lives in the environment's `<name>/config/` directory.
- All secret values live in `myapps/dev/vm/.env` or `myapps/prod/vm/.env` and use
  app-namespaced variable names.
- `.env` files, runtime roots, Zosia SSH material, and the nested source checkout
  are ignored by `daschy/server`.
- GitHub Actions never receives dev or prod runtime secrets.
- The user may edit config or `.env` on the host without entering a VM.
- A config application validates the complete Compose project, restarts only
  the named app on explicit request, waits for health, and restores the previous
  config on failure.
- Automated persistent-data backups and database-migration policy are deferred
  from v1. The `backups/` directory is reserved for future or app-specific use.

## Concurrency and guardrails

- A mutating app operation takes non-blocking Linux `flock` at
  `/run/lock/myapps/<name>.lock`; shell exit releases it. A collision stops
  before mutation and reports the app as busy.
- Shared source-working-tree mutations use a workspace lock and are serialized.
- Read-only status and bounded log collection do not require an app lock.
- There is no environment-wide Compose lock. Hermes instructions prohibit
  overlapping Compose-changing operations; this serialization is behavioral,
  not enforced.
- Before mutation, Hermes validates VM identity, canonical paths, app name,
  Compose project, ownership labels, port, accepted commit, version, and digest.
- Hermes never performs broad Docker cleanup, changes VM mounts, exposes
  secrets, patches prod source, or automatically deletes production data.
- Hermes never starts, stops, provisions, or deletes the dev or prod VM.

## Completion report

A deployment returns:

- `Production: deployed|failed`;
- production URL, version, source commit, and actual image digest;
- container, readiness, DNS, Caddy, and HTTPS results;
- previous release and rollback result when applicable;
- `Dev cleanup: complete|pending`;
- `Homarr sync: complete|pending` for the first production deployment; and
- the tracked server files left for user review and commit.

Production is deployed independently of dev cleanup. Any incomplete manual
Caddy reload or failed production verification prevents a deployed result.

## Deferred from v1

- automated persistent-data backups and database-migration policy;
- zero-downtime, blue-green, or canary deployment;
- automatic deployment on push or merge;
- scheduled monitoring and automatic unhealthy restarts;
- hard enforcement of Hermes's production permissions;
- Komodo or any custom VM controller;
- image signing, SBOMs, attestations, and scheduled rebuilds;
- production decommissioning and automatic production-data deletion; and
- environments beyond dev and prod.
