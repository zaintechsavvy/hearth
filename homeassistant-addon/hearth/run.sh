#!/bin/sh
set -eu

option() {
  node -e 'const value = require("/data/options.json")[process.argv[1]]; process.stdout.write(value == null ? "" : String(value))' "$1"
}

secret=$(option secret)
if [ -z "$secret" ]; then
  if [ ! -s /data/auth-secret ]; then
    (umask 077 && node -e 'process.stdout.write(require("node:crypto").randomBytes(32).toString("base64"))' > /data/auth-secret)
  fi
  secret=$(cat /data/auth-secret)
fi

export BETTER_AUTH_SECRET="$secret"
export TRUSTED_ORIGINS="$(option trusted_origins)"
export DISABLE_SIGNUP="$(option disable_signup)"
export DATABASE_PATH=/data/pglite
export HEARTH_TRUST_LAN=true
if [ -f /proc/net/if_inet6 ]; then export HOSTNAME=::; else export HOSTNAME=0.0.0.0; fi

url=$(option url)
[ -n "$url" ] && export BETTER_AUTH_URL="$url"
database_url=$(option database_url)
[ -n "$database_url" ] && export DATABASE_URL="$database_url"
stream_relay_url=$(option stream_relay_url)
[ -n "$stream_relay_url" ] && export STREAM_RELAY_URL="$stream_relay_url"

cd /app
exec node server.js
