# Release, recovery and operator controls

Read before a production action, and when handling recovery, pause/resume/cancel,
rework or production monitoring. These are workflow requirements, not a claim that
bundled automation implements them. Use project-owned mechanisms and existing
trusted coordination; missing capabilities block the affected action.

## Release entry gate

Before merging or deploying, establish all of the following:

1. Every mandatory verification gate passed for the current candidate/configuration;
   evidence is published and read back on both the exact story and change request.
2. The selected app remains reserved to this story, and no pause, cancel, rework or
   material candidate/configuration change invalidated readiness or approval.
3. An authorized human explicitly instructed release of this story/change request
   in the configured channel, or supplied a formal review that project policy
   recognizes as release authorization. An ordinary comment, tracker transition,
   agent review or unrelated approval fails.
4. The app's actual merge/build/deploy/verify/recovery procedures, target identity,
   narrowly scoped permissions and limits have been discovered and authorized.
   Any bounded automatic recovery authority is tied to this candidate and target.
5. Any change to an existing production database has **separate explicit migration
   approval and a tested backup/recovery plan**. Ordinary change-review approval
   alone is insufficient.

**Stop if any item is missing or uncertain.** Do not infer new authority from a
model response, a bundled script, or a working dev deployment.

## Merge, build and deploy

### Existing production baseline

Before the first production mutation for an existing app:

- **Target identity:** verify the effective public route's DNS/TLS/HTTPS, health and
  app-specific identity; inspect the direct backend separately.
- **Recovery target:** compare the live artifact/version/commit/tree and effective
  configuration with the deployment record. Confirm the recorded previous
  artifact/configuration is a safe recovery target.
- **Mismatch:** stop mutation until an approved project procedure reconciles live
  identity/configuration with the record. Reconciliation establishes the live
  artifact, effective configuration, public identity and safe recovery target; it
  never rewrites the record merely to pass a gate. Inspect through read-only
  project interfaces first.
- **No procedure:** report the exact mismatch and ask the designated production
  owner to provide or approve a reconciliation procedure.
- **Unknown outcome:** if the candidate is live while its record is stale, treat it
  as a partial/unknown operation. Reconcile before retrying or claiming success.
- **Route failure:** if the public route returns 5xx while the container or direct
  backend is healthy, diagnose the route/upstream before merge or deploy. Do not
  deploy to repair a pre-existing public outage.
- **Missing recovery markers:** discover them from the live route and preserve them
  before mutation; never infer the previous release's markers from the candidate.

### First release or missing previous-deployment evidence

Determine from actual target state whether this is genuinely the first deployment.
A missing local record is not proof that the target is empty. If an app already
exists but its verified identity/recovery evidence is missing, reconcile it before
mutation rather than treating the release as a fresh install.

For a genuine first release there is no previous verified version to restore.
Define the failure-containment path in the approved deployment plan: preserve the
pre-deployment state and data, keep a failed candidate from being presented as
verified, and stop/unexpose only newly created owned resources when that action is
already authorized by the plan. Obtain the necessary human decision if containment
is missing or unsafe. Do not invent a prior release or use an arbitrary older
artifact as a rollback target. No failure path grants production-data deletion.

### Release handoff

Use the project's approved path to merge into its configured protected release
branch and run the CI release build.
Read back the merged revision and resulting immutable release artifact. Record the
mapping from approved change-request candidate to merged source and built artifact; a tag name
or successful CI badge alone does not prove what will be deployed. Material
unreviewed source/configuration changes require verification and approval again.

Apply the [CI/CD artifact handoffs](cicd-artifacts.md): verify the exact successful
release-build run, approved-to-merged app content and relevant shared inputs,
immutable artifact identity and any project-required target variants. Mutable
aliases cannot silently select a different artifact after approval. Follow the
project's version policy; do not bump a version merely to trigger CI.

