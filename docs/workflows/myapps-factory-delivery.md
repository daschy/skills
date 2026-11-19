# MyApps app delivery

## Purpose and scope

Run one delivery loop for each factory-managed app story, from its configured
ready-for-development state through verified production deployment and tracker
completion. This applies to app pull requests in this loop; factory-repository
maintenance pull requests are outside the app-version tag rule.

The workflow issue is [#5](https://github.com/daschy/skills/issues/5). The
[factory skill](../../skills/myapps-factory/SKILL.md) and its
[release controls](../../skills/myapps-factory/references/release-and-controls.md),
[QA record](../../skills/myapps-factory/references/workflow-record.md), and
[server-specific delivery context](myapp-delivery.md) define
the existing execution contracts.

## Trigger and roles

- **Trigger:** an app story enters the project's configured ready-for-development
  state with an identified app and repository. Resume the same story and pull
  request after interruptions; do not open duplicate work.
- **Engineer:** plans and implements the change, includes the package-version
  bump in the reviewed pull request, coordinates deployment, publishes evidence,
  and updates the tracker.
- **QA:** the configured independent reviewer derives regression, end-to-end, and
  smoke tests from the story/plan and adds test-only changes to the same pull
  request. QA runs those tests against the exact deployed dev candidate and
  performs read-only production smoke checks.
- **Authorized human:** resolves product or capability blockers, gives explicit
  release authorization for the exact candidate and target, and may override
  workflow gates.

## Run

### 1. Confirm the story and acceptance

Resolve the exact app, story, repository, configured tracker state, package-version
source, dev/prod targets, QA reviewer, and authorized human from trusted project
context. Each issue, plan, or ticket must list regression, end-to-end, and smoke
scenarios with observable expected results. QA uses those criteria as the source
for test generation.

If the requested behavior or a required capability is unclear, record the exact
question on the story and pause that story. Do not invent acceptance outcomes.

**Done when:** the story is eligible, scoped to one app, and its three test types
have concrete expected results, or the story is paused with its blocker recorded.

### 2. Implement and prepare the pull request

The Engineer makes a bounded plan tied to the acceptance criteria and implements
the app change on its normal work branch. Before merge, the reviewed pull request
must include a new, unique SemVer in the app's configured package-version source.
The version bump is reviewed with the app change; do not create it automatically
at merge time.

QA derives project-native regression, end-to-end, and smoke tests from the issue,
plan, or ticket description and adds only test changes to this same pull request.
Read back the final pull-request head before deploying it.

With the bundled adapter, run [develop.sh](../../skills/myapps-factory/scripts/develop.sh) with --prepare-only to publish the PR
without deploying to dev. After QA pushes its tests to that PR, read back the new
head and rerun develop.sh without the flag. The helper fast-forwards its local
branch only when clean and when the remote branch is a descendant; divergence
blocks deployment for reconciliation.

**Done when:** the pull request contains the intended app change, a unique package
version, and QA's generated test changes, all tied to the exact reviewed head.

### 3. Deploy to dev and run QA

Deploy the exact pull-request head, including QA's test changes, to isolated dev.
QA runs the generated tests against that deployed head and records each method,
result, evidence, failure, skip, and limitation on the exact story and pull request.
If the pull request changes after deployment, redeploy the new head and rerun
affected tests.

Failed or missing checks block progress until repaired or explicitly overridden.
Preserve the original result; an override is not a pass.

**Done when:** the exact dev candidate has a complete QA report and every required
check passed or has a recorded human override.

### 4. Authorize and merge

Before merge or production mutation, obtain explicit release authorization from an
authorized human for the exact story and candidate. Present one brief containing
the change, dev QA outcome, unresolved checks or overrides, package version, and
links to the story and pull request. The authorized human may override any
workflow gate; record the decision and keep actual test outcomes truthful.

**Done when:** required evidence is read back, each unresolved gate has an exact
override, and explicit release authorization is recorded for the candidate.

### 5. Tag the merged app PR

After every factory-managed app pull request is merged, create a Git tag whose
name exactly matches the package SemVer in the reviewed pull request and whose
target is the merge commit. Read the tag back and verify both name and target.
The final tag outcome is mandatory: a human may resolve a missing or conflicting
version/tag or perform the operation manually, but cannot waive the tag.

**Done when:** the merged app pull request has a verified exact-version tag on its
merge commit.

### 6. Deploy and verify production

Before production mutation, verify target identity, explicit release authorization,
and the approved safe-recovery path. Do not gate deployment on a live health,
version, or public-route smoke check of the current production release. Deploy the
approved candidate and verify its deployed identity and configuration.

After deployment, QA runs the issue-derived smoke tests and configured critical
journey checks against production using read-only behavior. If smoke tests fail,
preserve the report and pause completion for a human decision or override. Do not
automatically roll back.

**Done when:** post-deployment identity and required production checks passed or
each unresolved process gate has a recorded human override.

### 7. Record completion

Publish the QA reports, tag readback, deployed identity, and any overrides to the
exact story and pull request; read both records back. Keep failed and skipped
results distinct from passes. Move the story to its configured completion state
and release its app reservation only after all required outcomes are recorded.

**Done when:** tracker completion and reservation release are read back, all
required evidence is attached, and every merged app PR has its verified tag.

## Human overrides

An authorized human may override any workflow gate, including missing or failing
tests and production smoke checks. Record the actor, time, stage, candidate/target,
reason, and outcome. Preserve failures and skips as such. An override does not
create credentials or platform permissions, remove the need for explicit
production authorization, or waive the required final package-version tag.
