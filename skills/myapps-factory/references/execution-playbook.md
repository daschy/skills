# Execution playbook

Use the applicable section before starting a stage, bootstrapping a new app,
publishing/deploying a candidate, or resuming interrupted work. This document
defines preflight, development, acceptance and resume operations without imposing
a toolchain or infrastructure. It extends the core
[flow](../SKILL.md); [artifact handoffs](cicd-artifacts.md) define what each stage
must preserve. These are procedural gap closures, not newly implemented automation.

## A. Stage-scoped preflight

Check these before the next mutation, using safe inspection through project-owned
interfaces. Recheck when the candidate, target, permissions or checkpoint changes.

1. **Request and checkpoint:** identify the exact story, app, authenticated actor,
   current owner and next unmet gate. For initial story creation, establish trusted
   request/project/app scope and deduplication first; obtain and read back the story
   identity before any app-source/environment mutation. Honor dependencies,
   pause/cancel and outstanding questions before proceeding.
2. **Source boundary:** establish the approved repository, app paths, relevant shared
   inputs, base and change branch. Work on a non-`main` branch, never a production
   source checkout. Inspect existing changes; isolate unrelated work rather than
   discarding it or including it in the candidate.
3. **Actual method:** find the project's next-stage command/interface and inputs.
   Check required tools/versions and declared test/build/CI policies against the
   actual environment. Availability is not execution, and execution is not a pass.
4. **Target identity:** establish the selected account/project/environment and owned
   resources from trusted configuration and platform observations. Verify transport
   trust where applicable. Similar names or a matching resource-name prefix alone
   do not prove ownership.
   Before requesting credentials or replacement keys, inspect the selected method's
   actual configuration, secret references and previously recorded overrides. A
   default may be stale while the established operation used another trust store.
5. **Permission and secrets:** confirm each distinct capability needed for this
   stage using a bounded, target-scoped read-only call through its approved interface
   before lengthy work or mutation. A successful VM/SSH identity check does not prove
   GitHub/source, tracker or CI authorization. If any required interface is unavailable,
   stop before mutation and report that capability blocker; do not infer access from a
   different service or try an unapproved credential path. Keep controller/tracker
   credentials out of app builds, tests, hooks and builder context. Use trusted secret
   references; never print a key to prove it exists. Some supported harnesses require
   `GH_TOKEN`/`GITHUB_TOKEN` even when the CLI is authenticated; check the documented
   contract, populate a process-only `GH_TOKEN` from `gh auth token --hostname
   github.com` when that interface explicitly supports it, and never print or persist
   the token. Verify other credential paths, such as Git helpers, independently.
   For a Komodo-backed operation, read the configured env file into the controller
   process and use `KOMODO_ADDRESS`, `KOMODO_API_KEY` and `KOMODO_API_SECRET` with
   `X-Api-Key` and `X-Api-Secret` request headers. The verified discovery shape is
   `POST <address>/read` with JSON `{"type":"ListStacks","params":{}}` (and the
   corresponding `ListDeployments` or `ListServers` request). Search stack service
   entries as well as top-level names: Caddy may be a service, not a stack name.
   Print only resource IDs, names and relevant service metadata. Empty discovery
   establishes only what this credential can see, not that the resource is absent
   from the installation. Discover and verify the exact execution schema and
   resource permission before any restart; this read-only recipe does not prove
   restart capability.
6. **Concurrency and bindings:** acquire the app reservation and relevant shared
   mutation coordination. Check resource/endpoint allocation against current state;
   retain production bindings unless their change is explicitly approved.
   A short-lived operation lock does not replace the durable story reservation.
   Coordinate shared changes using the existing participants' lock/capability,
   not an unrelated new lock that other writers do not honor.
7. **Side effects and recovery:** enumerate affected resources, data/schema changes,
   required snapshots, irreversible steps and safe stopping points. For production,
   apply the separate [release and recovery gates](release-and-controls.md).
8. **Evidence and notification:** establish where to persist checkpoints and actual
   results, how to read back writes, and the trusted notification destination.
   Missing delivery/readback capability must be reported, not guessed or invented.

