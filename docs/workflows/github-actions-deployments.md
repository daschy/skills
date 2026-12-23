# MyApps deployments with GitHub Actions

Proposal for the [MyApps Factory delivery workflow](myapps-factory-delivery.md).
The [server integration guide](myapp-delivery.md#github-actions) describes the
current split: GitHub Actions runs CI and publishes to GHCR from an isolated CI
VM, while the project-owned deploy path operates the dev and prod VMs. The CI
runner has no SSH access to either VM and no runtime secrets.

## Proposed flow

| Event | GitHub Actions | Deployment and verification |
| --- | --- | --- |
| App PR opened or updated | Run checks for the PR. Report the exact head SHA and run URL. | After QA adds its tests to the same PR, trigger dev deployment for the current PR head. The dev adapter deploys that SHA to the isolated app route. QA records results against the deployed SHA and configuration. |
| Authorized app PR merged | Build the release from the merged revision and publish an immutable image to GHCR. | Verify the exact package SemVer tag points to the merge commit. Map the approved dev candidate and relevant shared inputs to the merged source, successful build run, and image digest. A merge or build publishes a candidate for production. |
| Explicit production release | Start a separate, manually dispatched workflow from the protected release branch. Resolve the completed release build and show the app, version, SHA, digest, and target for review. | The existing scoped deploy path verifies the recorded authorization for that exact release and target, checks target identity and safe recovery, and deploys by digest. Independent QA verifies the deployed identity and runs read-only smoke tests. |

Start with manual dev dispatch after the QA handoff. Require the PR to be open,
its head to match the requested SHA, and its checks to be current before
deployment. A new head invalidates the old QA result. A queued dev request for an
older head stops on recheck. Keep dev routes, configuration, and access scoped
to dev.

Run deploy workflows from trusted workflow code. PR code can be tested on an
isolated runner without deploy credentials or runtime access. Use distinct
identities for dev and prod handoffs. Keep runtime secrets on their own VMs and
give any future Actions-to-runtime handoff access only to the existing scoped
deploy operation. Until that handoff is authorized and available, have Actions
publish the release evidence for the existing operator-driven deploy path.
[GitHub Actions security guidance](https://docs.github.com/en/actions/reference/security/secure-use)

## Production gates and recovery

- Keep the Factory's pre-merge release authorization and verify its binding to
  the release and target before deploying. Where supported, use a protected
  `production` environment with required reviewers and prevent self-review.
  Verify support on the app repository's GitHub plan. If required reviewers are
  unavailable, keep the operator-driven production step behind the existing
  authorization gate. [GitHub deployment environments](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
- Serialize deploys per app and environment and keep the existing lock for
  shared routing changes. Do not cancel an in-flight deployment. Before a
  retry, reconcile the pending operation and preserve its original recovery
  snapshot. Keep the existing separate migration approval and tested recovery
  plan for production database changes.
- Check target identity and recovery readiness before mutation. Run live
  production health and smoke checks after deployment. A failed smoke check
  leaves the operation pending for an authorized human decision. Recovery uses
  the captured previous release and configuration through the approved path.
- Publish the PR SHA, QA results, merge SHA, exact version tag, build run,
  deployed digest, target, approval, and smoke results back to the PR and story.
  Record overrides separately from the original results.

See [release controls](../../skills/myapps-factory/references/release-and-controls.md)
and [artifact handoffs](../../skills/myapps-factory/references/cicd-artifacts.md)
for the existing approval, configuration, and provenance contracts.

## Decisions for review

1. Should a maintainer dispatch dev after QA updates the PR, or should the QA
   handoff trigger it once the exact head and checks have been verified?
2. Should the first rollout keep deployment with the existing operator, or
   should it add a scoped dev-only handoff from Actions and validate it on one
   app before introducing a production handoff?
3. Who can approve production for the app repository, and does its GitHub plan
   support the environment review gate? Agree where the exact release approval
   is recorded and read back before enabling production dispatch.
