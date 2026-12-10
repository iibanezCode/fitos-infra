# Plan: demo-seed T01 (fitos-infra)

## Shared context

Audit: `compose.yaml` has the service `backend`; `scripts/smoke.sh` is POSIX sh with
`set -eu`; the suite `scripts/test-ai-env.sh` embeds Python unittest tests and writes
JUnit with classname `scripts.test_ai_env`. Neither `compose.yaml` nor `.env.example`
mentions `FITOS_ALLOW_DEMO_SEED`, and they must keep not doing so (D05, DEM-R05).

Decisions: D05 (variable `FITOS_ALLOW_DEMO_SEED=true`), D06 (code in backend; infra script
runs `python -m app.seed_demo`), D08 (credentials documented in the infra README; fixed
password `FitOS-Demo-2026!`, 16 chars, the same one backend T01 uses).

Impact: new script and README section, new tests in the existing suite. No persisted-data
change, no migration, no API change, no compose change. Regression: the two existing
tests of the suite must keep passing.

## Phase script

Add `scripts/seed-demo.sh`: `#!/bin/sh`, `set -eu`, executable. It resolves the repository root itself with `cd "$(dirname "$0")/.."` so it works from any working directory. Accepts no argument or
`--reset`; any other argument prints usage to stderr and exits 2. Runs, from the
repository root,
`docker compose exec -T -e FITOS_ALLOW_DEMO_SEED=true backend python -m app.seed_demo [--reset]`,
so the variable exists only in that exec process and never in the stack environment.
On success prints the demo credentials reminder (email and a pointer to the README).

## Phase test

Add three tests to `scripts/test-ai-env.sh` (same classname, no new file):
- `test_seed_demo_script_is_a_posix_sh_executable`: file exists, executable bit, first line
  `#!/bin/sh`, `sh -n` passes.
- `test_seed_demo_script_sets_the_permission_only_for_its_run`: runs the script with a
  fake `docker` placed first in PATH that records its arguments and the environment;
  checks the arguments contain `exec`, `-e FITOS_ALLOW_DEMO_SEED=true`, `backend`,
  `python -m app.seed_demo`, that `--reset` is forwarded only when given, that the
  fake's own environment lacks the variable (the test removes `FITOS_ALLOW_DEMO_SEED` from the environment it gives the script, and runs it from a different working directory), and that an unknown option exits nonzero
  without calling docker. Also checks `compose.yaml` and `.env.example` do not contain
  the variable name.
- `test_readme_documents_the_seed_script_and_credentials`: README mentions
  `scripts/seed-demo.sh`, `--reset`, `demo@demo.fitos.local` and the password
  `FitOS-Demo-2026!` (at least 12 characters).

## Phase docs

Add a README section "Demo data" documenting the script, the `--reset` option (a rerun on
a later day needs it, D10), the demo credentials, and that the permission variable is set
only for the run.

## Verification parts

DEM-009 (Infra: Manual; delivery performs the manual run): the task contribution is the
three automated tests above, covering script existence, the variable scoped to the exec,
reset forwarding and the documented credentials. The end-to-end run waits for backend T01.
