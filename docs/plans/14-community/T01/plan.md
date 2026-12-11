# Plan: 14-community T01 (fitos-infra)

## Shared context

Audit: `compose.yaml` passes backend settings under `backend.environment` with `${VAR:-default}` (AI settings and `FITOS_OFF_BASE_URL`). `.env.example` holds one commented block per backend setting group. The suite `scripts/test-ai-env.sh` embeds Python unittest tests (classname `scripts.test_ai_env`) that render `docker compose config` with `env -i` and a temp env file (rendering only, no `up`/`down`), as the T08 OFF tests do. The README has an "Open Food Facts" section as the model for a settings section.

Decisions and contract: COM-R12 and COM-077 (Infra: Manual, covered at delivery; this task contributes automated checks); D27 and `community-api` Reports (`FITOS_OPERATOR_EMAIL`, default `operator@fitos.local`, captured by Mailpit); D03 and D19 (`FITOS_PUBLIC_PROFILE_ENABLED`, default `false`, off until the legal checklist is met). Both go to the backend only.

Impact: two compose lines, two `.env.example` lines, a README section, three tests. No Caddy change, no new service or port, no persisted data, no `.env` or secret touched; the stack running is not restarted. Regression: existing tests of the suite (AI settings only in backend, no key-shaped tokens in `.env.example`, seed tests, OFF tests) keep passing. `operator@fitos.local` and `false` are not key-shaped tokens. The existing AI isolation test only inspects AI names so it is unaffected.

## Phase compose

`compose.yaml` backend.environment gains `FITOS_OPERATOR_EMAIL: ${FITOS_OPERATOR_EMAIL:-operator@fitos.local}` and `FITOS_PUBLIC_PROFILE_ENABLED: ${FITOS_PUBLIC_PROFILE_ENABLED:-false}`. `.env.example` gains a "Community (backend only)" block with a comment and `FITOS_OPERATOR_EMAIL=operator@fitos.local` and `FITOS_PUBLIC_PROFILE_ENABLED=false`. No other service receives either, and no `NEXT_PUBLIC_` variable is added.

## Phase docs

README gains a "Community settings" section: `FITOS_OPERATOR_EMAIL` is the address that receives report emails (default `operator@fitos.local`, captured by Mailpit locally); `FITOS_PUBLIC_PROFILE_ENABLED` turns on the public profile at `/u/[handle]` (default `false`, off until the legal checklist is met; while off, `public` cannot be saved); compose passes both to the backend only; set them in the untracked `.env`.

## Phase test

Three tests in `scripts/test-ai-env.sh`, same classname:
- `test_community_settings_reach_only_the_backend_with_their_defaults`: with an empty env file the backend gets `FITOS_OPERATOR_EMAIL=operator@fitos.local` and `FITOS_PUBLIC_PROFILE_ENABLED=false`; with an env file that sets other values the backend gets those; no other service has either name in environment or build args.
- `test_env_example_documents_the_community_settings`: `.env.example` assigns both with those defaults.
- `test_readme_documents_the_community_settings`: README mentions both names, `operator@fitos.local`, `Mailpit` and the flag default off.

## Verification parts

COM-077 (Infra: Manual) is contributed by the three tests above.
