# Plan: 13a-professional-collaboration T01 (fitos-infra)

## Shared context

Audit: `compose.yaml` passes settings with `${VAR:-default}`; backend settings sit under `backend.environment`, the frontend only has `FITOS_API_URL`. `.env.example` has one commented block per setting group. `scripts/test-ai-env.sh` embeds unittest tests (classname `scripts.test_ai_env`) that render `docker compose config` with `env -i` and a temp env file (render only, never up/down). The README has per-group settings sections (AI, Open Food Facts, Community) as models.

Decisions: PRO-R12 and PRO-043 (Infra: Manual, covered at delivery; this task contributes automated checks): `FITOS_PROFESSIONAL_ENABLED` goes to the backend and the web, defaults to false, documented in `.env.example` and the README.

Impact: one compose line in each of two services, one `.env.example` block, a README section, three tests. No Caddy change, no new service or port, no persisted data, no `.env` or secret touched. Regression: existing suite tests (AI/OFF/Community/origins isolation tests inspect only their own names; `.env.example` key-shape test does not match `false`) keep passing.

## Phase compose

`compose.yaml`: backend.environment and frontend.environment gain `FITOS_PROFESSIONAL_ENABLED: ${FITOS_PROFESSIONAL_ENABLED:-false}`. The variable is a runtime one (no `NEXT_PUBLIC_`, no build arg). `.env.example` gains a "Professional collaboration (backend and web)" block with `FITOS_PROFESSIONAL_ENABLED=false`.

## Phase docs

README gains a "Professional collaboration setting" section: `FITOS_PROFESSIONAL_ENABLED` is passed to the backend and the web, is `false` by default (feature off), and is set to `true` in the untracked `.env` to turn it on; the stack must be recreated after changing it.

## Phase test

Three tests in `scripts/test-ai-env.sh`, same classname:
- `test_professional_flag_reaches_backend_and_web_with_its_default`: with an empty env file backend and frontend get `false`; with `true` in the env file both get `true`; no other service has the name in environment or build args.
- `test_env_example_documents_the_professional_flag`: `.env.example` assigns it `false`.
- `test_readme_documents_the_professional_flag`: README names the variable, backend and web, and the default off.

## Verification parts

PRO-043 (Infra: Manual) is contributed by the three tests above.
