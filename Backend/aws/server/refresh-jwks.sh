#!/usr/bin/env bash
# Fetches Cognito's public signing keys for PostgREST. Runs at setup and daily;
# a failed or odd-looking download keeps the keys already there.
set -euo pipefail
source /etc/mybinder/server.env
new=$(mktemp /etc/mybinder/jwks.XXXXXX)
trap 'rm -f "$new"' EXIT
curl -fsS --retry 5 --max-time 20 -o "$new" \
  "https://cognito-idp.$AWS_REGION.amazonaws.com/$USER_POOL_ID/.well-known/jwks.json"
jq -e '.keys | length > 0' "$new" >/dev/null
if ! cmp -s "$new" /etc/mybinder/jwks.json; then
  chown root:postgrest "$new"
  chmod 640 "$new"
  mv "$new" /etc/mybinder/jwks.json
  if systemctl is-active -q postgrest; then systemctl kill -s SIGUSR2 postgrest; fi # reload config
fi