**Ready when:** the next action has a known method, exact target, permitted scope,
current ownership and a way to record/read back its outcome. Otherwise stop at the
unmet prerequisite. Do not contact or require access to production merely to begin
source development. Later-stage setup can remain an explicit future blocker.

## B. Bootstrap a new app

For an existing app, preserve its established structure and go to section C. For a
new app, inspect existing project templates and supported deployment conventions;
resolve material product/architecture choices before creating app-specific code.

Create or document, in the project's existing formats:

- **Boundary and identity:** app identifier, source location, owner, story and change
  branch; shared registration changes only where required and within scope.
- **App instructions:** purpose, expected behavior, local/dev operation, applicable
  standards and actual prerequisites. Distinguish implemented behavior from plans.
- **Build and start:** reproducible project-owned entry points and artifact identity,
  including supported deployment targets required by the project.
- **Meaningful tests and acceptance:** methods tied to the story and preserved
  behavior; use the selected app's development conventions, not a universal runner.
- **Health and identity:** observable readiness and version/app identity through the
  project's interfaces. Record expected public/user-facing behavior where relevant;
  generic success or static markers alone cannot prove story acceptance.
- **Configuration and secrets:** non-secret inputs, environment-specific mapping,
  required secret references, and which environment owns each value.
- **Data and migrations:** isolated dev/test data, persistence boundaries, migration
  behavior and the separately gated production migration/recovery requirements.
- **Release integration:** project version/release policy, required CI checks and
  artifact publication, deployment registration and narrowly scoped resource ownership.
- **Operational handoff:** approved endpoint/routing setup, status/log collection,
  production verification, recovery and scoped dev-cleanup procedures.

This does not mandate a particular manifest, folder name, version file, image,
database, framework or host. Missing deployment infrastructure requires an explicit
setup decision; app bootstrap is not a grant to administer the host or VM lifecycle.
Do not bump a version merely to cause CI to run.

**Ready when:** app-owned build/test/start and identity methods are defined, required
registration changes are in scope, and the next stage's prerequisites are met.
Document missing later-stage capabilities instead of pretending a template provides
working deployment or inventing successful checks.

## C. Source-to-PR-to-dev handoff

Follow this development sequence using a **normal, non-draft PR**:

1. Read the existing branch/PR and current candidate. Plan a bounded app change and
   necessary shared-input changes against the literal acceptance outcomes.
2. Implement through the app's development practices. Run project-required pre-PR
   validation/build/tests at their defined stage and retain actual results. Checks
   requiring a pushed candidate or CI remain pending until they actually run;
   honor the repository's ordering rather than assuming every app can test locally.
3. Inspect the diff and candidate inputs. Commit only intended changes; keep unrelated
   staged/worktree changes isolated. Build/deploy from that committed candidate or
   an immutable snapshot demonstrably matching it, not an untracked working copy.
4. Push through the approved source interface, then create or reuse the normal PR.
   Read back repository, base, branch, exact head and relevant diff. A failed or
   uncertain push/PR write blocks deployment until reconciled; do not open a second
   PR or infer success from a locally created commit.
5. Before dev mutation, verify stage-specific prerequisites and any required
   predeployment checks. Use project policy to determine these; never disable a
   check merely because the selected tool does not enforce it. When a frozen
   archive/hash check fails, preserve that artifact and compare paths, file contents
   and executable modes against the committed tree and verified source snapshot.
   Diagnose the cause before retrying. If a corrected package is needed, create a
   new candidate-bound input and record its own hash; do not edit the old receipt,
   relax the check, or treat equal contents as proof when modes/paths differ.
6. Deploy only selected owned dev resources and approved configuration. Preserve
   existing production and unrelated apps. Persist the candidate and unfinished
   activation/routing steps before a required operator handoff.
   Do not switch or overwrite a shared checkout belonging to another app/story.
   Use an authorized isolated worktree, immutable app-only snapshot or equivalent
   project-native isolation. Record the shared checkout's revision, branch and
   cleanliness before/after, plus relevant shared configuration/resource identity.
