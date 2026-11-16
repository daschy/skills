# Daschy Skills

Installable skills for Codex and Hermes, copied from the former `.agents/skills` packages in `daschy/server-myapps`.

- **myapp-cicd** — MyApps development, testing, deployment, and troubleshooting.
- **myapps-factory** — a tech-agnostic MyApp workflow from story through verified release.

Each skill keeps its supporting references and scripts in its directory. The maintenance checks are outside the installable skills.

## Codex

Add the repository as a plugin marketplace:

```sh
codex plugin marketplace add daschy/skills
```

Then refresh the Plugins Directory and install **Daschy Skills**. The plugin bundles both skills. This repository is private, so the Codex client needs GitHub access.

## Hermes

The repository layout uses Hermes' default tap path, `skills/`. Add it to the isolated `engineer` profile:

```sh
hermes -p engineer skills tap add daschy/skills
hermes -p engineer skills tap list
```

Private taps require a `GITHUB_TOKEN` available to the Hermes process. Adding the tap registers the source; install either skill separately when wanted:

```sh
hermes -p engineer skills install daschy/skills/myapp-cicd
hermes -p engineer skills install daschy/skills/myapps-factory
```

Adding the repository to Codex or Hermes does not run its scripts or authorize deployment actions.

## Repository checks

```sh
bash .agents/tests/run-myapp-cicd.sh
python3 .agents/tools/validate_myapps_factory_package.py skills/myapps-factory
python3 .agents/tools/test_myapps_factory_package.py
```
