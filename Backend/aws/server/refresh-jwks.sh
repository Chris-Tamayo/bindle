#!/usr/bin/env bash
# Writes the keys PostgREST accepts tokens from: Cognito's public signing keys
# and this server's own for the catalog jobs. Runs at setup and daily;
# a failed or odd-looking download keeps the keys already there.
set -euo pipefail
source /etc/mybinder/server.env
new=$(mktemp /etc/mybinder/jwks.XXXXXX)
trap 'rm -f "$new"' EXIT
curl -fsS --retry 5 --max-time 20 \
  "https://cognito-idp.$AWS_REGION.amazonaws.com/$USER_POOL_ID/.well-known/jwks.json" |
  jq -e --slurpfile own /etc/mybinder/service.jwk 'select(.keys | length > 0) | .keys += $own' >"$new"
if ! cmp -s "$new" /etc/mybinder/jwks.json; then
  chown root:postgrest "$new"
  chmod 640 "$new"
  mv "$new" /etc/mybinder/jwks.json
  if systemctl is-active -q postgrest; then systemctl kill -s SIGUSR2 postgrest; fi # reload config
fi
