# Repository Guidelines

## Project Structure

`skills/myapp-cicd/` and `skills/myapps-factory/` are the installable skill packages. Each contains a `SKILL.md`, workflow scripts under `scripts/`, and supporting material under `references/`. Repository maintenance checks and fixtures live in `.agents/tests/`; package validation tools live in `.agents/tools/`. The plugin manifest is `plugin.json`, and `.agents/plugins/marketplace.json` describes the marketplace listing. When changing behavior shared by both packages, check the corresponding files in each package and keep them aligned where intended.

`docs/workflows/` holds project-specific integration context and is not included in either installable skill package.

## Build, Test, and Development Commands

There is no separate build step. Run the checks listed in `README.md`:

```sh
bash .agents/tests/run-myapp-cicd.sh
python3 .agents/tools/validate_myapps_factory_package.py skills/myapps-factory
python3 .agents/tools/test_myapps_factory_package.py
```

The first runs the MyApp CI/CD shell and Python tests; the other commands validate and test the factory package. For a changed shell script, `bash -n path/to/script.sh` checks syntax quickly.

## Coding Style and Naming

Keep changes dependency-light and follow nearby code. Shell scripts use `.sh` names and strict Bash mode (`set -euo pipefail`); Python tools use `.py`, four-space indentation, and `snake_case`. Shell tests use `test-*.sh`; Python tests use `test-*.py` or `test_*.py` to match their directory. Keep documentation links relative within a skill package.

## Testing Guidelines

Add or update focused tests under `.agents/tests/` or `.agents/tools/` alongside the behavior they cover. Use the relevant package validator when changing skill files, scripts, or references. Include new fixtures in `.agents/tests/fixtures/` and avoid real credentials or production data.

## Commits and Pull Requests

Recent commits use short, imperative summaries in sentence case, such as `Move skill validation alongside packages`. Keep commits similarly focused. A pull request should explain the change, list the checks run, and link a related issue when one exists. For workflow changes, describe any effect on approval gates, release behavior, or recovery.

## Security and Configuration

Never commit secrets. Preserve the explicit approval checks and production safeguards in the MyApp workflows; use safe fixtures for validation and tests.
