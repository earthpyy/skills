# docs/backups.md template

Fill this in for the project and write it to `docs/backups.md`, but only when the project already
has a `docs/` folder. Otherwise put a short `## Backups` section in the README instead: the
first paragraph, the "What is and is not backed up" table, "Run it now", "Restoring" and
"Accepted risks". Drop the parts for sources the project does not back up, and match the
project's own writing style and language.

Replace `<app>`, `<bucket>`, `<region>`, `<restic image>`, `<host>`, and the install mechanism
wording (Ansible role vs. the deploy job).

---

````markdown
# Backups

<What> is backed up every night to DigitalOcean Spaces with [restic](https://restic.net).
Uptime Kuma alerts when a run fails or does not happen. This page covers how it works, the
one-time setup, restoring, and the risks we accepted.

## What is and is not backed up

| Data          | Backed up | Notes                                 |
| ------------- | --------- | ------------------------------------- |
| <each source> | Yes       | Nightly, 7 daily + 2 weekly snapshots |
| <each gap>    | **No**    | <why, or "see Accepted risks">        |

Recovery point: up to **24 hours** of data can be lost.

## How it works

```
systemd timer (02:00 Asia/Bangkok)
  -> <app>-backup.service (runs as the deploy user)
     -> /usr/local/bin/<app>-backup
        1. Postgres: pg_dump -> <app dir>/backup/postgres.dump, checked with pg_restore --list
        2. SQLite: VACUUM INTO a copy, checked with PRAGMA integrity_check
        3. restic backup (container) -> s3:https://<region>.digitaloceanspaces.com/<bucket>/<app>
        4. restic forget --group-by host,tags --keep-daily 7 --keep-weekly 2
           Sundays: --prune, then restic check --read-data-subset=10%
        5. push up/down to Uptime Kuma
        The dumps are always deleted at the end.
```

- **restic runs as a pinned container** (`<restic image>`). Nothing is installed on the host. A
  named volume, `<app>-restic-cache`, keeps restic's cache between runs.
- **The Postgres dump is uncompressed custom format** (`--format=custom --compress=0`).
  Compressed dumps differ byte for byte every night, so restic could not deduplicate them.
  restic compresses instead, and each night only stores what changed.
- **SQLite is copied with `VACUUM INTO`**, which gives a consistent copy while the app keeps
  writing. Copying the `.db` file directly can capture a half-written page.
- **Files are backed up live**, read-only, from the service's volumes. A file written during the
  run may be missing from that night's snapshot.
- **Retention is restic's**, not a bucket lifecycle rule. restic stores data in packs shared by
  many snapshots, so expiring objects by age would corrupt the repository. **Never add a
  lifecycle rule to the backup bucket.**
- `forget` is limited to `--host <host>`, so snapshots from anywhere else in the repository are
  left alone.
- If the server was off at 02:00, the timer runs the backup once at boot (`Persistent=true`).

### Files on the server

| Path                                                | What                                       | Mode                  |
| --------------------------------------------------- | ------------------------------------------ | --------------------- |
| `/usr/local/bin/<app>-backup`                       | the backup script                          | root, 0755            |
| `/etc/<app>-backup/backup.conf`                     | settings                                   | root:deploy user 0640 |
| `/etc/<app>-backup/restic.env`                      | repository, restic password, Spaces key    | root:deploy user 0640 |
| `/etc/<app>-backup/kuma.env` (deploy-job installs)  | the Kuma push URL                          | root:deploy user 0640 |
| `/etc/systemd/system/<app>-backup.{service,timer}`  | schedule and service                       | root, 0644            |
| `<app dir>/backup/`                                 | the dumps, only while a run is in progress | 0700                  |

<Ansible:> The source for all of these is `ansible/roles/backup/`. The role runs from
`<provision command>` only, so **after changing the role, run `<provision command>`**.
<Deploy job:> The source is `backup/` in this repo. The deploy job's "Install the backup timer"
step reinstalls it on every deploy, so a change ships with the next deploy.

### Alerting

The script reports to an Uptime Kuma **Push** monitor:

- Success: `status=up&msg=OK&ping=<duration ms>`.
- Failure: `status=down&msg=<app>-backup failed: <step>`, sent straight away. The message is the
  step name only, never tool output.
- No push for 26 hours (the timer broke, the server is off, or the script hung): Kuma raises the
  alarm on its own.

Kuma being unreachable never fails a backup; the script logs a warning instead.

Logs are in the journal: `journalctl -u <app>-backup.service`.

## One-time setup

1. **Bucket.** In DigitalOcean, create a Spaces bucket `<bucket>` in `<region>`. Private, no
   CDN, **no lifecycle rules**, versioning off.
2. **Key.** Create a Spaces access key scoped to `<bucket>` only, with **Read/Write/Delete**.
3. **Uptime Kuma.** Add a monitor of type **Push**, heartbeat interval **26 hours** (93600 s),
   retries 0. Copy the push URL without the `?status=...` query string.
4. **restic password.** Generate one (`openssl rand -base64 48`) and **also store it in the
   password manager**. Without it the backups cannot be read, and nobody can recover it.
5. **Secrets.** <Ansible: add `vault_backup_s3_access_key_id`, `vault_backup_s3_secret_access_key`,
   `vault_backup_restic_password` and `vault_backup_kuma_push_url` to the vault.>
   <Deploy job: add the `production` environment secrets `BACKUP_RESTIC_PASSWORD`,
   `BACKUP_S3_ACCESS_KEY_ID`, `BACKUP_S3_SECRET_ACCESS_KEY` and `BACKUP_KUMA_PUSH_URL`. The
   deploy user needs passwordless sudo for `bash <deploy path>/.backup/install.sh`.>
6. **Install.** <`<provision command>` | the next deploy>.
7. **First run.** Run it now (below) and check the Kuma monitor turns green.

## Run it now

On the server:

```bash
sudo systemctl start <app>-backup.service   # waits until the run finishes
journalctl -u <app>-backup.service -n 50 --no-pager
```

## Restoring

Run these on the server (bash or zsh). Every command starts with the same `docker run`, so
define it once:

```bash
r() { docker run --rm -i --env-file /etc/<app>-backup/restic.env --hostname <host> -v <app>-restic-cache:/root/.cache/restic "$@"; }
I=<restic image>
```

Extra docker options go before `"$I"`, restic's arguments after it. List snapshots:
`r "$I" snapshots --host <host>`. Use a snapshot id instead of `latest` below to restore an older
one.

### Postgres

1. Stop everything that writes to the database: `docker compose stop <app services>`.
2. Fetch the dump: `r "$I" dump --host <host> latest /dump/postgres.dump > /tmp/restore.dump`.
3. Restore over the live database:
   `docker compose exec -T <pg service> sh -c 'pg_restore -U "$POSTGRES_USER" -d "$POSTGRES_DB" --clean --if-exists --no-owner --exit-on-error' < /tmp/restore.dump`
4. Start the services again and delete `/tmp/restore.dump`.

### SQLite

1. Stop the app: `docker compose stop <sqlite service>`.
2. Restore the copies into a scratch directory:
   `r -v /tmp/restore:/restore "$I" restore --host <host> latest --include /dump/sqlite --target /restore`
3. Each file is named after its path with `/` as `_` (`/pb/pb_data/data.db` →
   `pb_pb_data_data.db`). Copy each over the original in the volume, and **delete the
   original's `-wal` and `-shm` files**, or SQLite replays the old WAL on top of the restore.
4. Start the app and delete `/tmp/restore`.

### Files

Stop the service, then restore in place, into its volumes (`docker compose ps -aq <service>`
gives the container id of a stopped service):
`r --volumes-from <container id> "$I" restore --host <host> latest --include <path> --target /`

## Accepted risks

- <Anything not backed up, and why.>
- **The server holds a key that can delete backups.** restic needs delete rights for `forget`
  and `prune`, so someone with root on the server can wipe the repository.
- **The restic password exists only in <the vault | GitHub secrets> and the password manager.**
  Lose all copies and the backups are unreadable.
- **Up to 24 hours of data can be lost**, and a file written during a run may be missing from
  that snapshot.
````
