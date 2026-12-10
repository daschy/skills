# Dev deployment: preflight, repair and resume

Use before a dev deployment, or when startup or route activation fails. The user's
request authorizes ordinary reversible changes to the selected dev app; it is not
production release authority. Use the project's existing locks and retain the
same story, approved change request and exact candidate throughout.

Use Compose, host-port and mount checks only when the selected runtime uses those
features. For other runtimes, apply the project's approved method to the same
identity, ownership, isolation and readback gates.

## Actions-managed Dev handoff

Use this path when the project selects GitHub Actions to deploy to Dev. Read the
project's deployment runbook for the workflow name, inputs, and target.
If the workflow, executor, or approval gate is unavailable, record that blocker
before deployment. In an Actions-managed project, Engineer dispatches and
monitors the workflow. The workflow runner performs the update through the
configured executor, such as a scoped Komodo Action. Engineer never runs shell
deployment or rollback commands for this path.

1. **Check the selected app.** Use the actual changed file list. Any file under
   the app's project directory counts, including docs and tests. If the selected
   app has no changed files, stop its app workflow. Changes outside MyApp
   directories do not trigger app CI or automatic deployments.
2. **Choose the trigger.** For an open PR, manually dispatch the reviewed Dev
   workflow with the app, PR, exact head, successful CI run, and request ID.
   Include the verified immutable image digest for deployment. A request
   without it is preflight only. After an eligible PR merges, monitor the
   automatic Dev workflow instead of dispatching a second update. It checks
   and builds the changed apps and updates only those apps after publication.
   The executor replaces the currently serving Dev image, preserves its
   configuration and data, and retains the prior image for recovery.
3. **Read back the run.** Record the run URL, request ID, app, target, commit,
   and digest. On resume, look up the existing run before any retry. Report a
   pending run, failed update, and verified deployment as separate outcomes.
   Independently verify the running candidate and obtain the required QA
   evidence. An automatic Dev update does not trigger Production.

**Done when:** verified deployment and QA evidence are recorded for the exact
app and candidate, or the earliest unmet gate and run state are recorded.

## Before startup

1. **Runner compatibility:** inspect the selected adapter, not only its prose.
   It must accept the project's normal review request, enforce exact source/target/
   revision/app identity, apply dev-only overrides and support stage-scoped preflight. If the installed
   copy is stale, use a validated compatible package or perform the explicitly
   authorized package update; record which implementation actually ran.
2. **Change-request reuse:** find the existing review request for the exact source
   revision. Validate its repository, source/target, revision, reviewable state and
   app paths. If creation reports an existing request, read it back and fix lookup
   rather than repeating creation or opening another one.
3. **Port occupancy (Compose targets):** inspect declared Compose bindings and live
   listeners under the shared mutation lock. Propagate failed probes as unknown
   occupancy. If a dev bind collides, preserve the existing service, select another
   verified free port in the project's dev range and persist the new binding and
   owned route together. Never infer an empty port set from failed output parsing.
4. **First-run configuration:** inspect the exact dev runtime directory. When its
   app config is absent, initialize only the app-documented non-secret example
   with empty source selections and explicit required settings. Verify the runtime
   identity can read config and write its own state directory. Preserve
   existing config/database files, real source mounts and source selections;
   scope ownership changes to the selected app's newly initialized directory.
5. **Git trust:** for a verified shared checkout with an ownership mismatch, use
   command-scoped `git -c safe.directory=<exact-checkout>` for necessary Git reads.
   Verify the path/owner first. Keep the exception scoped; do not disable Git's
   ownership checks globally or change shared checkout ownership to silence it.

## Startup and verification

Start only app-owned services through the selected project's interface using the
exact validated candidate and effective configuration. Verify actual source/artifact
identity, endpoint/resource binding, health, readiness and app identity. For Compose
targets, also verify image labels, port bindings and fixture mount access. Source
selection is a separate app configuration operation; fixture availability alone
does not select files.

