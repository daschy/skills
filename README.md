# Daschy Skills

Installable skills for Codex and Hermes.

- **gh-flow** — issue-linked branch and PR naming, plus GitHub issue and Project updates across repositories.
- **myapps-factory** — a tech-agnostic MyApp workflow from story through verified release.
- **myapp-cicd (deprecated)** — the legacy project-specific workflow package, retained for compatibility.

Use **myapps-factory** for new MyApp work. The deprecated package remains available to existing users.

Supporting references and scripts live alongside the skills that use them. The maintenance checks are outside the installable skills.

## Codex

Add the repository as a plugin marketplace:

```sh
codex plugin marketplace add daschy/skills
```

Then refresh the Plugins Directory and install **Daschy Skills**. This repository is private, so the Codex client needs GitHub access.

## Hermes

The repository layout uses Hermes' default tap path, `skills/`. Add it to the isolated `engineer` profile:

```sh
hermes -p engineer skills tap add daschy/skills
hermes -p engineer skills tap list
```

Private taps require a `GITHUB_TOKEN` available to the Hermes process. Adding the tap registers the source. Install the skills you need:

```sh
hermes -p engineer skills install daschy/skills/gh-flow
hermes -p engineer skills install daschy/skills/myapps-factory
```

`myapp-cicd` is deprecated and is not recommended for new installations.

Adding the repository to Codex or Hermes does not run its scripts or authorize deployment actions.

## Repository checks

```sh
bash .agents/tests/run-myapp-cicd.sh
python3 .agents/tools/validate_myapps_factory_package.py skills/myapps-factory
python3 .agents/tools/test_myapps_factory_package.py
```

## Server integration reference

The server-specific MyApps workflow and setup guides are maintained in
[docs/workflows/myapp-delivery.md](docs/workflows/myapp-delivery.md) and
[docs/workflows/myapp-cutover.md](docs/workflows/myapp-cutover.md). They describe
the `daschy/server` infrastructure and are separate from the installable skill.
