#!/usr/bin/env bash
# Nightly backup for __APP__. Installed as /usr/local/bin/__APP__-backup and run by
# __APP__-backup.service (its timer, or `sudo systemctl start __APP__-backup.service`).
# See __DOCS_PATH__.
#
#   1. open (or initialise) the restic repository and clear stale locks
#   2. Postgres: pg_dump to a file on the host (custom format, uncompressed so restic can
#      deduplicate one night against the next; restic compresses it instead), then
#      pg_restore --list it, so a broken dump fails tonight rather than on restore day
#   3. SQLite: VACUUM INTO a consistent copy (safe while the app runs), then
#      PRAGMA integrity_check the copy
#   4. restic backup the dumps and the file paths as one snapshot, then forget by the
#      retention policy. Sundays: prune, then check a sample of the stored data
#   5. push the result to the Uptime Kuma push monitor
#
# Every source is optional; set the ones this system has in backup.conf:
#   PG_SERVICE      compose service running Postgres (dumps $POSTGRES_DB as $POSTGRES_USER)
#   SQLITE_SERVICE  compose service whose volumes hold the SQLite files
#   SQLITE_FILES    space-separated absolute paths of those files inside that service
#   FILES           space-separated service:/absolute/path entries, backed up as files
# The sh -c scripts below run inside containers and expand their own variables there.
# shellcheck disable=SC2016
set -Eeuo pipefail

CONF=${BACKUP_CONF:-/etc/__APP__-backup/backup.conf}
# shellcheck source=/dev/null
source "$CONF"
# The Kuma push URL is a secret; installs that keep it out of backup.conf put it here.
KUMA_ENV="$(dirname "$CONF")/kuma.env"
# shellcheck source=/dev/null
if [ -f "$KUMA_ENV" ]; then source "$KUMA_ENV"; fi

: "${APP:?}" "${APP_DIR:?}" "${DUMP_DIR:?}" "${RESTIC_IMAGE:?}" "${RESTIC_ENV_FILE:?}" "${RESTIC_HOST:?}"
: "${KEEP_DAILY:?}" "${KEEP_WEEKLY:?}" "${CHECK_SUBSET:?}"
PG_SERVICE=${PG_SERVICE:-}
SQLITE_SERVICE=${SQLITE_SERVICE:-}
SQLITE_FILES=${SQLITE_FILES:-}
SQLITE_IMAGE=${SQLITE_IMAGE:-}
FILES=${FILES:-}
KUMA_PUSH_URL=${KUMA_PUSH_URL:-}

PG_DUMP="$DUMP_DIR/postgres.dump"
SQLITE_DIR="$DUMP_DIR/sqlite"
STARTED=$(date +%s)
step="start"

log() { printf '%s [%s-backup] %s\n' "$(date -Is)" "$APP" "$*"; }

# Kuma is told the outcome but never blocks it: an unreachable monitor must not fail a
# good backup. The message is the failed step's name only, never tool output.
kuma() {
  local status=$1 msg=$2 ping=${3:-}
  [ -n "$KUMA_PUSH_URL" ] || return 0
  curl -fsS --max-time 30 --get "$KUMA_PUSH_URL" \
    --data-urlencode "status=$status" --data-urlencode "msg=$msg" --data-urlencode "ping=$ping" \
    >/dev/null || log "WARNING: could not reach Uptime Kuma"
}

on_error() {
  local code=$?
  # set -E runs this trap inside $(...) too; only the main shell reports.
  [ "$BASHPID" = "$$" ] || exit "$code"
  log "FAILED at step: $step (exit $code)"
  kuma down "$APP-backup failed: $step"
  exit "$code"
}
trap on_error ERR
# The dumps hold the whole database; they never outlive the run.
trap 'rm -rf -- "$PG_DUMP" "$SQLITE_DIR"' EXIT

# Container id of a running compose service; fails the step if it is not running.
cid() {
  local id
  id=$(docker compose --project-directory "$APP_DIR" ps -q "$1")
  [ -n "$id" ] || { log "Service '$1' is not running"; return 1; }
  printf '%s' "$id"
}

# restic runs in a container; the Docker CLI injects any egress proxy from the user's
# ~/.docker/config.json. The cache volume keeps restic from re-reading the index each night.
# RESTIC_MOUNTS adds the dump directory and the FILES services' volumes (read-only).
RESTIC_MOUNTS=()
restic() {
  docker run --rm -i \
    --env-file "$RESTIC_ENV_FILE" \
    --hostname "$RESTIC_HOST" \
    -v "$APP-restic-cache":/root/.cache/restic \
    "${RESTIC_MOUNTS[@]}" \
    "$RESTIC_IMAGE" "$@"
}

