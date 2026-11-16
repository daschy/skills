# MyApp Pipeline Cutover

**Last recorded status (2026-09-09):** VM/SSH cutover completed; validator preload
and first MyApp deployment were pending at that checkpoint. Verify current state
before continuing.

This guide installs the approved MyApp pipeline without changing existing
server services. The dev and prod VMs remain always running after installation;
Zosia never controls their lifecycle.

The server-specific delivery workflow is maintained in the
[daschy/skills MyApp Delivery Workflow](https://github.com/daschy/skills/blob/main/docs/workflows/myapp-delivery.md).

## Phase 1: offline validation

Run from `/Users/Shared/server`:

```bash
bash myapps/tests/run.sh
docker compose -f myapps/dev/compose/compose.yml config --quiet
docker compose -f myapps/prod/compose/compose.yml config --quiet
git diff --check
```

Run from the nested source repository:

```bash
cd /Users/Shared/server/myapps/dev/workspace
bash ci/tests/run.sh
git status --short
```

Expected: all tests and Compose checks pass, and the nested repository is clean
on `main`. These commands do not start a VM, reload Caddy, deploy an app, or
touch existing runtime state.

## Phase 2: user-approved live cutover

Stop after each verification failure. Do not proceed to the next step until the
user has reviewed the output.

1. Confirm that `192.168.0.6` and `192.168.0.5` are reserved for dev and prod,
   respectively, and do not conflict with another LAN device.
2. Copy `myapps/dev/vm/.env.template` to `myapps/dev/vm/.env` and
   `myapps/prod/vm/.env.template` to `myapps/prod/vm/.env`. Fill in VM addresses, the
   package-read credential, app variables, and the reviewed local
   `MYAPP_CADDY_IMAGE` reference manually. Ensure that validator image is already
   present in Zosia2; validation never pulls it automatically. Never commit
   either file or paste its values into a conversation.
3. Create the one shared Zosia2 SSH key without replacing an existing key:

   ```bash
   zosia2/vm/init-myapp-ssh.sh key
   ```

4. Provision the two new VMs from the host:

   ```bash
   myapps/dev/vm/provision.sh
   myapps/prod/vm/provision.sh
   ```

   Verify `limactl list` shows both `dev` and `prod` as running. Existing VMs
   and services must remain unchanged.
5. Capture trusted VM host keys:

   ```bash
   zosia2/vm/init-myapp-ssh.sh known-hosts
   ```

   Stop if a previously recorded host key differs.
6. Install the host-owned always-on launchd jobs after reviewing both plists:

   ```bash
   sudo myapps/dev/vm/install-dev-boot-service.sh
   sudo myapps/prod/vm/install-prod-boot-service.sh
   ```

7. Restart Zosia2 once from the host using the existing reviewed Zosia2 helper
   so its additive Caddy, skills, and SSH mounts become active. Do not use a
   skill or Hermes to restart the VM.
8. Verify SSH from the host or Zosia2 using the dedicated `zosia` account,
   strict host-key checking, and the ignored key path. Confirm that dev sees
   only `/mnt/server` and `/mnt/apps-my` for its roots, prod sees only its own
   roots, and neither VM sees `shared/vms`.
9. Verify `myapps-factory` is installed in the `engineer` Hermes profile and its
   bundled scripts and references are present in that installed package. Verify
   built-in Hermes skills remain available. Treat `myapp-cicd` as deprecated.
   Verify no active skill contains `limactl`, host Docker commands, Caddy Admin API
   calls, or Pi-hole writes.
10. Validate the mounted Caddyfile with the production Caddy image and real
    environment values. Do not reload Caddy yet; the marker-only change has no
    routing effect.
11. Review the complete mount, credential, skill, Compose, and Caddy diffs with
    the user. A first real MyApp development request and every production
    deployment remain separate explicit approvals.

## Execution record — 2026-09-09

Completed:

- `dev` is running at `192.168.0.6`; `prod` is running at `192.168.0.5`.
- Both VMs have the declared mounts and Docker 29.8.0.
- Hermes has `/mnt/skills`, `/mnt/ssh`, and `/mnt/caddy` and successfully SSHs
  into both VMs as `zosia` with strict host-key checking.
- The `dev` and `prod` launchd jobs are installed and their latest runs exit 0.

Pending at that checkpoint:

- The pinned `MYAPP_CADDY_IMAGE` is configured in Zosia2 but has not yet been
  preloaded into the Zosia2 Docker daemon. Preload it explicitly, then verify
  it with `docker image inspect`; validation must use `--pull never`.
- No Caddy reload, MyApp route, or production application deployment has been
  performed.

## Infrastructure rollback

If the cutover itself must be reversed, perform only these host actions after
reviewing the exact target names:

```bash
sudo launchctl bootout system/com.ertola.dev
sudo launchctl bootout system/com.ertola.prod
limactl stop -f dev
limactl stop -f prod
```

Restore only the new Zosia2 YAML/Compose additions and the new launchd plists
through a reviewed Git change, then restart Zosia2 with its existing helper.
Do not delete VM disks, runtime roots, credentials, source, or existing service
data. Existing `zosia2`, management, DNS, Caddy, and server Compose
services must remain untouched.
