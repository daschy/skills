# Dev deployment: preflight, repair and resume

Use before a dev deployment, or when startup or route activation fails. The user's
request authorizes ordinary reversible changes to the selected dev app; it is not
production release authority. Use the project's existing locks and retain the
same story, normal PR and exact candidate throughout.

## Before startup

1. **Runner compatibility:** inspect the selected adapter, not only its prose.
   It must accept normal non-draft PRs, enforce exact branch/base/head/app identity,
   apply dev-only overrides and support stage-scoped preflight. If the installed
   copy is stale, use a validated compatible package or perform the explicitly
   authorized package update; record which implementation actually ran.
2. **PR reuse:** query open PRs using the same-repository branch name without an
   owner prefix. Validate the returned PR's repository, branch, base, head SHA,
   non-draft status and app paths. If creation reports an existing PR, read it back
   and fix lookup rather than repeating creation or opening another PR.
3. **Port occupancy:** inspect both declared Compose bindings and live listeners
   under the shared mutation lock. Propagate failed probes as unknown occupancy.
   If a dev bind collides, preserve the existing service, select another verified
   free port in the project's dev range and persist the new binding and owned
   route together. Never infer an empty port set from failed output parsing.
4. **First-run configuration:** inspect the exact dev runtime directory. When its
   app config is absent, initialize only the app-documented non-secret example
   with empty source selections and explicit required settings. Verify the
   container UID can read config and write its own state directory. Preserve
   existing config/database files, real source mounts and source selections;
   scope ownership changes to the selected app's newly initialized directory.
5. **Git trust:** for a verified shared checkout with an ownership mismatch, use
   command-scoped `git -c safe.directory=<exact-checkout>` for necessary Git reads.
   Verify the path/owner first. Keep the exception scoped; do not disable Git's
   ownership checks globally or change shared checkout ownership to silence it.

## Startup and verification

Start only owned app services using the exact validated candidate and merged dev
Compose files. Prove image labels/source identity, actual port binding, health,
readiness, landing identity and fixture mount read-only status. Confirm the
container can read the actual fixture files. Source selection is a separate app
configuration operation; fixture availability alone does not select files.

### Load requested fixtures into a running dev app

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

When the runtime fails, inspect bounded container logs before rebuilding. A
missing runtime file or unwritable directory is a config/permissions defect,
not evidence that the image must be rebuilt. After a helper fails, read back the
actual container/config/route state before deciding what remains.

## Persistent routing and control-plane activation

Snapshot existing routes, persist only the owned dev route, validate the file,
and preserve production/unrelated routes. Write the exact pending candidate,
port and activation checkpoint before handing off. File persistence and router
activation are different checks.

When Komodo or another selected control plane is configured, read credentials
from its configured env/secret reference into the request process. Do not expose
values or copy them into the skill, app, arguments or logs. Use the API before
requesting a browser login. Read-only discovery must establish access to the
exact router resource and permitted restart/reload action. Authentication alone
is insufficient; empty resource lists do not authorize alternate host access,
permission changes or a broad stack restart. Describe empty discovery as no
accessible matching target observed, not proven permission denial or proof that
the target does not exist. Establish a permission diagnosis from an explicit
access error or resource/role inspection; keep the observed result separate from
an inference about its cause. Recheck discovery on a fresh restart request rather
than persisting a credential's temporary visibility as a permanent limitation.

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
