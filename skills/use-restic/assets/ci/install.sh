#!/usr/bin/env bash
# Installs (or updates) the nightly __APP__ backup on this server. Idempotent: the deploy job
# runs it on every deploy. See __DOCS_PATH__.
#
#   sudo bash install.sh <app dir> <service user> < secrets
#
# <app dir> is the compose project directory; the service runs as <service user>. stdin
# carries the secrets, one KEY=value per line: RESTIC_PASSWORD, AWS_ACCESS_KEY_ID,
# AWS_SECRET_ACCESS_KEY and KUMA_PUSH_URL. They are written to root-owned files that only
# <service user> can read, never to the command line or the job log.
set -Eeuo pipefail

APP_DIR=${1:?usage: install.sh <app dir> <service user>}
SERVICE_USER=${2:?usage: install.sh <app dir> <service user>}
SRC=$(cd "$(dirname "$0")" && pwd)
ETC=/etc/__APP__-backup

[ "$(id -u)" = 0 ] || { echo "Run with sudo" >&2; exit 1; }
id "$SERVICE_USER" >/dev/null

secrets=$(cat)
for key in RESTIC_PASSWORD AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY KUMA_PUSH_URL; do
  grep -q "^$key=." <<<"$secrets" || { echo "Missing secret: $key" >&2; exit 1; }
done

# shellcheck source=/dev/null
source "$SRC/backup.conf"
: "${APP:?}" "${RESTIC_IMAGE:?}" "${RESTIC_REPOSITORY:?}" "${ON_CALENDAR:?}"
DUMP_DIR="$APP_DIR/backup"

install -d -m 0750 -o root -g "$SERVICE_USER" "$ETC"
install -d -m 0700 -o "$SERVICE_USER" -g "$SERVICE_USER" "$DUMP_DIR"

# Readable by the service user, writable only by root. umask covers the moment before chmod.
umask 027
{
  echo "# Written by install.sh. See __DOCS_PATH__."
  echo "APP_DIR=$APP_DIR"
  echo "DUMP_DIR=$DUMP_DIR"
  echo "RESTIC_ENV_FILE=$ETC/restic.env"
  grep -v -e '^ON_CALENDAR=' -e '^RESTIC_REPOSITORY=' "$SRC/backup.conf"
} >"$ETC/backup.conf"
# docker --env-file: values are taken literally, no quotes.
{
  echo "RESTIC_REPOSITORY=$RESTIC_REPOSITORY"
  grep -E '^(RESTIC_PASSWORD|AWS_ACCESS_KEY_ID|AWS_SECRET_ACCESS_KEY)=' <<<"$secrets"
  # Spaces ignores the region, but the S3 client still needs one.
  echo "AWS_DEFAULT_REGION=us-east-1"
} >"$ETC/restic.env"
# Sourced by the backup script; kept out of restic.env so the container never sees it.
grep '^KUMA_PUSH_URL=' <<<"$secrets" | sed "s/^KUMA_PUSH_URL=\(.*\)$/KUMA_PUSH_URL='\1'/" >"$ETC/kuma.env"
chown root:"$SERVICE_USER" "$ETC"/backup.conf "$ETC"/restic.env "$ETC"/kuma.env
chmod 0640 "$ETC"/backup.conf "$ETC"/restic.env "$ETC"/kuma.env
umask 022

install -m 0755 -o root -g root "$SRC/backup.sh" "/usr/local/bin/$APP-backup"

cat >"/etc/systemd/system/$APP-backup.service" <<UNIT
# Written by install.sh. See __DOCS_PATH__.
[Unit]
Description=Back up $APP (__DOCS_PATH__)
Wants=network-online.target docker.service
After=network-online.target docker.service

[Service]
Type=oneshot
User=$SERVICE_USER
WorkingDirectory=$APP_DIR
ExecStart=/usr/local/bin/$APP-backup
TimeoutStartSec=3h
Nice=10
IOSchedulingClass=best-effort
IOSchedulingPriority=7
UNIT

cat >"/etc/systemd/system/$APP-backup.timer" <<UNIT
# Written by install.sh. See __DOCS_PATH__.
[Unit]
Description=Nightly $APP backup (__DOCS_PATH__)

[Timer]
OnCalendar=$ON_CALENDAR
# Run once on boot if the server was off at the scheduled time.
Persistent=true

[Install]
WantedBy=timers.target
UNIT

# Pulled here so the first night's run does not depend on the registry being reachable.
# As the service user, so the pull uses the same Docker config the backup will.
sudo -u "$SERVICE_USER" docker pull -q "$RESTIC_IMAGE" >/dev/null
if [ -n "${SQLITE_FILES:-}" ]; then sudo -u "$SERVICE_USER" docker pull -q "$SQLITE_IMAGE" >/dev/null; fi

systemctl daemon-reload
systemctl enable --now "$APP-backup.timer" >/dev/null
echo "Backup installed: $(systemctl list-timers "$APP-backup.timer" --no-legend | awk '{print $1, $2, $3}') next run"