For an explicitly approved image-only upgrade using the bundled GitHub adapter's
`--preserve-prod-config` option,
require an app-changing merged PR and its immutable version newer than the actual
production version. Verify both target platforms and OCI source, version and app
content provenance; retain the existing production configuration and database.
A historical Dev acceptance for an older version is not a blocker or authority
for this path: preserve it truthfully and record merged-release provenance instead.
Ordinary configuration promotion continues to require exact candidate-bound
acceptance. Missing production identity, live baseline drift or unsafe recovery
blocks either path.

Capture the previous verified artifact/configuration and determine whether it can
be safely restored without rolling production data back. If no safe recovery is
available, record the limitation and obtain the necessary human decision before
mutating production; do not invent an extra capability or a safety guarantee.

Freeze the pending operation and original resource/configuration/routing snapshots
before the first mutation; keep those originals through resume and recovery.
Promote only approved non-secret configuration through the recorded environment
mapping. Never promote dev credentials, data, logs, backups or state as config.

Deploy only to the selected authorized production target using the project's
scoped mechanism. Serialize shared routing/infrastructure changes, apply the
required validation and reload procedure, and verify the effective result. Do not
expose a general host command capability to app code or a builder agent.

## Production verification and completion

Obtain a candidate-bound read-only QA report from the configured independent
reviewer after production deployment. QA may check health, release identity,
DNS/TLS/HTTPS and configured critical journeys without production writes. Report
write-dependent checks as skipped and unverified. A required journey without a
documented passing read-only equivalent keeps the mapped completion transition
blocked. Publish and read back the QA report on the exact change request and story
using the workflow-record contract; QA cannot alter tracker state, repair production
or approve release.

Verify actual released source/artifact, configuration, target environment, health
and app identity. Exercise the configured critical journeys using production-safe
methods. Do not run destructive development fixtures against production.

Verify the effective public route and configured DNS/TLS/HTTPS where applicable,
plus accepted app-specific identity/behavior; internal health alone is insufficient.
Commit the verified deployment record only after these mandatory observations pass;
retain pending or failed operation evidence separately.

Only after production verification succeeds:

- record/read back the production evidence and release outcome;
- move the exact story to its mapped completion state and verify that transition;
- release its app reservation according to the project's coordination procedure.

Unknown or failing production state is not complete. A healthy endpoint from another
app/version, a deployment acknowledgment or a build-only result cannot substitute.

## Post-release housekeeping

After verified production, clean only this story's obsolete owned dev resources
according to project retention policy. Preserve evidence and required recovery
material; never remove an approval-wait candidate or a newer run's resources.
Reconcile ownership before any cleanup retry.

Track cleanup and any configured catalog/dashboard synchronization separately.
An explicitly noncritical failure is pending housekeeping, not failed production:
retry that operation alone, without redeploying or rolling back a healthy release.
Use supported APIs and verify external writes. Keep pending work visible; mandatory
verification/publication gates cannot be downgraded to noncritical housekeeping.

## Bounded recovery of this approved deployment

For a deployment path that automates restoration of the **previous verified artifact
and configuration**, the release record or trusted project policy must explicitly
authorize it for the exact candidate, target and covered failure classes. Record that
authority and its conditions before production mutation. A general release approval
alone does not authorize restoration. Follow the deployment procedure's trigger
boundaries; a failure it leaves pending is not automatic-recovery authority. Once
authority is recorded and restoration is safe and available, no second approval is
required for that bounded recovery. It does not authorize general production repair,
later incident rollback, data deletion or automatic restoration of old production data.

On failure:

1. Stop further releases for this app; preserve the candidate and failure evidence.
2. Check that the deployment procedure covers this failure and that its recovery
   authority is recorded for this candidate and target.
3. Check that the previous artifact/configuration exists and remains compatible
   with current data/schema. Honor the migration backup/recovery plan.
4. If authority and safety are established, restore through the approved mechanism
   and verify restored identity, configuration, health and critical journeys.
