# Plan: nature-overhaul T01 (fitos-infra)

## Shared context

Audit (base `84d110e`): `infra/Caddyfile` has one site `:80` with `encode zstd gzip`,
`handle /api/*` → `reverse_proxy backend:8000` and a catch-all `handle` →
`reverse_proxy frontend:3000`. It has no `handle_errors`, so when the frontend container is
stopped or not yet listening Caddy answers 502 with an empty body. `compose.yaml` mounts only
`./infra/Caddyfile:/etc/caddy/Caddyfile:ro` in `caddy` (image `caddy:2-alpine`, 2.11 locally).
The frontend healthcheck fetches `http://127.0.0.1:3000` inside the frontend container and the
Caddy healthcheck fetches `http://127.0.0.1/api/health`; neither goes through the error route.
`scripts/test-ai-env.sh` embeds the unittest suite (classname `scripts.test_ai_env`) with the
helpers `compose_config` and `as_mapping`; it has no Caddyfile or HTML test yet.

Decisions: D09 (static Caddy page for 502/503, `/` keeps answering 200) and SYS-R06. The
visual reference is the approved mockup `assets/design-overhaul-inventario/maquetas/06-estados-y-errores.html`
(section «Caddy · 502/503») with the DESIGN.md v3.0 palette: wood (`bg-canvas` `#C8AC86`,
`text-primary` `#241809`, `action-primary` `#44603D`, `on-action` `#F1EBDD`, `focus-ring`
`#2F4A2B`) and warm charcoal (`#262723`, `#F0EADC`, `#8DB087`, `#16200F`, `#A9CCA3`); system
serif for the title and `system-ui` for text, no web fonts. Copy is taken verbatim from the
mockup: title «FitOS no responde ahora mismo», text «Puede que se esté actualizando. Espera un
momento y vuelve a intentarlo.», link «Volver a intentarlo» and the small «Error 502» line,
which shows the actual status (502 or 503). No other product copy is added.

