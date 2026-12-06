#!/bin/sh
set -e

DIRS="--dir=/pb/pb_data --hooksDir=/pb/pb_hooks --migrationsDir=/pb/pb_migrations --publicDir=/pb/pb_public"

if [ -n "$PB_SUPERUSER_EMAIL" ] && [ -n "$PB_SUPERUSER_PASSWORD" ]; then
  # shellcheck disable=SC2086
  pocketbase superuser upsert "$PB_SUPERUSER_EMAIL" "$PB_SUPERUSER_PASSWORD" --dir=/pb/pb_data --migrationsDir=/pb/pb_migrations
fi

# shellcheck disable=SC2086
exec pocketbase serve --http=0.0.0.0:8090 $DIRS
