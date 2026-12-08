# Plan: 12bc T01 fitos-infra, AI environment variables

## Shared context

- Scope: case AIA-041 (requirement AIA-R09). Decisions D02, D14, D20 and D28; contract `ai-api` is not touched.
- Audit: `compose.yaml` has no `environment` block on `backend`; `frontend` only gets `FITOS_API_URL`. `.env.example` has six local settings and no AI ones. `scripts/smoke.sh` is the only script and no suite is declared for `fitos-infra` in `product.yaml`.
- Decision (Igor, this session): add a `default` suite for `fitos-infra` that runs `scripts/test-ai-env.sh` and writes JUnit to `artifacts/infra-tests.xml`. Compose gives exported shell variables priority over `--env-file`, so the script runs every compose call under `env -i` with only `PATH` and `HOME`, which keeps both cases deterministic whatever the caller's environment. The JSON from `docker compose config --format json` is parsed with `python3 -I` (a `requires` entry of the suite); the JUnit file is written with `classname="scripts.test_ai_env"` and exactly the test names linked in the plan. The `product.yaml` entry (already added in `fitos-docs`) (`command: [sh, scripts/test-ai-env.sh]`, `junit: [artifacts/infra-tests.xml]`, `requires: [sh, docker, python3]`) lives in `fitos-docs` and is outside this repo's phases; it must be merged before this task is implemented; it is an explicit blocking dependency, since the suite and both test links cannot resolve without it.
- Decision (Igor, this session): `.env.example` ships `FITOS_AI_ASSISTANT_ENABLED=false` and `FITOS_AI_PROVIDER=fake`, with `DEVEXPERT_API_KEY` empty. Compose defaults stay those of the backend: flag `false`, provider `real`, timeouts 15 and 30.
- Impact: only the `backend` service gains environment. `frontend`, `caddy`, `db`, `minio`, `mailpit` and every `NEXT_PUBLIC_` name stay unchanged. No persisted data changes.
- Regression: `docker compose config` still validates with no `.env`; `scripts/smoke.sh` still passes.

## Phase compose

Goal: pass the seven settings to the backend only and document them.

- `compose.yaml`: under `backend`, add `environment` with `DEVEXPERT_API_KEY`, `DEVEXPERT_BASE_URL`, `DEVEXPERT_CHAT_MODEL`, `FITOS_AI_ASSISTANT_ENABLED` (default `false`), `FITOS_AI_PROVIDER` (default `real`), `FITOS_AI_PLANNING_TIMEOUT_SECONDS` (default `15`) and `FITOS_AI_ANSWERING_TIMEOUT_SECONDS` (default `30`), each as `${NAME:-default}`. The key defaults to empty; base URL and model default to the documented backend values `https://inference.devexpert.io/v1` and `chat` (`docs/ai/environment.md`), so no empty string overrides a backend default.
- `.gitignore`: add `artifacts/` so the JUnit output does not dirty the tree.
- `.env.example`: add a commented AI block with the seven names, no secret value, `fake` provider and flag `false`. `CHAT_PRO`, `IMAGE` and `EMBEDDING` are not listed (D28).
- `.env.example` carries a comment next to `FITOS_AI_PROVIDER=fake`: demos only; use `real` with a key (D20).

## Phase test

Goal: automated evidence for AIA-041 without a running stack.

- `scripts/test-ai-env.sh` runs `docker compose --env-file TMP config --format json`, always with an explicit temporary env file generated at run time (one with a fake key, one empty), never the repo `.env`, and writes JUnit to `artifacts/infra-tests.xml`. Compose gives exported shell variables priority over `--env-file`, so the script runs every compose call under `env -i` with only `PATH` and `HOME`, which keeps both cases deterministic whatever the caller's environment. The JSON from `docker compose config --format json` is parsed with `python3 -I` (a `requires` entry of the suite); the JUnit file is written with `classname="scripts.test_ai_env"` and exactly the test names linked in the plan.
- `test_ai_settings_reach_only_the_backend`: all seven names exist in `backend.environment`, none in other services; no environment key or build arg of any service starts with `NEXT_PUBLIC_` and contains the word `AI` or `DEVEXPERT`; the fixture key value appears in no service other than `backend` (build args included); and the config resolves with and without a key.
- `test_env_example_documents_the_settings_without_secrets`: all seven names appear in `.env.example`, `DEVEXPERT_API_KEY` is empty, and no other value in the file looks like a key (the test fails on any non-empty key value or key-shaped token). It is linked both in the phase `test_links` and in the AIA-041 part.
- `test_ai_settings_reach_only_the_backend` also asserts the resolved values with an empty env file: flag `false`, provider `real`, timeouts `15` and `30`, base URL `https://inference.devexpert.io/v1`, model `chat`, key empty; and with the fixture env file that the key reaches `backend`.
- Manual validation of AIA-041 (stack up with and without a key) stays with delivery as the manual point of AIA-041 (Infra: Manual); the task contribution here is the automated part, as §4.7.2 requires.

## Phase docs

Goal: tell the operator how to use the settings.

- `README.md`: a short section on the AI settings, the flag default, `fake` for demos without a key, that the key stays in the untracked `.env`, and that `fake` is for demos only and `real` needs a key (D20).
