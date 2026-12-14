# Plan: nature-overhaul T02 (fitos-infra)

## Shared context

Audit: the proposal review `86817bc` corrected the frozen SYS-008 verification link from
`test_caddy_serves_the_static_page_for_502_and_503`, a name that never existed, to the real
test `test_caddy_serves_the_error_page_for_502_and_503_outside_the_api` in
`scripts/test-ai-env.sh` (classname `scripts.test_ai_env`), implemented by T01 (integrated at
`0a31b64`, never reopened, §4.3 and §4.7.4). The review marked T01 affected because its assigned
verification changed, so this addressing task (`addresses: [T01]`) carries the adaptation.

Decision: no behaviour change. The page, the Caddyfile and the compose mount stay as T01 left
them. T02 only makes the link explicit in the test itself with a one-line docstring that names
the case it verifies (SYS-008), so a reader finds the frozen link from the code.

Impact: one docstring in the existing suite. No persisted data, no new test, no rename, no change
to the other 17 tests. Regression: the complete infra suite runs (18 tests, 0 failures expected).

## Phase link

Goal: add the docstring `"""SYS-008: Caddy serves the error page for 502 and 503 outside /api."""`
as the first statement of `test_caddy_serves_the_error_page_for_502_and_503_outside_the_api`.
Path: `scripts/test-ai-env.sh`. The test keeps its name and its assertions.

Task part SYS-008: linked to the same test; it passes at the tested commit because the Caddyfile
and the page are unchanged.
