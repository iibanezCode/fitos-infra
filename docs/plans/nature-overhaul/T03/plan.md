# Plan: nature-overhaul T03 (fitos-infra)

## Shared context

Audit: the proposal review `86817bc` corrected the frozen SYS-008 verification link, which marked
the integrated T01 (`0a31b64`) as affected. T01 is never reopened (§4.3, §4.7.4), and a task counts
as covered only when addressing tasks cover all its cases. T02 addresses SYS-008; this task
(`addresses: [T01]`) covers the other T01 case, SYS-009, whose automated contribution is the test
`test_caddy_keeps_proxying_the_root_and_the_api` in `scripts/test-ai-env.sh` (classname
`scripts.test_ai_env`).

Decision: no behaviour change. The page, the Caddyfile and the compose mount stay as T01 left
them. T03 only makes the link explicit with a one-line docstring naming the case.

Impact: one docstring in the existing suite. No persisted data, no new test, no rename, no change
to the other tests. Regression: the complete infra suite runs.

## Phase link

Goal: add the docstring `"""SYS-009: Caddy keeps proxying the root and the API."""` as the first
statement of `test_caddy_keeps_proxying_the_root_and_the_api`. Path: `scripts/test-ai-env.sh`.
The test keeps its name and assertions.

Task part SYS-009: linked to that test; it passes at the tested commit because the Caddyfile is
unchanged.
