# Workflow record — minimum information, not a storage schema

For every deployment and recovery workflow, record the run ID and URL, app,
target, source commit, digest, request ID, authorization, and observed outcome.
Engineer reconciles this run record before dispatching again.

Reach this reference when accepting/resuming work or recording discovery, execution
or verification. Use the project's existing trusted tracker, coordination and
artifact facilities. This skill does not require a particular database, filename,
service, document format or controller.

For candidate, acceptance, release inspection, pending operation, verified
deployment and post-release housekeeping records, use the
[CI/CD artifact handoff contract](cicd-artifacts.md). Preserve the roles even when
the project's facilities store them together; a pending operation is not verified
deployment, and cleanup is not a reason to replay a healthy release.

## Identity and coordination

Record the selected app, repository/project, exact story and authenticated event;
existing change request/branch; current owner/reservation; checkpoint; dependencies;
and event deduplication key. Link related records instead of opening a second run
for the same intent. Record pause/cancel/rework requests and the stage at which they took
effect. Missing identity or uncertain ownership blocks mutation.

Record the selected tracker's exact state mapping for intake, active work,
test-ready, paused, resume-eligible and complete stages. Use those project-defined
values for transitions and record the readback; an unmapped required transition is
a tracker blocker.

## Intent and project discovery

Preserve the literal request, acceptance outcomes, behavior to retain, project
standards, unanswered product questions and agreed scope. Cite the repository
instruction, documentation, manifest, CI definition or authorized configuration
from which each technical method was discovered.

For each applicable method, record:

- **Purpose:** build, test, behavioral acceptance, deployment identity, dev/test
  deployment, routing, release build, package version/tag, production verification
  or safe recovery.
- **Method and source:** the actual project-owned command/interface and where it
  is defined. Resolve technical facts rather than inventing commands.
- **Target and side effects:** selected app/environment, data it can touch, network
  or infrastructure scope, and whether it mutates anything.
- **Authority and prerequisites:** trusted capability/secret references, authorized
  human roles, limits, required setup, and unresolved blockers. Store no secret values.

A method can differ completely between apps. An unavailable method is a blocker,
not a cue to substitute a demo, install a preferred stack or invent a pass.

## Candidate and execution evidence

Bind observations to the exact source revision, effective configuration and
resulting artifact/deployment identity. Keep actual invocation/interface, target,
observation time, outcome, meaningful result counts where available, and links or
hashes of redacted artifacts. Counts alone do not establish assertion quality.

Account for each mandatory gate: the issue-derived regression, end-to-end and
smoke cases; story behavior; deployed candidate/configuration, health and app
identity; and independent review. Record the QA-authored test revision, exact
deployed head, each run and what it demonstrates. Explain API-only/UI applicability
from the actual story and project.

Keep these categories separate:

- workflow instructions and plans;
- checks of a workflow implementation;
- controlled fixtures/offline observations;
- actual app or service integration observations;
- deployment/production observations;
- independent source/evidence review versus independently executed checks.

A report must never promote one category into another. A sent request or provider
acknowledgment is not independently verified delivery. Record exact
change-request/story publication targets and their readbacks before claiming
successful publication.

## Human overrides

Resolve an override from an authenticated human authorized for the exact app and
stage. Record the actor, time, story, candidate, target, step, reason, decision and
observed outcome on the story and change request. Keep the original failed, missing
or skipped result visible and mark the stage **overridden**, never passed. Scope an
override to that candidate and step; a candidate change requires a new decision.

An override can bypass any workflow step, but does not grant source-host, runtime,
credential or other tool permissions. The human must use an authorized path for
actions that require those capabilities. An override can resolve a missing or
conflicting package version and complete tag creation, but a merged app PR must
still end with its exact SemVer tag on the merge commit. For a production database
migration, the override itself must provide the separate migration approval; a
tested backup/recovery plan remains required.

For an operational helper, record source/version/hash, included dependencies,
authority, selected target and compatibility limits. Track inspected, copied,
fixture-tested, target-executed, integration-verified and blocked states separately;
copying a library is not a completed integration. Preserve negative-test outcomes
and rejected legacy assumptions, including failure masking and weak validation.

## QA handoff and report

Engineer selects the configured independent QA reviewer and authorized delegation
route from trusted operator context. Before dev deployment, send the issue/plan,
acceptance outcomes, repository and PR. QA derives the regression, end-to-end and
smoke tests from that description and adds only test changes to the same PR. Read
back the final PR head before deployment. Missing route or permissions block the
handoff; these instructions do not install a plugin or grant access to another profile.

