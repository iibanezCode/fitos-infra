# Plan: 10de-open-food-facts T12 (fitos-infra)

## Shared context

Audit: T08 already delivered `compose.yaml` (backend receives `FITOS_OFF_BASE_URL` with default `https://world.openfoodfacts.org`), the `.env.example` entry, the README section on HTTPS for the camera (mkcert, localhost, typed codes work without HTTPS) and three tests in `scripts/test-ai-env.sh` (classname `scripts.test_ai_env`). The agreement changed through later proposal reviews with no behavior change; this task (`addresses` T08) re-attests OFF-050 against the current agreement. As in 14-community T01, the plan is the pattern for infra.

Decisions and contract: D03 (base URL default, passed by Compose), D15 (HTTPS in the stack is out of scope; the README only documents it), OFF-R12 and OFF-050 (Infra: Manual, covered at delivery).

Impact: no change to compose, `.env.example`, README, Caddy, services or persisted data; no `.env` touched; the stack is not restarted and `docker compose up/down` is not run (the suite only renders `docker compose config`). Regression: `sh scripts/test-ai-env.sh` must pass in full, including the existing AI, seed, OFF and community tests.

## Phase infra-check

Verification only (`changes_data: false`). No file is modified; the phase runs the existing suite `scripts/test-ai-env.sh` and confirms that the three T08 tests still pass at the current base. The three existing tests are linked as the automated evidence.

## Verification parts

OFF-050 (Infra: Manual): the three existing tests are the task's automated contribution: the compose output passes `FITOS_OFF_BASE_URL` to the backend only with its default, `.env.example` documents it, and the README documents HTTPS with mkcert, localhost, that typed codes work without it and the variable. The phone with a trusted certificate stays manual at delivery.