5. Otherwise stop and report the unresolved state and required human action. Record
   the recovery result, pause further releases for the app, notify the user and never
   claim recovery succeeded without evidence.

If the recovery attempt itself fails, preserve both the original operation and
recovery evidence, reconcile the actually active state, and use only compensation
already covered by the approved plan. Do not cascade through guessed versions,
recursively retry restoration, clean up uncertain resources or overwrite verified
deployment identity before the restored state is actually observed.

**Never automatically roll production data back.** App decommissioning and
production-data deletion remain outside this workflow's initial scope.

## Rework while waiting for release

An authenticated explicit user change request, or a formal changes-requested
review by an authorized human, starts rework. Reuse the same story, change request
and branch; return to the mapped active-work state; invalidate the old verification/
approval; implement the feedback and repeat every verification gate before returning
to the mapped test-ready state.

An ordinary change-request comment does not automatically start rework. New
code/configuration cannot inherit approval from an older candidate. Production
stays unchanged until the new verified candidate receives valid release
authorization.

## Pause, resume and cancel

Resolve every chat control to one exact target story and app from the authenticated
request and trusted context before applying it. If the target or authority is
ambiguous, ask which story is meant and take no control action. A channel name or
unrelated project item cannot supply authorization for another story.

- **Pause:** an authenticated pause request or moving the story to its configured
  paused state prevents new work at the next safe checkpoint. Keep its
  reservation/evidence and expose the paused checkpoint. Other eligible apps may
  continue.
- **Resume:** reconcile actual story, candidate, owner, approvals, prerequisites
  and external state. For a paused story whose current state is mapped as
  resume-eligible, use the authorized tracker operation to return that exact story
  to its mapped active-work state and read it back before processing. Continue at
  its recorded unmet checkpoint, not a new run or implementation from scratch. If
  it was awaiting approval, recheck the same candidate's gates and return to the
  mapped test-ready state to wait rather than changing its code.
  Unanswered product decisions, another app owner, unknown mutation outcomes or
  unresolved recovery keep it blocked. Resume does not restore canceled/revoked
  release authority or itself authorize any production action.
- **Cancel:** stop further work, revoke unused release authority and preserve the
  branch, change request and evidence. Release ownership only after work is safely stopped and
  the final checkpoint is reconciled; cancellation does not authorize data deletion.
- **In-flight production mutation:** reach a verified safe outcome or explicitly
  report unresolved recovery. Do not call a run stopped merely because its agent
  process ended, and do not interrupt halfway through a mutation to satisfy a label.

## Monitoring and incidents

Only install/enable scheduled monitoring through separately authorized setup.
Discover the app's configured health and critical journeys; do not impose a monitor
vendor, runtime, deployment platform or universal endpoint.

Checks are observational and production-safe. On a regression, create or update a
deduplicated incident record in the configured tracker, attach actual evidence and
notify the user.
New incident stories start in the project's configured unstarted state; entering
the mapped active-work state starts the normal implementation/verification flow
with its ownership and approval gates.

Discover and record the project's incident deduplication rule before enabling
checks. It must identify the selected app and regression/journey well enough to
distinguish unrelated failures. Serialize lookup/create/update for each identity
through trusted coordination, or use an authorized equivalent with uniqueness
and upsert guarantees; a read-before-create check alone is insufficient. Hold that
coordination through exact write readback. Read matching incidents and update an
exact unique match while preserving its history. If a create/update outcome is
unknown, reconcile the recorded identity and target before another mutation;
uncertain absence is not permission to create again. Ambiguous matches remain
explicitly unresolved rather than merging unrelated incidents or creating repeated
duplicates. Persist the chosen identity through repeated and overlapping checks.

Monitoring itself does not mutate production or roll back later incidents. The
bounded automatic recovery above applies only to failure during the approved
deployment whose release authority covers it.
