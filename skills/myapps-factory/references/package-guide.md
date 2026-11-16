# Package guide

This directory is the complete instruction package. Copy or install it as a unit;
every supporting procedure linked by the entry point is included here. Reading
another skill, visiting a fixed remote project, accessing a development worktree
or recovering a previous conversation is not needed to understand the flow.

## Included files

- [Entry point](../SKILL.md): ordered workflow, mandatory gates, guardrails and
  completion criteria.
- [Execution playbook](execution-playbook.md): preflight, new-app definition,
  source/review/dev handoff, resume decisions, diagnosis and helper inclusion rules.
- [Dev deployment](dev-deployment.md): runner and port preflight, first-run
  configuration, fixture loading, route activation, repair and resume.
- [Artifact handoffs](cicd-artifacts.md): candidate, acceptance, release, pending
  operations, verified deployment and housekeeping contracts.
- [Workflow record](workflow-record.md): minimum identity, discovery, evidence,
  approval and checkpoint information, without a prescribed storage schema.
- [Release and controls](release-and-controls.md): human release authority,
  migration gate, production verification, safe recovery, rework, operator controls
  and observational monitoring.
- `scripts/`: local MyApp CI/CD adapter; verify its provenance and compatibility
  before invoking it, and retain every Factory release gate.
- This guide: package boundary and runtime input requirements.

The bundled GitHub adapter accepts a candidate PR only when every changed path is
under the selected `app-<name>/` directory. Submit shared workflow or infrastructure
changes separately; do not bundle another app's changes into that candidate. This
adapter does not implement other source-host review systems; use a compatible
project-owned adapter for those systems.

These documents are normative instructions, not claims that an integration or
privileged operation has been installed, executed or verified.

## Operator inputs — selected at use time

Before executing a stage, establish these through authenticated user intent,
trusted operator configuration and the selected app's own project information:

- app identity and approved source/repository boundaries;
- tracker repository/project and exact story/change request where applicable;
- authorized actors and human release/migration approvers;
- the project's build, meaningful tests, acceptance, release and recovery methods;
- dev/test and production targets, actual identity observations and owned resources;
- permitted capabilities, secret references, limits and concurrency coordination;
- evidence/checkpoint facilities, notification destination and retention policy;
- configured critical journeys and incident deduplication rule when monitoring applies.

These are task inputs, not hardcoded external project dependencies. GitHub may be
the selected tracker and repository service; this package embeds no fixed owner,
repository, board number, source URL or external specification to follow. The
bundled adapter is GitHub-specific. Use the selected project's existing
instructions to discover its technology and commands, not to obtain a missing
portion of this workflow or expand the agent's authority.

Missing product choices require clarification. Missing retrievable technical facts
require investigation. Missing authority, setup or execution capability blocks the
affected stage. None permits invented commands, evidence or broad host access.

## Instruction package versus execution capabilities

This package contains `scripts/`, a local copy of the MyApp CI/CD runner. It is
environment-specific and can drift from its source; verify provenance and file
integrity before use. Script presence is not authority or proof of completion:
Factory preflight, target identity, human approval, verification and recovery gates
still apply. For Bash deploy/rollback handlers using `ERR`, enable errtrace
(`set -E`) or explicitly propagate/check nested-helper failures; Bash does not
inherit `ERR` traps into functions by default. Prove recovery with an isolated
failing-helper regression before relying on the handler. When invoking
`verify-release.sh` separately, export the release metadata from
`inspect-release.sh`; `deploy.sh` performs this handoff internally.

The bundle does not include a general database, model client, browser runner or
privileged host daemon. It does not silently fetch missing code or grant host
capabilities.

Use existing authorized project interfaces. If a new helper is explicitly required,
include its source, dependencies, policies and setup instructions locally before
claiming the package supports it; use the helper-inclusion checklist in the
[execution playbook](execution-playbook.md#f-reuse-a-helper-without-importing-its-limitations).
Installation and activation require their own operating authority. Standard tools
and selected external services are execution prerequisites, not bundled workflow
instructions. Do not confuse their availability with successful integration.

## Deferred executable capabilities

The local scripts can edit and syntax-check route files, but they do not provide
a narrowly authorized live Caddy activation/reload capability or a concrete
host-adapter installation procedure. The bundle also lacks a scheduled
production-monitoring job and executable incident lookup/upsert/notification
integration. Their operating and safety requirements are defined here, but those
capabilities remain deferred. A validated file edit is not an effective route;
without an approved activation capability, keep that stage pending. Any additional
helper must bring its required local source/policy/setup material and pass the
inclusion and activation rules above.

## Self-containment and preservation checks

Before publishing or installing this package:

1. Inspect every included file, not just the entry point. All workflow guidance
   must be present locally; remove fixed external repository/project references,
   source citations, archive lookups and calls to other skills from the package.
2. Resolve all relative links and section pointers within this directory. Reject
   links escaping the package, absolute paths, symlinks and required assets outside
   the package.
3. Keep app examples/configuration generic if any are deliberately added. Credentials,
   real target IDs, local workstation paths and historical experiment receipts do
   not belong in the shipped instruction package.
4. Check that approved human, data, verification, ownership and recovery boundaries
   remain explicit. A packaging cleanup cannot weaken them.
5. Validate documentation separately from app/runtime checks. Record exactly what
   was inspected or executed; a link check is not proof of deployment behavior.

**Complete when:** the directory can be copied alone, all instructional references
resolve inside it, no external project/skill lookup fills a procedural gap, and
required operator inputs and capability blockers are explicit.
