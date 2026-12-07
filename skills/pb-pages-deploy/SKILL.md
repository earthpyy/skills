---
name: pb-pages-deploy
description: Set up or bring into line the CI/CD and deploy files for a PocketBase + Bun SPA project. The pipeline is GitHub Actions running checks, then a GHCR image build, then a Tailscale-SSH compose deploy to a VPS, then a Cloudflare Pages deploy of the frontend. PocketBase listens on loopback 127.0.0.1:809x behind cloudflared, with no Caddy or nginx. It writes compose.yaml/compose.dev.yaml/compose.test.yaml, docker/Dockerfile, .github/workflows/ci.yml. Use it whenever the user wants to add CI, a deploy pipeline, GitHub Actions, GHCR publishing, VPS deployment, Cloudflare Pages hosting or production docker compose files to a PocketBase project. Also use it to audit or "fix up", "standardise" or "make it like cufst-meeting" an existing pipeline, to drop Caddy, or to rename docker-compose files. Use it even if the user names only one piece, such as "deploy the frontend to Pages" or "push the pb image to ghcr". Not for non-PocketBase projects or other hosts (Fly, Vercel).
---

# pb-pages-deploy

The user runs several PocketBase + Vue/Bun projects and wants them all deployed the same way. The reference implementation is the cufst-meeting repo. The templates in `assets/` were taken from it, and this skill reproduces that setup in another repo or audits an existing setup against it.

## The shape of the system

- **Backend:** one PocketBase container, built from `docker/Dockerfile`, target `pb`. Migrations and hooks are baked into the image and data lives in a named volume. On the VPS it binds **only to loopback**, at `127.0.0.1:<PROD_PORT>:8090`. cloudflared runs on the host, not in compose, and routes the API hostname to `http://localhost:<PROD_PORT>`. So there is no Caddy, nginx or Traefik, and no public port. If you find a reverse proxy, flag it for removal, because TLS and the public hostname are Cloudflare's job here.
- **Frontend:** a static SPA built with Bun and deployed to Cloudflare Pages through wrangler, with `VITE_PB_URL` pointing at the public API origin. `web/public/_redirects` gives the SPA route fallback.
- **One workflow, `.github/workflows/ci.yml`, with four jobs in this order:**
  1. `checks`: runs on every PR and push. It does setup-bun (version from `packageManager`), a bun cache, `bun install --frozen-lockfile`, then `bun run lint`, `format`, `test` and `build`.
  2. `build-image`: runs only on a push to main. It builds the `pb` target with buildx and pushes `ghcr.io/<owner>/<repo>:latest` (the only tag), using the GitHub Actions (`gha`) build cache.
  3. `deploy-backend`: runs in the `production` environment. It joins the tailnet as an ephemeral `tag:pb` node, uploads `compose.yaml` over Tailscale SSH and logs in to GHCR with the job token over stdin, logging out on exit. It then runs `compose pull && up -d` on `:latest`, prunes images and polls `$PB_URL/api/health`.
  4. `deploy-frontend`: runs in `production` and needs `deploy-backend`. It builds with `VITE_PB_URL=$PB_URL` and runs `wrangler pages deploy`.

  The backend goes before the frontend so a new UI never meets old migrations. A newer push to the same ref always cancels the older run (workflow-level `cancel-in-progress: true`, on main too), so an older image can never be built or deployed over a newer one when everything rides on `:latest`. The deploy job also keeps its `deploy-production` group with `cancel-in-progress: false`, so two deploys never overlap.
- **No source checkout on the VPS.** CI writes `compose.yaml` into `$DEPLOY_PATH`. The `.env` there is created by hand once and never overwritten.

## File naming conventions

| Purpose | Path | Notes |
| --- | --- | --- |
| Prod compose (pulled image) | `compose.yaml` | service `app`, `image: ghcr.io/...:latest`, optional `.env` |
| Local dev stack | `compose.dev.yaml` | builds `pb` target, `8090:8090`, Mailpit `8025`, mounts hooks + migrations |
| API test stack | `compose.test.yaml` | `name: <project>-test`, `<PROD_PORT>:8090`, Mailpit `8026:8025`, tmpfs pb_data |
| Image | `docker/Dockerfile` | targets `web` (oven/bun), `pb` (alpine + pinned PocketBase), `app` (pb + SPA in pb_public) |
| Entrypoint | `docker/entrypoint.sh` | optional superuser upsert, then `pocketbase serve` |
| Workflow | `.github/workflows/ci.yml` | the only workflow; no separate deploy.yml |

These names are wrong and should be renamed: `docker-compose.yml`, `docker-compose.*.yml`, `compose.prod.yaml`, `compose.override.yaml` used for dev, a root `Dockerfile`, and split `deploy.yml` / `build.yml` workflows.

## Workflow

### 1. Inspect the repo

Read whatever already exists: compose files of any name, Dockerfiles, `.github/workflows/*`, `package.json` (`packageManager`, scripts), `.env.example`, `.dockerignore`, the README's deploy section, and the `pb/` and `web/` layout. Get the GHCR owner and repo from `git remote get-url origin`, **lowercased**, because GHCR rejects uppercase. Use the PocketBase version pinned in any existing Dockerfile or compose file. If none is pinned, look up the latest PocketBase release and confirm it with the user. Take the Bun version from `packageManager`.

