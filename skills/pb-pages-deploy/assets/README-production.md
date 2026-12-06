## Production

The SPA is hosted on Cloudflare Pages. PocketBase (API, hooks, migrations) runs on a VPS behind a Cloudflare Tunnel (cloudflared installed on the host). `.github/workflows/ci.yml` runs lint, format, unit tests and build on every PR and push. On a push to `main` it then:

1. Builds the PocketBase image (`docker/Dockerfile` target `pb`) and pushes it to `ghcr.io/{{GH_OWNER}}/{{GH_REPO}}` as `:latest` and `:<sha>`.
2. Joins the tailnet as an ephemeral `tag:pb` node and Tailscale-SSHes into the VPS. It runs `mkdir -p $DEPLOY_PATH`, uploads `compose.yaml`, logs in to GHCR with the run's token, then runs `docker compose pull && up -d` pinned to `:<sha>`.
3. Waits for `$PB_URL/api/health`.
4. Builds the SPA with `VITE_PB_URL=$PB_URL` and deploys it to Pages with wrangler.

The backend goes first, so the new UI never runs against old migrations.

### One-time VPS setup

The VPS needs Docker, cloudflared and Tailscale. No source checkout is needed: CI creates `$DEPLOY_PATH` and writes `compose.yaml` into it. Create `$DEPLOY_PATH/.env` from `.env.example` by hand (`APP_URL` = Pages domain, plus `PB_ADMIN_*`, `SMTP_*` and `MAIL_FROM_*`). It is never overwritten. PocketBase listens on `127.0.0.1:{{PROD_PORT}}`.

Install cloudflared on the host and route the API hostname (e.g. `api.{{APP_DOMAIN}}`) to `http://localhost:{{PROD_PORT}}`.

Tailscale: enable Tailscale SSH on the VPS (`tailscale up --ssh`), create the `tag:pb` tag and an OAuth client (Auth Keys write, tag `tag:pb`), and allow it in the tailnet policy, e.g. `"ssh": [{"action": "accept", "src": ["tag:pb"], "dst": ["tag:server"], "users": ["deploy"]}]` plus a grant from `tag:pb` to the VPS on port 22.

### GitHub `production` environment

| Kind | Name | Value |
| --- | --- | --- |
| Secret | `TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET` | Tailscale OAuth client |
| Secret | `CLOUDFLARE_API_TOKEN` | Token with *Cloudflare Pages: Edit* |
| Secret | `CLOUDFLARE_ACCOUNT_ID` | Cloudflare account id |
| Variable | `DEPLOY_PATH` | Directory on the VPS that holds `compose.yaml` and `.env` (CI creates it) |
| Variable | `SSH_HOST`, `SSH_USER` | VPS tailnet name (MagicDNS) and deploy user (needs Docker access) |
| Variable | `PB_URL` | Public API origin, e.g. `https://api.{{APP_DOMAIN}}` |
| Variable | `CF_PAGES_PROJECT` | Pages project name (create it once, as a Direct Upload project) |

Add the custom domain to the Pages project in the Cloudflare dashboard. `web/public/_redirects` handles the SPA route fallback.

The single-container image (`docker/Dockerfile` target `app`, with the SPA in `pb_public`) still builds if you ever want same-origin hosting.
