# CI/CD artifact handoffs and safeguards

Read during project discovery, before dev/test deployment, and before release or
resume. This document contains the complete artifact and transition rules needed
by the flow. Use the [execution playbook](execution-playbook.md) for operational
checklists and the [workflow record](workflow-record.md) for common evidence fields.

## Artifact handoffs — roles, not mandatory files or schemas

Use project-owned facilities. A record can live in a tracker, build system,
release manifest or supported state store; no particular JSON file, database or
controller is required. Preserve these distinct handoffs:

1. **Intent and plan:** authenticated request, exact story/app, scope, acceptance,
   regression, end-to-end and smoke scenarios with expected results, dependencies,
   owner, project methods and permissions. Establish and read back the story before
   source/configuration/runtime mutation. Resume the same intent, not a duplicate
   story.
2. **Candidate / pending dev operation:** change request/branch and source, effective app
   content and relevant shared inputs, configuration, expected deployment identity,
   environment endpoint/resource bindings, ownership and outstanding steps. A route
   activation/reload or unresolved write is pending, not a verified deployment.
3. **Acceptance:** exact candidate/content/configuration actually observed in
   dev/test, QA-generated regression/end-to-end/smoke tests in the same PR, each
   test result and evidence, independent review, identity/public observations, time
   and change-request/story evidence readbacks. Check source cleanliness and
   provenance; uncommitted local edits cannot masquerade as committed source.
   Invalidate acceptance when its relevant inputs change. If release tooling consumes
   a project-owned acceptance record, produce it through the approved acceptance
   operation and verify it matches the same running candidate/configuration. Never
   synthesize it from separate logs or receipts. If an isolated/custom dev runtime is
   invisible to the standard acceptance adapter, reconcile that handoff through an
   approved project method or stop before merge/deploy.
4. **Release inspection:** approved candidate and configuration mapped to merged
   source, unique package SemVer and exact-name Git tag on the merge commit, exact
   successful release-build run, immutable artifact/version and digest or equivalent
   content identity, plus required target support. Compare effective app content
   **and relevant shared build/runtime inputs**, not only commit labels or one app
   subtree.
5. **Pending production operation and recovery:** frozen operation identity,
   release/configuration, original pre-mutation resource/routing snapshots, previous
   verified artifact/configuration and identity expectations, recovery compatibility,
   approval binding and unfinished steps. Preserve original snapshots on resume;
   do not replace them with partly mutated state.
6. **Verified deployment:** observed released identity/configuration, target,
   effective endpoint/route, required health/behavior evidence, previous verified
   release, verification time and record/publication readback. Commit this record
   only after mandatory production checks pass or an authorized human overrides
   the exact failed gate. Keep pending, failed, overridden and recovered outcomes
   distinct and honestly recorded.
7. **Post-release housekeeping:** selected dev-resource cleanup and any configured
   catalog/dashboard synchronization, their own pending/completed outcomes and
   next action. These are separate from production verification, not a reason to
   replay deployment or roll back healthy production.

## Release and configuration rules

- **Resolve, freeze, recheck.** A mutable alias such as “latest” may help discover
  a candidate; it is never the approval identity or permission to deploy whatever
  it points to later. Freeze the immutable artifact and recheck any aliases the
  project uses. A changed selection invalidates the old release binding.
- **Exact build evidence.** Require the successful build/run for the actual release
  source and artifact, not a stale rerun, another commit or a generic green badge.
  Verify platform variants only when required by the selected project/target.
- **Project versioning.** Before merge, each factory-managed app PR includes a bump
  in the project's designated package-version source to a new, unique SemVer. After
  merge, create the Git tag with that exact string, without a prefix, on the merged
  commit and read it back. Follow the app's bump policy; do not invent a version
  source or reuse/move an existing tag. Resolve missing or conflicting versions
  with an authorized human, while keeping the tag outcome required.
- **Approved configuration only.** Identify allowed non-secret inputs and their
  fingerprint. Resolve production credentials in their owning environment through
  secret references. Do not promote development secrets, application data, logs,
  backups or state as configuration.
- **Explicit environment differences.** Freeze the approved dev-to-production
  mapping and verify its expected result. Do not demand identical bytes by accident
  or silently accept unrelated effective configuration.
- **Safe transfer.** Validate allowed paths and ownership; reject traversal,
  unintended links and secret-bearing files. Bind the archive to the committed tree
  with a per-file content/blob and executable-mode manifest; an archive checksum
  alone cannot prove that file modes match Git. If normalization is needed, build a
  new archive from the verified immutable snapshot, preserve Git modes, verify its
  round-trip against that manifest and record its own digest. Preserve the original
  failed archive/evidence and never replace the expected digest with an observed
  mismatch to make a check pass. Read back the transferred manifest before building
  or deploying. Capture the previous selected configuration before changing it and
  verify the result against the approved mapping.
