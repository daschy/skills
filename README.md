# Daschy Skills

Installable skills for Codex, Claude Code, and Hermes.

- **gh-flow** — issue-linked branch and PR naming, plus GitHub issue and Project updates across repositories.
- **myapps-factory** — a tech-agnostic MyApp workflow from story through verified release.
- **myapp-cicd (deprecated)** — the legacy project-specific workflow package, retained for compatibility.

Use **myapps-factory** for new MyApp work. The deprecated package remains available to existing users.

Supporting references and scripts live alongside the skills that use them. The maintenance checks are outside the installable skills.

## Codex

Use an SSH key with access to the private repository. Add the marketplace and install the plugin:

```sh
codex plugin marketplace add git@github.com:daschy/skills.git
codex plugin add daschy-skills@daschy-skills
```

In the desktop app, refresh the Plugins Directory and install **Daschy Skills** from the **Daschy Skills** marketplace. If you already added the marketplace, run `codex plugin marketplace upgrade daschy-skills` before installing. In a new Codex session, type `$` to find `gh-flow`, `myapps-factory`, and `myapp-cicd` in the skill picker.

## Claude Code

Use the same SSH access to add the marketplace and install the plugin:

```sh
claude plugin marketplace add git@github.com:daschy/skills.git
claude plugin install daschy-skills@daschy-skills
```

In an existing session, run `/reload-plugins`. Type `/daschy-skills:` and look for `gh-flow`, `myapps-factory`, and `myapp-cicd` in the command picker.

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
python3 .agents/tests/test-plugin-packaging.py
bash .agents/tests/run-myapp-cicd.sh
python3 .agents/tools/validate_myapps_factory_package.py skills/myapps-factory
python3 .agents/tools/test_myapps_factory_package.py
```

## Server integration reference

The server-specific MyApps workflow and setup guides are maintained in
[docs/workflows/myapp-delivery.md](docs/workflows/myapp-delivery.md) and
[docs/workflows/myapp-cutover.md](docs/workflows/myapp-cutover.md). They describe
the `daschy/server` infrastructure and are separate from the installable skill.
