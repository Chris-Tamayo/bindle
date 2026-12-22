#!/usr/bin/env bash
# Sets up the API server: PostgREST behind Caddy, and the database schema.
# Safe to run again. CDK runs it through SSM on every deploy that changes
# these files, the migrations or the settings (lib/mybinder-stack.ts), and the
# deploy fails if it does. Runs as root from the unpacked asset, whose root is
# Backend/. Its log is /var/log/mybinder-setup.log.
#
# Environment: AWS_REGION, API_DOMAIN, USER_POOL_ID, DB_SECRET_ARN,
# SERVICE_TOKEN_PARAMETER, PUBLIC_FILES_HOST
set -euo pipefail
: "${AWS_REGION:?}" "${API_DOMAIN:?}" "${USER_POOL_ID:?}" "${DB_SECRET_ARN:?}" "${SERVICE_TOKEN_PARAMETER:?}" "${PUBLIC_FILES_HOST:?}"
here=$(cd "$(dirname "$0")" && pwd)
backend=$(cd "$here/../.." && pwd)

POSTGREST=16.8
POSTGREST_SHA256=1503b44f19e306e1419360db2c3ad2cf114f4b5bab64b269b87ed1e9b7ee3d38
CADDY=2.11.9
CADDY_SHA256=5e377cff994fc9362a6fcf695c53f226cfca3a3ef85bd3a3687cf252d6310165

# 512 MB of memory: swap keeps package installs from being killed.
if [ ! -f /swapfile ]; then
  dd if=/dev/zero of=/swapfile bs=1M count=1024 status=none
  chmod 600 /swapfile
  mkswap /swapfile >/dev/null
fi
grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw 0 0' >>/etc/fstab
swapon --show=NAME --noheadings | grep -qx /swapfile || swapon /swapfile

dnf install -y -q postgresql17 jq tar xz

# Programs, pinned by checksum.
download() { # name version sha256 url
  [ "$(cat "/opt/mybinder/$1.version" 2>/dev/null)" != "$2" ] || return 0
  local dir
  dir=$(mktemp -d)
  curl -fsSL --retry 5 --max-time 180 -o "$dir/archive" "$4"
  echo "$3  $dir/archive" | sha256sum -c --quiet
  tar -xf "$dir/archive" -C "$dir" "$1"
  install -D -m 755 "$dir/$1" "/opt/mybinder/$1"
  echo "$2" >"/opt/mybinder/$1.version"
  rm -rf "$dir"
}
mkdir -p /opt/mybinder
download postgrest "$POSTGREST" "$POSTGREST_SHA256" \
  "https://github.com/PostgREST/postgrest/releases/download/v$POSTGREST/postgrest-v$POSTGREST-linux-static-aarch64.tar.xz"
download caddy "$CADDY" "$CADDY_SHA256" \
  "https://github.com/caddyserver/caddy/releases/download/v$CADDY/caddy_${CADDY}_linux_arm64.tar.gz"

for user in postgrest caddy; do
  id "$user" &>/dev/null || useradd --system --home-dir "/var/lib/$user" --create-home --shell /sbin/nologin "$user"
done

# Settings. Secrets stay on this server, readable by root only.
install -d -m 755 /etc/mybinder
printf '%s\n' "AWS_REGION=$AWS_REGION" "USER_POOL_ID=$USER_POOL_ID" "API_DOMAIN=$API_DOMAIN" "PUBLIC_FILES_HOST=$PUBLIC_FILES_HOST" >/etc/mybinder/server.env
install -m 644 "$here/postgrest.conf" "$here/Caddyfile" /etc/mybinder/
install -m 755 "$here/refresh-jwks.sh" /opt/mybinder/
curl -fsS --retry 5 --max-time 60 -o /etc/mybinder/rds-ca.pem.new https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem
mv /etc/mybinder/rds-ca.pem.new /etc/mybinder/rds-ca.pem
chmod 644 /etc/mybinder/rds-ca.pem

# The catalog jobs' token: signed with a key only this server has, for the
# service_role database role. Kept across setups; a new server makes a new one.
[ -s /etc/mybinder/service.jwk ] || (umask 077 && python3 -I "$here/service_token.py" key >/etc/mybinder/service.jwk)
python3 -I "$here/service_token.py" token /etc/mybinder/service.jwk |
  aws ssm put-parameter --region "$AWS_REGION" --name "$SERVICE_TOKEN_PARAMETER" --type SecureString --overwrite \
    --value file:///dev/stdin >/dev/null
/opt/mybinder/refresh-jwks.sh

# Database: schema first, then a new password for PostgREST's login role.
secret=$(aws secretsmanager get-secret-value --region "$AWS_REGION" --secret-id "$DB_SECRET_ARN" --query SecretString --output text)
field() { jq -r ".$1" <<<"$secret"; }
PGHOST=$(field host) PGPORT=$(field port) PGUSER=$(field username) PGPASSWORD=$(field password) PGDATABASE=$(field dbname)
export PGHOST PGPORT PGUSER PGPASSWORD PGDATABASE PGSSLMODE=verify-full PGSSLROOTCERT=/etc/mybinder/rds-ca.pem
bash "$here/migrate.sh" "$backend/postgres/platform.sql" "$backend/supabase/migrations"

API_DB_PASSWORD=$(od -An -N24 -tx1 /dev/urandom | tr -d ' \n')
export API_DB_PASSWORD
psql -X -q -v ON_ERROR_STOP=1 <<'SQL'
\getenv password API_DB_PASSWORD
alter role authenticator login password :'password';
SQL
(
  umask 077
  echo "PGRST_DB_URI=postgresql://authenticator:$API_DB_PASSWORD@$PGHOST:$PGPORT/$PGDATABASE?sslmode=verify-full&sslrootcert=/etc/mybinder/rds-ca.pem" \
    >/etc/mybinder/postgrest.env
)

# Services.
install -m 644 "$here"/systemd/* /etc/systemd/system/
systemctl daemon-reload
systemctl enable -q postgrest caddy
systemctl enable -q --now mybinder-jwks.timer mybinder-updates.timer
systemctl restart postgrest caddy

# Works end to end on this machine? (The certificate can take a minute more.)
for _ in $(seq 30); do
  if curl -fsS --max-time 5 -o /dev/null -X POST -H 'content-type: application/json' -d '{}' http://127.0.0.1:3000/rpc/list_card_sets; then
    echo "API is up"
    exit 0
  fi
  sleep 2
done
journalctl -u postgrest -n 30 --no-pager
echo "PostgREST didn't answer" >&2
exit 1
