# MyApp stories

Use Project 7 for MyApp source, dev, test, and prod operations. Only Zosia may
create, link, comment on, or change these items. Use authenticated `gh` with
`GH_TOKEN` or `GITHUB_TOKEN` and verify each write. Human approval comes through
conversation or PR review; Zosia records it on the issue.

Changes to this skill or server/VM orchestration belong in `daschy/server`
Project 5, not Project 7. Do not create an app-operation story for that work.

## Before mutation

1. Find or create the story for the exact app and scope; do not duplicate an
   existing story.
2. Add it to Project 7, set `In Progress`, and read back the item.
3. Report the issue and project item before changing source, config, Compose,
   Caddy, or runtime.

A failed issue/project write blocks the operation. A story does not authorize a
prod deploy; `SKILL.md`'s explicit approval gate still applies.

| Status | Meaning and transition |
|---|---|
| `Todo` | Created, not started. Move to `In Progress` before work. |
| `In Progress` | Work or diagnosis is active. |
| `Test` | Deployed to dev; attach URL, commit, and evidence before requesting tests. |
| `Done` | LLM checks passed and the human approved; record approval. |

Use `[myapp:<name>] <story>` titles, label `myapp-cicd`, optional `app:<name>`
labels, and branch `feature/myapp-<name>-<issue>-<slug>` or `fix/...`. Keep
separate stories for separate apps; serialize same-app work. The shared lock
also serializes checkout, Compose, ports, and Caddy changes across apps.

Close an approved feature after its tests and actual prod verification pass.
Track remaining dev-only routing or workflow-maintenance work separately;
these do not keep a delivered production feature in `Test`.

For resumed work, update the same issue with phase, commit, dev URL, evidence,
blocker, and next action. Do not create another story.