7. Observe actual running identity, configuration, all required owned-component
   health and effective endpoint. An existing route must resolve to the expected
   app/candidate; an unchanged configuration file alone proves nothing.
8. Continue through the core flow's full story-specific acceptance and independent
   review. Health/landing checks are useful observations, not substitutes
   for meaningful tests, real UI behavior or fresh-context review.

**Ready for the mapped test-ready state only when:** every mandatory core gate and
project-required check has passed for the current candidate, both story/change
request evidence publications are read back, and the exact mapped tracker
transition is confirmed. A deployed dev instance is not itself test readiness.

## D. Resume at the earliest unmet gate

Read durable evidence **and current remote state**. The following are conceptual
conditions, not required database states or permission to replay operations:

- **Intent exists, no work started:** verify eligibility/ownership and perform
  discovery. Reuse the existing story; resolve product questions before implementation.
- **Source work exists:** reconcile base, branch, intended diff and committed inputs.
  Finish the candidate; do not discard unrelated changes to make the tree look clean.
- **Candidate committed, push/PR uncertain:** read exact remote branch/PR before any
  retry. Resolve ambiguity rather than producing duplicate branches or PRs.
- **Dev mutation/routing pending:** retain the original candidate, configuration and
  snapshots. Reconcile actual runtime/route; execute only the outstanding authorized
  step. Operator acknowledgment must match this pending operation and be verified.
- **Dev running, acceptance missing:** verify current identity, then run the mandatory
  gates. Do not redeploy merely because acceptance was interrupted.
- **Verification failed:** preserve the observed failure and apply the bounded repair
  path for code defects; capability/authority/unknown-state blockers require resolution,
  not blind attempts to obtain a green result.
- **Verified candidate awaiting approval:** keep it reserved and unchanged. Process
  only valid approval, explicit rework, pause or cancel; do not start the next same-app
  story against that candidate.
- **Approval exists, release build missing:** revalidate candidate/configuration and
  human authority; run/read the exact approved release build. Approval does not let
  another version, stale run or unreviewed merged input stand in for that build.
- **Production operation pending:** follow its frozen operation and original recovery
  plan. Reconcile actual state before choosing the remaining step or bounded recovery;
  do not replace snapshots or resolve “latest” to a different release on resume.
- **Production verified, housekeeping pending:** verify current ownership and retry
  only the pending scoped cleanup/integration. Keep production deployed; protect a
  newer run's resources and preserve required evidence/recovery material.
- **Paused/canceled or recovery unresolved:** apply the operator-control contract.
  A killed agent, lane label or missing local process is not proof of a safe stop.

**Ready to continue when:** observed state identifies one authorized next action
and its exact inputs. Conflicting, stale or unknown state is an explicit blocker,
not an invitation to restart the whole flow.

## E. Diagnose before repairing

Classify the actual failure and preserve its evidence:

- **App defect:** reproduce against the same candidate where possible, fix the
  cause within scope, count the repair attempt and repeat all mandatory gates.
- **Build/tool/platform failure:** inspect the actual toolchain/target and native
  evidence before changing application logic. A platform symptom is not proof of a
  language/compiler defect. Follow the project-supported build method or report
  the missing capability; do not silently switch the target or test environment.
- **Authorization or external service failure:** verify trusted scope and required
  capability. Ask for the necessary human action when it cannot be retrieved or
  repaired within existing authority. Do not fabricate remote results.
- **Unknown mutation outcome:** use read-only reconciliation of the exact target.
  Preserve the operation/checkpoint and stop if the result remains uncertain.

**Ready when:** the failure is sufficiently grounded to choose an authorized repair,
resume action or explicit blocker. Repeated random implementations, weaker tests
or suppressed errors are not diagnosis.

## F. Reuse a helper without importing its limitations

When an implementation task explicitly needs a helper, inspect its source and
dependencies before choosing it. Include all required source, policies and setup
instructions locally as a separately documented adapter before use. Fetching a
missing implementation from another skill or repository at runtime is not a
self-contained package. Confirm:

- it fits the actual project and stage, with identities/paths/platform choices
  selected by trusted configuration rather than inherited defaults;