if [ -z "$PG_SERVICE" ] && [ -z "$SQLITE_FILES" ] && [ -z "$FILES" ]; then
  log "Nothing to back up: set PG_SERVICE, SQLITE_FILES or FILES in $CONF"
  false
fi

step="repository"
# `|| rc=$?` rather than `set +e`: the ERR trap fires on a failing command even under set +e.
rc=0
restic cat config >/dev/null 2>&1 || rc=$?
if [ "$rc" -eq 10 ]; then
  log "No repository yet, initialising"
  restic init
elif [ "$rc" -ne 0 ]; then
  log "Cannot open the repository (restic exit $rc)"
  false
fi
# Removes only locks left by a run that died; a live lock is kept.
restic unlock

mkdir -p "$DUMP_DIR"
PATHS=()

if [ -n "$PG_SERVICE" ]; then
  step="pg_dump"
  log "Dumping Postgres ($PG_SERVICE)"
  pg() { docker compose --project-directory "$APP_DIR" exec -T "$PG_SERVICE" "$@"; }
  pg sh -c 'pg_dump -U "$POSTGRES_USER" -d "$POSTGRES_DB" --format=custom --compress=0' >"$PG_DUMP"
  step="pg_restore --list"
  pg pg_restore --list <"$PG_DUMP" >/dev/null
  log "Postgres dump verified ($(du -h "$PG_DUMP" | cut -f1))"
  PATHS+=(/dump/postgres.dump)
fi

if [ -n "$SQLITE_FILES" ]; then
  : "${SQLITE_SERVICE:?SQLITE_FILES needs SQLITE_SERVICE}" "${SQLITE_IMAGE:?SQLITE_FILES needs SQLITE_IMAGE}"
  step="sqlite copy"
  app_cid=$(cid "$SQLITE_SERVICE")
  mkdir -p "$SQLITE_DIR"
  # Root so it can read the volume whatever its owner. --volumes-from is read-write on
  # purpose: reading a WAL database touches its -shm file. Only the copy is written.
  sqlite() {
    docker run --rm --user 0 --volumes-from "$app_cid" -v "$SQLITE_DIR":/dump/sqlite \
      --entrypoint sqlite3 "$SQLITE_IMAGE" "$@"
  }
  for f in $SQLITE_FILES; do
    name=${f#/}
    name=${name//\//_}
    log "Copying SQLite $f"
    sqlite "$f" "VACUUM INTO '/dump/sqlite/$name'"
    step="sqlite integrity_check"
    result=$(sqlite "/dump/sqlite/$name" 'PRAGMA integrity_check;')
    [ "$result" = ok ] || { log "integrity_check of $f: $result"; false; }
    step="sqlite copy"
  done
  log "SQLite copies verified ($(du -sh "$SQLITE_DIR" | cut -f1))"
  PATHS+=(/dump/sqlite)
fi

if [ ${#PATHS[@]} -gt 0 ]; then
  RESTIC_MOUNTS+=(-v "$DUMP_DIR":/dump:ro)
fi

if [ -n "$FILES" ]; then
  step="files"
  seen=" "
  for entry in $FILES; do
    svc=${entry%%:*}
    path=${entry#*:}
    case "$seen" in *" $svc "*) ;; *)
      RESTIC_MOUNTS+=(--volumes-from "$(cid "$svc")":ro)
      seen="$seen$svc "
      ;;
    esac
    PATHS+=("$path")
  done
fi

step="restic backup"
restic backup --host "$RESTIC_HOST" --tag nightly "${PATHS[@]}"

step="restic forget"
# Grouped by host and tag, not restic's default host+paths: adding a source later changes
# the paths, and the old path set's snapshots would then never expire.
if [ "$(date +%u)" = 7 ]; then
  log "Sunday: forget and prune"
  restic forget --host "$RESTIC_HOST" --group-by host,tags --keep-daily "$KEEP_DAILY" --keep-weekly "$KEEP_WEEKLY" --prune
  step="restic check"
  restic check --read-data-subset="$CHECK_SUBSET"
else
  restic forget --host "$RESTIC_HOST" --group-by host,tags --keep-daily "$KEEP_DAILY" --keep-weekly "$KEEP_WEEKLY"
fi

elapsed=$(($(date +%s) - STARTED))
log "OK in ${elapsed}s"
kuma up OK "$((elapsed * 1000))"