The templates assume `web/` holds the SPA and `pb/pb_hooks` + `pb/pb_migrations` hold the backend. If the repo is laid out differently, adapt the paths in every file consistently rather than moving the user's code.

### 2. Ask the user

Ask for **the production port every time**, even if a repo already has one: the user tracks which 809x ports are taken on the VPS and wants to choose consciously. Offer 8091–8099, not 8090, which is the local dev port. Mention the port currently in the repo, if there is one, as an option. A port the repo already uses doesn't count as the user's choice. If the user named the port in this same request, that is their answer, so don't ask again. Never pick one yourself: if you can't ask, stop and say which port you need.

In the same round, ask only for facts you couldn't find:
- the app name and domain, for `.env.example` and the README hostnames
- the Pages project name, if they want it in the README
- whether `bun run test` exists. If it doesn't, drop that step and say so. Don't invent a test script.

Batch these into one question round.

### 3a. Fresh setup

Copy each template from `assets/` to its destination and fill every placeholder. Then `grep -rn '{{' <files>`; there should be no hits.

| Asset | Destination |
| --- | --- |
| `assets/github/ci.yml` | `.github/workflows/ci.yml` |
| `assets/compose.yaml`, `compose.dev.yaml`, `compose.test.yaml` | repo root |
| `assets/docker/Dockerfile`, `assets/docker/entrypoint.sh` | `docker/` (make `entrypoint.sh` executable) |
| `assets/env.example` | `.env.example` |
| `assets/dockerignore` | `.dockerignore` |
| `assets/_redirects` | `web/public/_redirects` |
| `assets/README-production.md` | replace or append the README's `## Production` section |

The placeholders are `{{GH_OWNER}}`, `{{GH_REPO}}`, `{{PROD_PORT}}`, `{{PROJECT}}` (the short name used in the test compose project), `{{PB_VERSION}}`, `{{BUN_VERSION}}`, `{{APP_NAME}}` and `{{APP_DOMAIN}}`.

The templates come from a real project, so a few lines are specific to it. Check them against this repo:
- `compose.test.yaml` sets `PB_ADMIN_*` / `PB_SUPERUSER_*` test accounts. Keep `PB_SUPERUSER_*`, which the entrypoint uses. Keep `PB_ADMIN_*` only if this project's hooks read them.
- `compose.dev.yaml` and `compose.test.yaml` set `APP_URL` / `SMTP_*` for Mailpit. Keep them if the project sends mail, and remove Mailpit if it doesn't.

### 3b. Adjust an existing setup

Don't overwrite first. Compare what exists with the conventions above and show the user a gap table, with one row per finding and the fix next to it. Typical findings are:
- a file to rename
- a missing job, or jobs in the wrong order (frontend before backend)
- a port bound to `0.0.0.0` or the wrong 809x
- a Caddy/nginx service or Caddyfile to delete
- extra `:<sha>` tags or an `IMAGE_TAG` pin (this setup uses `:latest` only)
- `cancel-in-progress` limited to PRs, which lets an older main run race a newer one
- a GHCR password passed on the command line
- Node/pnpm setup where Bun is expected
- an unpinned PocketBase version

Ask which rows to apply. The user may deliberately keep some differences, such as an extra job, a different health path or added env vars. Then apply only those, and preserve the project-specific steps already in their files.

When renaming compose files, also update every reference to them: README, CLAUDE.md, package.json scripts and test setup files. A rename that leaves `docker compose -f docker-compose.dev.yml` in the docs is a half-done job.

### 4. Verify locally

- `docker compose -f <file> config -q` for each compose file. The user's Docker runs on Colima, so if the socket is unreachable, run `colima start`.
- `bun install --frozen-lockfile`, then the same `bun run` steps as the `checks` job.
- Optionally `docker build -f docker/Dockerfile --target pb .` to prove the image builds.
- Run `actionlint` on the workflow if it's already installed. Don't install it.

Stop anything you started, and don't push or commit unless asked.

### 5. Hand over the manual steps

CI can't do everything. End with a short checklist of what the user must do once, taken from the README section you wrote:
- the VPS needs Docker, cloudflared and Tailscale with `--ssh`
- create `$DEPLOY_PATH/.env`
- route the cloudflared hostname to `http://localhost:<PROD_PORT>`
- set up the Tailscale `tag:pb` OAuth client and the policy for SSH and port 22
- create the Pages project as Direct Upload
- add the GitHub `production` environment secrets (`TS_OAUTH_CLIENT_ID`, `TS_OAUTH_SECRET`, `CLOUDFLARE_API_TOKEN`, `CLOUDFLARE_ACCOUNT_ID`) and variables (`DEPLOY_PATH`, `SSH_HOST`, `SSH_USER`, `PB_URL`, `CF_PAGES_PROJECT`)

Remind the user that the GHCR package is private by default. The deploy uses the job token, so that works, but a manual `docker pull` on the VPS needs `docker login`.