Send QA the exact story and acceptance outcomes, repository/change request/revision,
artifact identity, effective configuration, environment URL, expected identity,
project-owned checks, permitted data effects and limits. Dev/test uses isolated test
data; production is read-only. Do not pass unrelated secrets or broaden QA permissions.

QA returns those identities and observation time, each check's method/result and
evidence link/hash, findings, skips and limitations. A delegation acknowledgement
is not a report or a passed gate. Mismatched or stale evidence leaves the affected
gate unresolved.

QA runs the generated tests against the exact deployed dev head and returns that
head, each method/result, evidence link or hash, findings, skips and limitations.
An edit to the PR after deployment requires a redeploy and rerun of affected tests.
QA may edit tests only; it does not change app behavior, deploy, publish evidence,
update the tracker, approve release or repair production. Production QA runs
read-only smoke and identity checks after deploy.

Engineer publishes the report and concise summary to the exact change request and
story and reads both back, then reports to the configured user destination. Preserve
failed and skipped reports before repair, override or pause.

For transport, record non-secret configuration/trust-store references, override
provenance, a public fingerprint when appropriate, and actual strict identity-check
outcome. Do not store private keys or call a historical saved pin a newly obtained
independent attestation. For shared workspaces, preserve their before/after branch,
revision and cleanliness observations. For routing, record the separate owned dev
endpoint, protected existing-route snapshot/comparison, validation and activation
outcomes, effective endpoint identity, and any exact pending operator handoff.

## Notification outcomes

Whenever a step requires clarification, retry-exhaustion reporting, a release
request, recovery reporting or an incident alert, record the trusted destination,
related story/app/candidate, attempted action, observation time and actual outcome.
Use the project's representation, distinguishing at least:

- **Confirmed:** the configured capability independently establishes delivery or
  visibility at the exact intended target; record that evidence.
- **Submitted, delivery unverified:** a provider accepted the message or returned
  an ID, but receipt/visibility could not be independently established. Preserve
  the ID/acknowledgment and mark delivery pending; do not say the user received it.
- **Blocked/failed:** missing trusted destination, unavailable capability or failed
  delivery/readback. Record the blocker, whether a write may already have occurred,
  and the next authorized action. Reconcile before retrying an uncertain send.

A step's required notification is not silently complete because its main technical
action finished. Its completion record must include the observed communication
outcome or explicit delivery blocker. Required confirmation that is unavailable
blocks that communication handoff; do not invent a receipt or guess a destination.
Preserve the story's safe paused/approval-wait state while communication is pending;
other eligible work may continue. A separately valid human approval through the
other supported path remains possible, subject to every candidate/authority gate.

## Review, approvals and changes

Record the reviewer's separate context/role, supplied story/standards/source and
execution evidence, verdict, findings and dispositions. Builder self-assessment is
not independent review. Keep original failed reports visible.

For each merged app PR, record the project package-version source and SemVer
included in the reviewed PR, exact tag name, merge commit, source-host readback and
any version/tag override.

For release authority, record the authenticated authorized human, explicit release
instruction or formal source-host review that project policy recognizes, exact
story/change request, approved candidate and configuration, and validity/invalidation
state. Record any bounded automatic recovery authority separately: its human or
trusted-policy basis, exact candidate/target, covered failure classes and limits.
A general release approval does not imply recovery authority. Record migration
approval and the tested recovery plan separately when applicable. A tracker lane
never substitutes for an approval record.

## Failures, checkpoints and restoration

Preserve failures, uncertainty, repair attempts and their candidate changes. Use
up to two post-initial-implementation repair cycles by default unless explicitly
configured otherwise. Distinguish a code defect from missing permission/setup or
an unknown external mutation; do not blindly retry the latter.

Before resuming an uncertain operation, reconcile the exact target and checkpoint.
Record successful readback, unresolved state and next required action. Preserve
story/change-request/branch/evidence on pause or cancel. Restore records through
their normal supported mechanism; never erase them to unlock an app or manufacture
progress.

For reproducibility, preserve the relevant procedure/version and artifact/source
identifiers or hashes, plus restoration instructions appropriate to the chosen
facilities. Exclude credentials, capability values, private keys, operator secret
stores and raw potentially sensitive provider/debug dumps.
