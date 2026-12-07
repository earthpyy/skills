---
name: use-restic
description: Add nightly restic backups to an existing docker-compose system on a VPS, following the acro-crms pattern. A pinned restic container sends a systemd-timer job's output to DigitalOcean Spaces. It covers Postgres pg_dump, SQLite/PocketBase VACUUM INTO, and file volumes, with 7-daily/2-weekly retention, a Sunday prune and check, and an Uptime Kuma push monitor. It installs through an Ansible role or through the CI deploy job (GitHub Actions over SSH). Use it when the user runs /use-restic, or asks to "add backups", "back up the database / pb_data / uploads", "set up restic", "nightly backup to Spaces/S3", or "do backups like acro-crms" for a self-hosted project, even if restic isn't named. Not for managed databases (RDS, Supabase), for desktop or laptop backup, or for one-off manual dumps.
---

# use-restic

The user's reference implementation is acro-crms (`ansible/roles/backup`, `docs/backups.md`). This skill rebuilds that setup in another project, made generic so that one script can handle Postgres, SQLite and plain files.

## The pattern (fixed defaults)

Keep these unless the user asks otherwise. They are deliberate choices, so don't re-ask them.

- **restic runs as a pinned container** (`restic/restic:<version>`). Nothing is installed on the host. A named volume, `<app>-restic-cache`, keeps restic's cache between runs. SQLite copies use a pinned `keinos/sqlite3:<version>` container for the same reason.
- **The destination is DigitalOcean Spaces**: `s3:https://<region>.digitaloceanspaces.com/<bucket>/<app>`. It is a bucket of its own, with a key scoped to that bucket and Read/Write/Delete rights. Never share a key or bucket with build artifacts.
- **A systemd timer** runs `/usr/local/bin/<app>-backup` as the deploy user at `*-*-* 02:00:00 Asia/Bangkok` with `Persistent=true`. Secrets live in `/etc/<app>-backup/`, owned root:deploy user with mode 0640.
- **Retention is `restic forget --keep-daily 7 --keep-weekly 2`** after every run. On Sundays the run adds `--prune` and then `restic check --read-data-subset=10%`. **Never use a bucket lifecycle rule**: restic packs are shared between snapshots, so expiring objects by age corrupts the repository.
- **Every dump is verified before upload.** Postgres gets `pg_restore --list` and SQLite gets `PRAGMA integrity_check`, so a broken dump fails tonight rather than on restore day.
- **Uptime Kuma push monitor**: `up` with the duration on success, `down` with **only the failed step's name** on failure (never tool output). Kuma alarms on its own after 26 h of silence. An unreachable Kuma never fails a backup.
- Each night makes one snapshot (`--host <app>-prod`, tag `nightly`), and the dumps are always deleted after the run.

Differences from acro-crms that the user decided on: **no `make backup` / `make restore-drill` targets and no restore-drill script**. The docs carry a restore runbook and the "run it now" commands instead.

## What's bundled

| File | Use |
| --- | --- |
| `assets/backup.sh` | The backup script for both install modes, driven by `backup.conf`. Copy it as is: only the `__APP__` and `__DOCS_PATH__` placeholders change |
| `assets/ansible/roles/backup/` | The Ansible role: defaults, tasks, and templates for `backup.conf`, `restic.env`, `.service` and `.timer` |
| `assets/ci/backup.conf`, `assets/ci/install.sh` | The non-Ansible install. Goes in `backup/` in the repo, and the deploy job runs `install.sh` with sudo |
| `assets/ci/ci-step.yml` | The GitHub Actions step that uploads `backup/` and pipes in the secrets |
| `references/docs-template.md` | The skeleton for `docs/backups.md` or the README section |

## Workflow

### 1. Inspect the project

Find out, without asking:

- **The install mode.** If there is an `ansible/` directory with roles and a provision playbook, use **Ansible**. If a CI workflow deploys over SSH (for example the pb-pages-deploy shape: Tailscale SSH, `compose.yaml` copied to `$DEPLOY_PATH`), use the **deploy job**. If it's neither, stop and ask how the server is managed.
- **The data**, from the production compose file:
  - a Postgres service, which gives `PG_SERVICE`. The script dumps `$POSTGRES_DB` as `$POSTGRES_USER` from that container's own environment. If the service uses other variable names, adapt the `sh -c` line.
  - SQLite databases. For PocketBase these are `/pb/pb_data/data.db` and `/pb/pb_data/auxiliary.db`, or whatever path its volume is mounted at. They give `SQLITE_SERVICE` + `SQLITE_FILES`.
  - file data worth keeping: uploads, `pb_data/storage`, an S3-compatible store's data volume such as RustFS or MinIO. These give `FILES` entries as `service:/path/inside/container`.
  - Leave out data that can be rebuilt: Redis, caches, Caddy certificates, `node_modules`. Name these in the docs table as "No".
- **The app name** for `__APP__`, short and lowercase: the compose project name or the repo name. **The compose project directory** on the server: the Ansible var (`crms_dir`-style) or `$DEPLOY_PATH`.
- **Whether there is an egress proxy.** In Ansible, look in group_vars for `docker_https_proxy`-style variables and point `backup_https_proxy` / `backup_no_proxy` at them. The restic container already picks a proxy up from `~/.docker/config.json`, so only the host's curl to Kuma needs these.
- **How secrets are kept**: the Ansible vault file and how its values are mapped into plain variables, or the GitHub environment the deploy job uses.
- **The docs.** Does `docs/` exist? Does `CLAUDE.md` have deploy/ops sections?
- **The current image tags.** Look up the newest `restic/restic` and `keinos/sqlite3` tags (`curl -s 'https://hub.docker.com/v2/repositories/restic/restic/tags?page_size=5&ordering=last_updated'`). Skip `latest` and `.sig` tags. Pin those versions.

