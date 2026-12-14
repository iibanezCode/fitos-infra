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

## Open Food Facts

The backend looks foods up in Open Food Facts. `FITOS_OFF_BASE_URL` sets the
base URL of that API; its default is `https://world.openfoodfacts.org`.
`compose.yaml` passes it to the backend only, with that default, so the stack
works without setting it. Set it in the untracked `.env` only to point the
backend at a local fake or mirror.

## Community settings

Two community settings are passed only to the backend and are documented in
`.env.example`. `FITOS_OPERATOR_EMAIL` is the address that receives report
emails; its default is `operator@fitos.local`, and locally Mailpit captures
those emails. `FITOS_PUBLIC_PROFILE_ENABLED` turns on the public profile at
`/u/[handle]`; it is `false` by default and stays off until the legal
checklist is met. While it is off, a profile field cannot be saved as
`public`. Set either in the untracked `.env` to change it.

## Professional collaboration setting

`FITOS_PROFESSIONAL_ENABLED` turns on the professional collaboration feature.
`compose.yaml` passes it to the backend and the web, and it is `false` by
default, so the feature is off. Set `FITOS_PROFESSIONAL_ENABLED=true` in the
untracked `.env` and recreate the stack to enable it. It is documented in
`.env.example`.

## HTTPS for the phone camera

Scanning a barcode with the phone camera needs a secure context: the page must
be served over HTTPS (or from `localhost`). The stack serves plain HTTP on
`127.0.0.1`, and this repository does not change that. Typing the barcode
manually always works, without HTTPS, so the camera is optional.

To use the camera on a phone, serve the stack over HTTPS yourself, outside
this Compose stack:

1. Install [mkcert](https://github.com/FiloSottile/mkcert) and run
   `mkcert -install` to create a local certificate authority.
2. Create a certificate for the name or IP address the phone will use, for
   example `mkcert 192.168.1.20 localhost`.
3. Put an HTTPS reverse proxy that uses that certificate in front of
   `http://127.0.0.1:8080` (the published FitOS port).
4. Install the mkcert root CA on the phone (`mkcert -CAROOT` shows where it
   is) and trust it, so the browser accepts the certificate.
5. Open the HTTPS address on the phone. The page loads over HTTPS with a
   trusted certificate and the camera becomes available.

Alternatively, make the page origin `localhost` on the device that has the
camera, for example by forwarding the phone's `localhost:8080` to the computer
running the stack; `localhost` counts as a secure context without a
certificate.

## Allowed origins

The backend only accepts a login from an allowed origin.
`FITOS_ALLOWED_ORIGINS` is a comma separated list of those origins; its default
is `http://localhost:8080,http://127.0.0.1:8080`. `compose.yaml` passes it to
the backend only, with that default, so the stack works without setting it.

To log in over HTTPS from another device, such as a phone using the HTTPS
proxy described above, list its origin in the untracked `.env`. The value
replaces the default, so repeat the two local origins and add the HTTPS one,
with no spaces after the commas:

```sh
FITOS_ALLOWED_ORIGINS=http://localhost:8080,http://127.0.0.1:8080,https://192.168.1.20:8443
```

Then recreate the backend with `docker compose up -d backend`. If you change
`FITOS_PORT`, set `FITOS_ALLOWED_ORIGINS` too, because the default origins use
port 8080.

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

Run `./scripts/seed-demo.sh --reset` before each manual delivery check, so the
demo member holds only the seeded data and not what earlier manual tests left.

Demo credentials (fixed, local use only):

- Email: `demo@demo.fitos.local`
- Password: `FitOS-Demo-2026!`

Run `docker compose down` to stop the services. The database and object
storage volumes persist between starts.

See [Delta SDD Multirepo in FitOS](../fitos-docs/docs/dsdd.md) for the shared workflow.