Approach (prototyped with `caddy validate` and a throwaway `caddy:2-alpine` container with
`--network none`, no published ports, removed afterwards; the running compose project was not
touched): a site-level `handle_errors 502 503` with a named matcher `not path /api/*`; inside
it `root * /srv/errors`, `rewrite * /proxy-error.html`, `header Cache-Control "no-store"`,
`templates` and `file_server { status {err.status_code} }`. In the prototype GET, HEAD and
POST on `/` and `/app` answered 502 with the page and `Error 502`, while `/api/health` kept
Caddy's own empty 502 (the error route has no handler for `/api/*`). Responses the upstreams
return themselves (including the backend's 4xx/5xx JSON) do not enter `handle_errors`, so API
errors are unchanged, and nothing changes while the frontend answers, so `/` keeps answering
200 and both healthchecks are unaffected.

Impact: one new static file, the Caddyfile, the Caddy volumes in compose, and tests in the
existing suite. No persisted-data change, no migration, no change to backend or web. The
running stack is not restarted or modified; SYS-009 is exercised manually at delivery.
Regression: every existing test in `scripts/test-ai-env.sh` keeps its name and passes; this is
the only infra task of the proposal, so the complete suite runs.

## Phase page

New `infra/errors/proxy-error.html`, a single self-contained page:
- `<!doctype html>`, `<html lang="es">`, `<meta charset="utf-8">`, a viewport meta,
  `<meta name="color-scheme" content="light dark">` and `<title>FitOS no responde ahora
  mismo</title>`.
- One inline `<style>` element and no `<link>`, `<script>`, `<img>` or other element or
  attribute that loads a resource (`src`, `srcset`, `url(`, `@import`, `@font-face`, no
  `http://`/`https://` reference). Fonts: `Georgia, 'Times New Roman', serif` for the title and
  `system-ui, -apple-system, 'Segoe UI', sans-serif` for text, as in the mockup.
- Layout from the mockup: centred box (`max-width: 34ch`, `display: grid`, `gap: 12px`,
  centred text), title 28 px normal weight, text 15 px with line height 1.5, the link as a
  14 px-radius button (600 weight, `12px 20px` padding) and the small status line 12.5 px at
  0.85 opacity.
- Colours: the wood values by default and the warm charcoal values in
  `@media (prefers-color-scheme: dark)`; the button uses `action-primary`/`on-action`; a
  visible `:focus-visible` outline of 2 px `focus-ring` at 3 px offset (DESIGN.md focus rule).
- The link is `<a href="">Volver a intentarlo</a>`, which reloads the current URL without a
  script. The status line is `Error {{placeholder "http.error.status_code"}}`, rendered by
  Caddy's `templates` so it reads 502 or 503.

## Phase proxy

`infra/Caddyfile`: keep `encode`, `handle /api/*` and the catch-all `handle` unchanged and add
inside the `:80` site:

```
handle_errors 502 503 {
	@web not path /api/*
	handle @web {
		root * /srv/errors
		rewrite * /proxy-error.html
		header Cache-Control "no-store"
		templates
		file_server {
			status {err.status_code}
		}
	}
}
```

`compose.yaml`: add `./infra/errors:/srv/errors:ro` to the `caddy` volumes (a directory
mount, so an edited page is picked up without recreating the container). Healthchecks,
ports and the other services are unchanged.

## Phase test

Add four tests to `scripts/test-ai-env.sh` (same classname, no new file, existing tests
untouched). A small helper parses the Caddyfile into nested blocks (tokens per line, a block
opens on a lone `{` token and closes on a lone `}`, so placeholders such as
`{err.status_code}` stay tokens), and the HTML is read with `html.parser`, so the checks do
not depend on formatting:
- `test_caddy_serves_the_error_page_for_502_and_503_outside_the_api`: the `:80` site has
  exactly one `handle_errors` whose arguments are `502 503`; it defines a matcher
  `not path /api/*` and a `handle` on that matcher with `root * /srv/errors`,
  `rewrite * /proxy-error.html`, `templates`, `file_server` with `status {err.status_code}`
  and the no-store header; there is no handler for `/api/*` in the error route; the rewritten
  file exists under `infra/errors`.
- `test_caddy_error_page_is_spanish_with_inline_styles_only`: `lang="es"`, the colour-scheme
  meta `light dark`, the title «FitOS no responde ahora mismo» as `h1`, the frozen text, the
  link «Volver a intentarlo» with `href=""`, the status placeholder; no `script`, `link`,
  `img`, `iframe`, `object`, `embed`, `source`, `video` or `audio` element, no `src`/`srcset`
  attribute, no `url(`, `@import`, `@font-face` or `http(s)://`; the style contains the
  `prefers-color-scheme: dark` media query and the wood and charcoal hex values listed above.
- `test_compose_mounts_the_error_page_in_caddy`: `docker compose config` gives `caddy` a
  read-only bind mount whose source is the repo's `infra/errors` and whose target equals the
  Caddyfile `root` of the error route; the Caddyfile mount stays.
- `test_caddy_keeps_proxying_the_root_and_the_api`: the site still has `handle /api/*` →
  `reverse_proxy backend:8000` and a catch-all `handle` → `reverse_proxy frontend:3000`, and
  its only top-level directives are `encode`, those two `handle` blocks and `handle_errors`
  (so nothing answers `/` itself); `handle_errors` matches no 2xx code; the frontend
  healthcheck still fetches `http://127.0.0.1:3000` and the Caddy healthcheck
  `http://127.0.0.1/api/health`.

## Verification parts

SYS-008 (Infra: Automated): the first three tests read the Caddyfile, the page and the
compose file as the case states. SYS-009 (Infra: Manual; run at delivery by stopping and
starting the frontend of the candidate stack): the task contributes the fourth test (root and
API still proxied, healthchecks unchanged) and the first (the page is served for 502/503
outside `/api`); the actual 200/502 behaviour and the system scheme are validated manually.