### 2. Ask the user (one round)

Show what you found: the mode, the sources you plan to back up and the ones you plan to skip, and the app name. Then ask only for what you couldn't find:

- the Spaces **bucket name** and **region** (the default is `sgp1`)
- confirmation of the source list, which is the place they're most likely to correct you
- the deploy job only: the SSH user the service should run as, if it isn't `vars.SSH_USER`

Don't ask for secret values. They go into the vault or into GitHub secrets, which the user fills in themselves (step 5).

### 3a. Ansible mode

1. Copy `assets/ansible/roles/backup/` to `ansible/roles/backup/`, and copy `assets/backup.sh` to `ansible/roles/backup/files/backup.sh`.
2. Fill the placeholders: `__APP__`, `__DOCS_PATH__`, `__RESTIC_VERSION__`, `__SQLITE_VERSION__`, `__APP_DIR__` (for example `"{{ crms_dir }}"`), `__RESTIC_HOST__` (`<app>-prod`), `__PG_SERVICE__`, `__SQLITE_SERVICE__`, `__SQLITE_FILES__` and `__FILES__`. Empty strings are fine for unused sources.
3. Add `backup_s3_endpoint_host` and `backup_s3_bucket` to the prod group_vars. Add a comment there saying the bucket has its own key with Read/Write/Delete rights, scoped to this bucket only. Map the vault secrets the way the project already maps them (`backup_restic_password: "{{ vault_backup_restic_password }}"` and so on). Point the proxy variables at the existing ones if there are any.
4. Add `backup` to the **provision** playbook's roles, with a comment that it needs the `vault_backup_*` secrets. Don't add it to deploy: the backup changes rarely, and provisioning is the place for host setup.
5. If the project has a syntax-check target or list of playbooks, nothing new needs registering, because there are no new playbooks.

### 3b. Deploy-job mode

1. Create `backup/` in the repo from `assets/backup.sh`, `assets/ci/backup.conf` and `assets/ci/install.sh`. Make both scripts executable. Fill the same placeholders, plus `__S3_ENDPOINT_HOST__` and `__S3_BUCKET__`.
2. Insert `assets/ci/ci-step.yml` into the deploy job, **after** the step that restarts the app. That job has already joined the tailnet or set up SSH, so reuse its SSH command style. Match the secret and var names to what the workflow already uses.
3. The step runs `sudo -n`, so the deploy user needs passwordless sudo for that command. Tell the user; don't hide it. If they won't grant sudo, the fallback is to run `install.sh` once by hand over SSH and drop the CI step. Offer it, but don't do it unasked.

### 4. Docs

- If `docs/` exists, write `docs/backups.md` from `references/docs-template.md`. Fill every `<...>`, drop the sections for sources that aren't backed up, and keep the template's "Accepted risks" honest: list each "No" row with its reason. Link to it from the README's deploy section.
- If there's no `docs/`, add a short `## Backups` section to the README instead, as the template describes.
- If `CLAUDE.md` has deploy/ops sections, add a short **Backups** section with the rules a future change could break: no lifecycle rule, where the role or step runs, which docs file to update, and that secrets never go in compose files. Follow any docs-maintenance rule the project's CLAUDE.md states.
- If the project's formatter covers markdown, run it.

### 5. Verify

- `grep -rn '__[A-Z_]*__'` over every file you wrote. There should be no hits.
- `bash -n` on each script, then shellcheck in a container: `docker run --rm -v "$PWD:/mnt" -w /mnt koalaman/shellcheck:stable <scripts>`.
- Ansible: run `ansible-playbook <provision playbook> --syntax-check` with the project's own ansible (for example `ansible/.venv/bin/ansible-playbook`). Don't install ansible globally.
- Deploy job: run `actionlint` only if it's already installed.
- Don't run anything against the production server, and don't commit unless the user asks.

### 6. Hand over the manual steps

End with the one-time checklist from the docs, filled in:

1. Create the Spaces bucket: private, no CDN, **no lifecycle rules**.
2. Create a scoped key with Read/Write/Delete rights.
3. Add an Uptime Kuma **Push** monitor with a 26 h heartbeat and retries 0, and take its URL without the query string.
4. Generate a restic password (`openssl rand -base64 48`) and **also keep it in the password manager**. Without it, the backups are unreadable.
5. Put the secrets in the vault (`vault_backup_s3_access_key_id`, `vault_backup_s3_secret_access_key`, `vault_backup_restic_password`, `vault_backup_kuma_push_url`) or in GitHub environment secrets (`BACKUP_RESTIC_PASSWORD`, `BACKUP_S3_ACCESS_KEY_ID`, `BACKUP_S3_SECRET_ACCESS_KEY`, `BACKUP_KUMA_PUSH_URL`), and grant sudo for the deploy job.
6. Install by running the provision playbook or deploying, then run it once (`sudo systemctl start <app>-backup.service`) and check that Kuma turns green.
