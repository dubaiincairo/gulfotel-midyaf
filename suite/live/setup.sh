#!/bin/bash
# Installs the live Midyaf on a new server: own folder, passwords, database and port 3304. Nobody sees it before its address block is in the Caddyfile.
# Run as root while holding the server lock in PARALLEL.md. Safe to run again.
#   git clone -q --depth 1 --branch live https://github.com/dubaiincairo/gulfotel-midyaf /opt/midyaf/src
#   /opt/midyaf/src/suite/live/setup.sh            (TRIAL=yes DIR=…: a throw-away copy elsewhere)
set -euo pipefail
umask 077
DIR=${DIR:-/opt/midyaf}
SRC=$DIR/src/suite
die() { echo "stopped: $*" >&2; exit 1; }
dc() { docker compose -f "$DIR/compose.yml" --env-file "$DIR/.env" "$@"; }
code() { curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H 'Host: midyaf.gulfotel.online' -H 'X-Forwarded-Proto: https' "http://127.0.0.1:3304$1"; }

[ "$(id -u)" = 0 ] || die "run as root"
[ ! -e "$DIR/coolify-uuid" ] || die "Coolify holds this copy now; running this again would start a second database on the same storage"
[ -f "$SRC/live/compose.yml" ] || die "clone the repository to $DIR/src first"
if [ -z "$(docker ps -q -f name=midyaf-door)" ] && ss -ltnH 2> /dev/null | grep -q ':3304 '; then die "port 3304 is already used"; fi
[ "$(free -m | awk '/^Mem:/{print $7}')" -ge 1800 ] || [ -n "$(docker ps -q -f name=midyaf-rails)" ] || die "less than 1.8 GB of memory is free"

echo "1/4 files and passwords"
chmod 700 "$DIR"; chmod -R go+rX "$SRC"; mkdir -p "$DIR/out"; chmod 755 "$DIR/out"; touch "$DIR/live"
install -m 644 "$SRC/live/compose.yml" "$DIR/compose.yml"
install -m 755 "$SRC/test/update.sh" "$DIR/update.sh"
touch "$DIR/.env"; chmod 600 "$DIR/.env"
for k in SECRET_KEY_BASE POSTGRES_PASSWORD REDIS_PASSWORD; do
  grep -q "^$k=" "$DIR/.env" || echo "$k=$(openssl rand -hex 32)" >> "$DIR/.env"
done
# A trial has no public address, so there the app may call its bot inside.
[ "${TRIAL:-}" != yes ] || grep -q '^SAFE_FETCH' "$DIR/.env" || echo 'SAFE_FETCH_ALLOW_PRIVATE_NETWORK=true' >> "$DIR/.env"
[ "${TRIAL:-}" = yes ] || ! grep -q '^SAFE_FETCH' "$DIR/.env" || die "SAFE_FETCH_ALLOW_PRIVATE_NETWORK must never be set on the live Midyaf"

echo "2/4 images"
"$DIR/update.sh" build || die "the images were not built"

echo "3/4 database, clean base, start"
dc up -d postgres redis > "$DIR/last-start.log" 2>&1 || die "the database did not start, see $DIR/last-start.log"
if ! grep -q '^CHATWOOT_BOT_TOKEN=' "$DIR/.env"; then
  dc run --rm seed bundle exec rails db:chatwoot_prepare > "$DIR/last-migrate.log" 2>&1 || die "database set-up failed, see $DIR/last-migrate.log"
  dc run --rm seed bundle exec rails runner /setup/base.rb > "$DIR/last-base.log" 2>&1 || die "base.rb failed, see $DIR/last-base.log"
  chmod 600 "$DIR/out/bot.env"
fi
"$DIR/update.sh" settings
dc up -d > "$DIR/last-start.log" 2>&1 || die "the containers did not start, see $DIR/last-start.log"
for _ in $(seq 60); do [ "$(code /api)" = 200 ] && [ "$(code /midyaf-bot/tickets/me)" = 401 ] && up=1 && break; sleep 2; done
[ "${up:-}" = 1 ] || die "the new Midyaf does not answer on port 3304"
[ "$(code /installation/onboarding)" = 302 ] || die "the page \"create the first administrator\" is still open"
[ "$(code /midyaf-inside/hotels)" = 404 ] || die "the inside address answers from outside"
[ "${TRIAL:-}" = yes ] && { echo "done: port 3304 answers"; exit 0; }

echo "4/4 daily backup and automatic updates"
unit() { # name, what, when, command
  printf '[Unit]\nDescription=%s\n[Service]\nType=oneshot\nExecStart=%s\n' "$2" "$4" > "/etc/systemd/system/$1.service"
  printf '[Unit]\nDescription=%s\n[Timer]\n%s\n[Install]\nWantedBy=timers.target\n' "$2" "$3" > "/etc/systemd/system/$1.timer"
  chmod 644 "/etc/systemd/system/$1.service" "/etc/systemd/system/$1.timer"
}
unit midyaf "Midyaf: move to the newest commit of the branch live" $'OnBootSec=9min\nOnUnitActiveSec=5min' "$DIR/update.sh"
unit midyaf-backup "Midyaf: daily backup, 15 minutes before the nightly copy that takes it off the server" $'OnCalendar=*-*-* 23:25:00 UTC\nPersistent=true' "$DIR/src/suite/live/backup.sh"
systemctl daemon-reload
systemctl enable --now midyaf.timer midyaf-backup.timer > /dev/null 2>&1
echo "done: the new Midyaf runs on port 3304. It is online once live/Caddyfile.snippet is in the Caddyfile."
