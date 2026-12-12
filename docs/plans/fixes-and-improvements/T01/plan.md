# Plan: fixes-and-improvements T01 (fitos-infra)

## Shared context

Audit: `compose.yaml` passes the backend settings explicitly in `services.backend.environment`
with `${NAME:-default}` interpolation. It does not pass `FITOS_ALLOWED_ORIGINS`, so the backend
(`app/config.py`) always falls back to its own default
`http://localhost:8080,http://127.0.0.1:8080` and a login from an HTTPS origin such as a phone
is rejected by the CSRF origin check (`app/security/csrf.py`). `.env.example` has no entry for
it. The README has sections for HTTPS, community settings and "Demo data" (which mentions
`./scripts/seed-demo.sh --reset` only as the way to refresh after a day change).
`scripts/test-ai-env.sh` embeds the unittest suite (classname `scripts.test_ai_env`) with
helpers `compose_config` and `as_mapping`, and per-setting tests for compose, `.env.example`
and README.

Decisions: SYS-R05 fixes the default to the two local origins and requires the variable in
compose, `.env.example` and the README, plus the demo reset step. The running local stack
uses a scratchpad override for an iPhone origin; it is not touched, compose is validated with
`docker compose config` only.

Impact: compose environment, `.env.example` and README text, plus tests in the existing suite.
No persisted-data change, no migration, no backend change. Regression: all existing tests
of the suite keep passing; the variable reaches only the backend.

## Phase compose

In `compose.yaml` add to `backend.environment`
`FITOS_ALLOWED_ORIGINS: ${FITOS_ALLOWED_ORIGINS:-http://localhost:8080,http://127.0.0.1:8080}`.
In `.env.example` add a commented section (backend only) explaining that it is a comma separated
list of origins allowed to log in, that the default is the two local origins, and a commented
example line with the full value (both local origins plus the HTTPS origin, no spaces after commas), noting that the value replaces the default. The setting is set as a real assignment
`FITOS_ALLOWED_ORIGINS=http://localhost:8080,http://127.0.0.1:8080` so tests can read the default.

## Phase docs

README: a new "Allowed origins" section: what the variable is, the default, that it reaches
only the backend, that the value replaces the default (the backend splits it on commas, with no merging and no
whitespace stripping), so the value must repeat the two local origins and add the HTTPS origin,
with no spaces after commas, for example
`FITOS_ALLOWED_ORIGINS=http://localhost:8080,http://127.0.0.1:8080,https://192.168.1.20:8443`
(the origin of the HTTPS proxy of the "HTTPS for the phone camera" section), set in `.env`, then
recreate the backend (`docker compose up -d backend`) for a login from another device. It also
says that a changed `FITOS_PORT` requires setting `FITOS_ALLOWED_ORIGINS` too, because the
default origins use port 8080. Also, in
"Demo data", a step stating to run `./scripts/seed-demo.sh --reset` before each manual
delivery check, so the demo member holds only the seeded data.

## Phase test

Add three tests to `scripts/test-ai-env.sh` (same classname, no new file):
- `test_allowed_origins_reach_only_the_backend_with_the_local_default`: `docker compose config`
  with an empty env file gives the backend the two local origins; with a custom env file gives
  the custom value; no other service receives the variable in environment or build args.
- `test_env_example_documents_the_allowed_origins`: `.env.example` assigns the variable with the
  two local origins as value.
- `test_readme_documents_the_allowed_origins_and_the_demo_reset`: README mentions
  `FITOS_ALLOWED_ORIGINS`, the two origins, `HTTPS`, the full example value with both local origins and an HTTPS origin, the `FITOS_PORT` note, and `seed-demo.sh --reset` together with
  the phrase `before each manual delivery check`.

## Verification parts

SYS-006 (Infra: Manual; the orchestrator runs the phone login at delivery): the contribution is
the first two tests (compose default and override, documented in `.env.example`); the README
part is covered by the third. SYS-007 (Infra: Manual): the third test checks the README names
the reset as a step before each manual delivery check.