### Load requested fixtures from an isolated dev mount

Use this procedure when the app has a dedicated fixture mount. Otherwise follow its
documented fixture-loading interface while preserving the same dev-only identity and
readback requirements.

1. Read the app's source-selection route and request schema from its implementation
   or API contract; use that supported interface instead of editing its database.
2. Verify the exact dev endpoint, then read its current selection and enumerate
   supported files inside the dedicated fixture mount. Retain the previous
   selection for recovery; stop if an unexpected real-data selection would be
   overwritten by a request that only authorized loading fixtures.
3. Build an explicit payload containing only the intended fixture directory,
   source labels and file paths. Recheck the selection immediately before writing
   so another user's intervening change is not silently replaced.
4. Apply the payload once. Read the same configuration endpoint back and compare
   exact labels and paths with the requested selection; a successful POST alone
   does not prove the saved state is correct.
5. Check readiness and per-source status, then request a calculation that requires
   the fixtures. Assert the expected loaded source count, readable file revisions,
   warning state and available non-empty history or equivalent app-specific data.
6. Report the verified dev link, loaded fixture labels and meaningful result.
   Label API loading separately from any unperformed browser acceptance. Leave
   production data and configuration unchanged.

When a containerized runtime fails, inspect bounded container logs before rebuilding.
A missing runtime file or unwritable directory is a config/permissions defect, not
evidence that the image must be rebuilt. After a helper fails, read back actual
runtime/config/route state before deciding what remains.

## Persistent routing and control-plane activation

Snapshot existing routes, persist only the owned dev route, validate the file,
and preserve production/unrelated routes. Write the exact pending candidate,
port and activation checkpoint before handing off. File persistence and router
activation are different checks.

When Komodo or another selected control plane is configured, follow the project's
credential and API contract from trusted configuration. For Komodo, read
`KOMODO_ADDRESS`, `KOMODO_API_KEY` and `KOMODO_API_SECRET` from the configured
env/secret reference into the request process. Send `X-Api-Key` and `X-Api-Secret`
headers; read-only discovery uses `POST <address>/read` with JSON
`{"type":"ListStacks","params":{}}` (or `ListDeployments` / `ListServers` as needed).
Search stack service entries as well as top-level names, and print only resource
IDs, names and relevant metadata. Do not expose credentials in the skill, app,
arguments or logs. Use the API before requesting a browser login. Read-only
discovery must establish access to the exact router resource and permitted
restart/reload action. Authentication alone is insufficient; empty resource lists
do not authorize alternate host access, permission changes or a broad stack
restart. Describe empty discovery as no accessible matching target observed, not
proven permission denial or proof that the target does not exist. Establish a
permission diagnosis from an explicit access error or resource/role inspection;
keep observation separate from inference. Recheck discovery on a fresh restart
request rather than treating temporary credential visibility as permanent.

If narrowly scoped activation is available and authorized, restart/reload only
the router, read back the operation's result and verify the effective HTTPS app
identity. Clear pending activation only after those observations pass. If resource
permissions are missing, retain the healthy app and pending route, give the user
the verified direct dev URL and identify the exact missing capability. Do not
redeploy or rebuild the app to fix a control-plane authorization problem.

## Resume and report

Resume at the earliest unmet gate using the existing candidate. A code/config
change invalidates only its affected evidence and requires the applicable checks
again; changing documentation does not require rebuilding an unchanged app.
Separate runtime verified, route persisted, activation pending, and full story
acceptance. Lead with a verified usable URL. A direct dev URL is not proof the
friendly HTTPS route is live. Keep the story out of its mapped test-ready state
until its required acceptance and independent review gates pass.

A tool denial or approval timeout is not a code defect. Respect that decision;
a fresh user instruction permits reconciled resumption but does not disable
runtime approval controls. Do not repeatedly ask for the same dev deployment
approval after it has already been supplied.
