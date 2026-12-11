# Plan: 10de-open-food-facts T08 (fitos-infra)

## Shared context

Audit: `compose.yaml` passes the AI settings to `backend` with `${VAR:-default}`; the
backend reads `FITOS_OFF_BASE_URL` in `app/off/config.py` with default
`https://world.openfoodfacts.org` (trailing slash stripped). `.env.example` has the AI
block; the suite `scripts/test-ai-env.sh` embeds Python unittest tests (classname
`scripts.test_ai_env`), runs `docker compose config` with `env -i` and a temp env file
(only config rendering, no `up/down`). The README documents ports, AI settings and demo data.

Decisions: D15 (HTTPS in the Compose stack is out of scope; T08 only documents mkcert or
localhost HTTPS for a phone, that typed codes work without it, documents
`FITOS_OFF_BASE_URL`, and makes compose pass it with the real service as default).
Contract `food-search-api`: `FITOS_OFF_BASE_URL` default `https://world.openfoodfacts.org`,
"Compose passes it through with this default". Case OFF-050 (Infra: Manual, covered at
delivery); this task contributes automated checks.

Impact: one compose line, one `.env.example` line, a README section, three new tests.
No Caddy change, no new service or port, no persisted-data change, no `.env` or secret
touched. Regression: the existing tests of the suite (AI settings only in backend, env
example without secrets, seed script tests) must keep passing; the AI test only checks
the AI names, so the new variable does not affect it. The new variable is not a key and
holds no secret, so the key-shaped-token check on `.env.example` passes (the URL contains
`.` and `:`, which break the 32-char token regex).

## Phase compose

In `compose.yaml` add to `backend.environment`
`FITOS_OFF_BASE_URL: ${FITOS_OFF_BASE_URL:-https://world.openfoodfacts.org}`. In
`.env.example` add a short comment and `FITOS_OFF_BASE_URL=https://world.openfoodfacts.org`
under its own "Open Food Facts (backend only)" block. Do not pass `FITOS_OFF_USER_AGENT` or
`FITOS_OFF_TIMEOUT_SECONDS` (not in scope of OFF-R12). No other service receives it.

## Phase docs

README: a section "Open Food Facts" documenting `FITOS_OFF_BASE_URL`, its default
`https://world.openfoodfacts.org`, that compose passes it to the backend only and that a
local fake or mirror can be set in `.env`. A section "HTTPS for the phone camera" stating:
the camera scan needs a secure context (HTTPS or localhost); the stack serves plain HTTP on
127.0.0.1 and this task does not change that; recommended steps with mkcert (`mkcert -install`,
create a certificate for the computer LAN name or IP, serve it with a TLS-terminating proxy
outside this stack, install the mkcert root CA on the phone) and the localhost alternative
(reach the host from the phone through a port forward/tunnel so the page origin is
`localhost`); and that typing the barcode manually always works over plain HTTP. No Caddy or
compose changes are described as part of the stack. Steps are documentation only.

## Phase test

Add three tests to `scripts/test-ai-env.sh` (same classname):
- `test_off_base_url_reaches_only_the_backend_with_the_real_default`: with an empty env file
  the backend environment has `FITOS_OFF_BASE_URL=https://world.openfoodfacts.org`; with an
  env file setting another URL the backend gets that one; no other service has the name.
- `test_env_example_documents_the_off_base_url`: `.env.example` assigns the variable to the
  real URL.
- `test_readme_documents_https_and_the_off_base_url`: README mentions `FITOS_OFF_BASE_URL`,
  `https://world.openfoodfacts.org`, `mkcert`, `HTTPS`, `localhost`, and that typed/manual
  codes work without HTTPS.

## Verification parts

- OFF-050: the three tests above are the automated contribution (compose output passes the
  variable with its default; README documents HTTPS with mkcert, typed codes and the
  variable). The phone-with-trusted-certificate check stays manual at delivery.
