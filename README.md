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

## Local SkillEvaluator Tier 1 and Tier 2

The local Ollama service supports Tier 2 chat and embedding checks without an
external model API. Its port is bound to localhost and its named volume keeps
pulled models between runs. The first start and model pulls require Internet;
inference stays local. This Compose file is CPU-only. Start it and pull the small
chat and embedding models:

```sh
docker compose -f compose.skill-eval.yml up -d
docker compose -f compose.skill-eval.yml exec ollama ollama pull qwen2.5:0.5b
docker compose -f compose.skill-eval.yml exec ollama ollama pull nomic-embed-text
```

Configure SkillEvaluator in the shell where you run it, then evaluate the factory
skill:

```sh
export SKILL_EVAL_LLM_PROVIDER=openai-compatible
export SKILL_EVAL_LLM_BASE_URL=http://localhost:11434/v1
export SKILL_EVAL_LLM_API_KEY=local-no-key
export SKILL_EVAL_LLM_MODEL=qwen2.5:0.5b
export SKILL_EVAL_EMBEDDING_PROVIDER=openai-compatible
export SKILL_EVAL_EMBEDDING_MODEL=nomic-embed-text
skillevaluator tier1 --no-llm skills/myapps-factory -o reports/tier1
skillevaluator tier2 --threshold 0.88 skills/myapps-factory -o reports/tier2
```

SkillEvaluator 1.0.1 accepts `--threshold` on `tier2`. Run the tiers separately
to use a custom threshold. Tier 1 runs static checks without Qwen. For the
factory skill, `0.88` kept the largest Tier 2 review prompt under the
64,000-character limit with `nomic-embed-text`. This higher threshold can miss
weaker overlaps.

The `0.5b` chat model is a low-resource setup model. Use a stronger local chat
model for conclusions you intend to act on. Stop Ollama with
`docker compose -f compose.skill-eval.yml down`; the model volume is retained.
See the [Ollama Docker guide](https://github.com/ollama/ollama/blob/main/docs/docker.mdx)
and [SkillEvaluator local-provider guide](https://github.com/NVIDIA/SkillEvaluator/blob/main/docs/configuration.mdx).

## Server integration reference

The server-specific MyApps workflow and setup guides are maintained in
[docs/workflows/myapp-delivery.md](docs/workflows/myapp-delivery.md) and
[docs/workflows/myapp-cutover.md](docs/workflows/myapp-cutover.md). They describe
the `daschy/server` infrastructure and are separate from the installable skill.
