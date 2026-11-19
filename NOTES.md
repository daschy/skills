# Notes

- The reusable factory workflow is in `skills/myapps-factory/`; this repository is `daschy/skills`.
- MyApps app stories use the configured GitHub tracker (Project 7 in this project context) and app pull requests. See [server-specific delivery context](docs/workflows/myapp-delivery.md) for runtime details.
- The user is the server administrator and production approver. Hermes operates through Zosia2; GitHub Actions runs CI; deployments target dev and production VMs.
- Engineer owns implementation and deployment coordination. The configured independent QA reviewer creates test-only changes and runs QA. “App story,” “package SemVer,” “PR head,” “dev QA,” “production smoke,” and “human override” are the terms used in the workflow.
- App release tags use the app's configured package SemVer (in this server integration, `app-<name>/VERSION`); the factory skill's metadata version is separate. Look up tracker states from trusted project configuration for each run.