- **Stable config fingerprints.** For cross-host identity, hash normalized relative
  paths, entry types, permission bits and file contents; do not hash raw tar streams
  whose owner/group/timestamp metadata can vary by host. Use the same algorithm for
  acceptance, archive, staged extraction and live baseline checks. Record the hash
  algorithm version through acceptance, release and deployment state. Interpret an
  unversioned historical digest only with an explicitly supported legacy algorithm;
  never silently relabel it. Unknown versions block mutation; apply the baseline
  stop-and-reconcile gate in [release controls](release-and-controls.md).
- **Race-safe hashing and shell paths.** Reject symlinked path components, links and
  special files; open files without following symlinks, compare opened-file identity
  to the scan snapshot, and recheck file/directory signatures after hashing. Fail
  closed if the tree changes during hashing. Restrict remote config paths to the
  exact runtime or generated staging pattern and quote arguments at every nested
  shell boundary; interpolated paths in `bash -lc` source can become shell syntax.

## Routing, endpoints and pending operations

Preserve production bindings unless their change is explicitly in scope. Allocate
new dev/prod endpoints or ports through conflict-safe project methods; record them
separately. Mutate only selected owned resources and preserve unrelated apps/routes.

If the selected dev/test method requires routing, add a **separate dev/test route**;
do not edit an existing production route to point at the candidate. Preserve production
and unrelated route definitions, names and targets; snapshot and compare them
before/after. An identical already-owned dev route is a no-op. If the selected dev
name is already bound differently or ownership is uncertain, stop and reconcile
or obtain an authorized fresh endpoint. Do not silently overwrite the existing
route. Production promotion and any later owned-dev-route change are separate
authorized operations, not consequences of creating a dev route.

The workflow uses its scoped execution capability to validate and activate routine
routing changes. Engineer observes the run and verifies the public route. Use safe validation inputs where possible; syntax
checking does not need unrelated production secrets. Missing capability is a setup
blocker, not permission for general host access. For public web apps, verify the
configured DNS, TLS/HTTPS and public app identity; local process health or a generic
successful HTTP response is insufficient. Other app types use their appropriate
endpoint and identity observations.

If a separate authorized operator action is genuinely needed, persist a pending
checkpoint bound to the **exact operation, candidate and configuration snapshot**.
Accept acknowledgment only for that pending operation, then observe the actual
result. A stale environment flag or generic acknowledgment cannot authorize or
complete another mutation. If configuration changes again, validate it and obtain
any required new action. The ordinary prepared path does not invent manual reload
requirements when an authorized automatic capability already exists.

Resume at the earliest unmet gate after reconciling actual state. Never replay a
completed mutation, replace the original recovery snapshot or call an unresolved
pending operation deployed. Unknown outcomes block progress.

## Recovery, cleanup and reporting

Apply [release and recovery authority](release-and-controls.md). The recovery workflow restores only the
recorded previous verified artifact/configuration when safe, with matching identity
expectations. Missing previous identity or incompatible data/schema blocks automatic
restoration. Flags or model declarations are not human approval; production data
is never automatically rolled back.

After verified production, the cleanup workflow removes only this story's obsolete
owned dev resources according to retention policy. Preserve evidence, branch/change request and required
recovery material. Do not clean an approval-wait candidate, newer run, unrelated app or
production data. A cleanup failure leaves healthy production deployed: record
**cleanup pending**, reconcile ownership and retry cleanup alone.

If a catalog/dashboard is configured, reconcile the selected app entry through its
supported API, deduplicate and verify readback. Only work classified noncritical in
advance can remain pending without invalidating healthy production. Never downgrade
mandatory readiness, security, publication or behavioral gates after failure.
Catalog changes do not authorize app decommissioning or production-data deletion.

Report deployment, recovery, cleanup and optional integration status separately.
Collect only scoped read-only status and bounded, redacted logs for diagnosis.
Secret values belong in neither source, credential-bearing URLs, output nor evidence.
Use the authorized workflow for restarts. When its runner uses SSH, the runner
keeps host-key verification for its connectivity checks; a client-key path does not
establish server identity. On a host-key mismatch, inspect the configured
known-hosts entry and any already trusted snapshots for that exact host, comparing
fingerprints without altering trust. Never use `ssh-keyscan`, cycle client keys,
replace/remove a pin, or disable strict checking to clear a mismatch. If no
previously trusted matching pin exists, stop for out-of-band confirmation from a
trusted console/inventory; update the approved trust store only from that
confirmed source, then rerun read-only preflight before mutation. Follow [failure
diagnosis](execution-playbook.md#e-diagnose-before-repairing) before choosing a
repair or unresolved-state report.

Rollback records retain the verified prior version/digest and public markers,
not the newer release's source or approval evidence. Because prior commit/tree
and approval provenance are not saved, `rollback-record` sets `accepted_commit`,
`release_commit`, `app_tree` and `release_provenance` to null and marks
`provenance_status: "unavailable"`. This is not a claim of prior Dev acceptance
or merged-release approval. Rollback eligibility and runtime verification still
require the recorded previous digest, health and public identity; the unchanged
production configuration checksum and ports remain available for future releases.