- its change request, mapped test-ready/completion states, approval, migration,
  ownership and data rules match the current flow, not superseded legacy behavior;
- credentials and host capabilities remain outside app/model execution;
- pending operations preserve original snapshots and reconcile unknown outcomes;
- failure/recovery, cleanup and external writes have truthful observed outcomes;
- compatible isolated validation and separate operating/activation authority exist
  before its execution is claimed or it is enabled on a target.

**Ready for reuse when:** the adapter's scope, compatibility, limitations and
validation are explicit. Prior operation in another setup is not proof of
compatibility with the selected project's contract.
Copying a helper into the package is distinct from executing/installing it or
granting it operational authority. Writing this playbook does not execute or
activate anything, change infrastructure or create demonstration apps.

## G. Operational reuse checks

These checks apply to an explicitly selected project adapter, not a mandatory
language, transport, container engine or router for all apps.

- **Transport and keys:** when SSH is selected, distinguish the client identity
  key from the server host pin. Verify key presence/readability without revealing
  private material. Inspect the selected helper's effective settings and prior
  successful invocation/configuration, including explicit per-run overrides, before
  concluding a key or trust pin is missing; a stale default can differ from the
  trust file the approved workflow actually used. Reuse an existing pin only within
  authorized scope, preserve strict host checking, and record its provenance and
  limits. A saved pin proves continuity with that record, not fresh independent
  console attestation. Never derive replacement trust from the failing connection
  or silently promote an override to persistent configuration. First use a bounded
  read-only identity check; success does not deploy an app.
- **Invocation and failure:** preserve argument boundaries, avoid brittle nested
  shell interpolation, and enforce the underlying operation's failure status.
  Record inner/outer exit statuses where wrappers exist. Test the failure path
  with isolated fixtures before relying on it; later output must not turn a failed
  operation into a success. A failed port/resource probe means unknown occupancy,
  not an empty/free set. Validate identifiers and resource ranges strictly.
  For Docker dev port allocation, collect both rendered Compose reservations and
  live listeners (`ss -ltnH`) on the target, then choose an unused approved port
  under the shared mutation lock. Preserve the service occupying a conflicting
  port; change only the candidate's binding and owned dev route. Propagate SSH,
  parser and listener-query failures instead of using `|| true` or `set +e`.
  With ripgrep, use `--no-filename` for filename suppression: `-h` prints help and
  can silently turn an occupancy probe into unusable text. Regression-test occupied
  ports and failed probes, including calls made inside an `if` or substitution,
  where relying on Bash `errexit` alone can mask a failure.
- **Stage-scoped setup:** inspect the actual native builder/target and authorized
  commit identity before use. Do not require production connectivity for dev-only
  work or assume a tracker CLI when another approved interface is selected.
  Before first startup with a bind-mounted configuration directory, compare the
  required config path with the effective mount and container UID/GID. An empty
  mount hides image defaults. Initialize only absent dev configuration from the
  app's documented example, preserve existing selections/database, and grant write
  ownership only on the app-owned writable directory; never recursively change a
  shared source checkout or real-data mount.
- **Capability boundary:** keep tracker/controller credentials outside app source,
  tests, builds, hooks and model contexts. A credential relay into a remote Git
  process is not automatically an isolated capability. Use the approved narrow
  source interface rather than copying a legacy relay without threat review.
- **Evidence and diagnostics:** bind candidate, configuration and resulting artifact
  to trusted runtime observations and real story-specific checks. Bounded/redacted
  logs and health/landing markers are useful diagnostics, not behavioral acceptance
  or proof that every secret was removed. Minimize collected data first.
- **Resume and recovery:** preserve original snapshots and pending-operation identity.
  Reconcile uncertain writes with fresh exact-target reads before retrying; do not
  repeat a successful push/deployment because an immediate read was stale. Keep
  verified deployment, pending route activation and post-release cleanup separate.

Record helper source/version/hash and required dependencies, selected scope and
negative-test results. Distinguish **inspected**, **copied**, **fixture-tested**,
**executed on the target**, **integration-verified** and **blocked**. None implies
the next. These instructions do not bundle executable adapters or activate them.
