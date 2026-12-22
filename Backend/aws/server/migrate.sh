#!/usr/bin/env bash
# Brings the database up to date: platform.sql (safe to repeat), then each
# migration that hasn't run yet, in name order, each in its own transaction.
# What has run is recorded in deploy.migrations.
# Usage: PGHOST=... PGUSER=... PGPASSWORD=... PGDATABASE=... migrate.sh <platform.sql> <migrations dir>
set -euo pipefail
platform="$1"
migrations="$2"
export PGOPTIONS="-c client_min_messages=warning"
sql() { psql -X -q -v ON_ERROR_STOP=1 "$@"; }

sql -f "$platform"
sql -c "create schema if not exists deploy" \
    -c "create table if not exists deploy.migrations (name text primary key, applied_at timestamptz not null default now())"

for file in "$migrations"/*.sql; do
  name=$(basename "$file" .sql)
  [ "$(sql -At -v name="$name" <<<"select count(*) from deploy.migrations where name = :'name'")" = 0 ] || continue
  echo "migration $name"
  sql --single-transaction -v name="$name" -f "$file" -f - <<<"insert into deploy.migrations (name) values (:'name');"
done
echo "database up to date: $(sql -At -c 'select count(*) from deploy.migrations') migrations"
