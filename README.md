# FitOS infrastructure

Keep `fitos-infra`, `fitos-backend`, `fitos-web`, and `fitos-docs` as sibling checkouts. Docker
with Compose v2 is required for the integrated environment. The backend and web
repositories provide commands for component-only development.

From `fitos-infra`:

```sh
docker compose up --build --wait
./scripts/smoke.sh
```

The first startup builds MinIO from a pinned upstream source release. Subsequent
starts can reuse the cached build.

Open [FitOS](http://127.0.0.1:8080), [API docs](http://127.0.0.1:8080/api/docs),
the [Mailpit inbox](http://127.0.0.1:8025), or the
[MinIO console](http://127.0.0.1:9001). The FitOS page fetches backend health
server-side over the Compose network. The smoke check also reaches the API
through Caddy, using the same URL a browser would use. FastAPI publishes the
initial OpenAPI contract at `/api/openapi.json`.

Copy `.env.example` to `.env` to change ports or local credentials. If
`FITOS_PORT` changes, pass the matching base URL to `./scripts/smoke.sh`.
The published ports only listen on the host loopback address. PostgreSQL,
SMTP and the object-storage API are available on the Compose network.
PostgreSQL and MinIO are provisioned for later application features. The
health endpoint only checks the FastAPI process.

## AI assistant settings

The seven AI settings in `.env.example` are passed only to the backend. The
assistant is disabled by default (`FITOS_AI_ASSISTANT_ENABLED=false`). Copy the
example to the untracked `.env` and set `FITOS_AI_ASSISTANT_ENABLED=true` to
enable it. `FITOS_AI_PROVIDER=fake` is for demos without a key only. For the
real provider, set `FITOS_AI_PROVIDER=real` and keep `DEVEXPERT_API_KEY` in
`.env`.

## Demo data

With the stack running, `./scripts/seed-demo.sh` loads the demo member and
their data by running `python -m app.seed_demo` inside the `backend`
container. The script sets `FITOS_ALLOW_DEMO_SEED=true` for that run only
(`docker compose exec -e`); the variable is never part of the stack
environment, `compose.yaml` or `.env.example`.

Rerunning the script on the same day changes nothing. The dates are relative to
the run day, so a rerun on a later day needs `./scripts/seed-demo.sh --reset`,
which deletes the demo data (members with the `demo.fitos.local` email domain)
and seeds it again.

Demo credentials (fixed, local use only):

- Email: `demo@demo.fitos.local`
- Password: `FitOS-Demo-2026!`

Run `docker compose down` to stop the services. The database and object
storage volumes persist between starts.

See [Delta SDD Multirepo in FitOS](../fitos-docs/docs/dsdd.md) for the shared workflow.
