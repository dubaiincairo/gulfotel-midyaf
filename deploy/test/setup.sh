#!/bin/bash
# Creates (or repairs) the Midyaf test copy on the Gulfotel server (gulfotel-mumbai): https://test.midyaf.gulfotel.online
# Run as root while holding the server lock in PARALLEL.md. Safe to run again. Never touches the live Midyaf.
# Needs first: DNS `A test.midyaf -> 13.206.55.97`, and one build of the `test` branch (image tag `test`).
#   git clone --depth 1 --branch test https://github.com/dubaiincairo/gulfotel-midyaf /opt/midyaf-test/src
#   /opt/midyaf-test/src/deploy/test/setup.sh
set -euo pipefail
umask 077
DIR=/opt/midyaf-test
HERE=$(cd "$(dirname "$0")" && pwd)
CADDY=/etc/caddy/Caddyfile
IMG=ghcr.io/dubaiincairo/gulfotel-dashboard:test
die() { echo "stopped: $*" >&2; exit 1; }
dc() { docker compose -f "$DIR/compose.yml" --env-file "$DIR/.env" "$@"; }

[ "$(id -u)" = 0 ] || die "run as root"
if [ -z "$(docker ps -q -f name=midyaf-test-door)" ] && ss -ltnH | grep -q ':3302 '; then die "port 3302 is already used"; fi
[ "$(free -m | awk '/^Mem:/{print $7}')" -ge 1800 ] || [ -n "$(docker ps -q -f name=midyaf-test-rails)" ] || die "less than 1.8 GB of memory is free"

echo "1/5 files and passwords"
mkdir -p "$DIR"
install -m 644 "$HERE"/{compose.yml,test_door.rb,test_door_controller.rb,seed.rb} "$DIR/"
install -m 755 "$HERE/update.sh" "$DIR/update.sh"
touch "$DIR/.env"; chmod 600 "$DIR/.env"
for k in SECRET_KEY_BASE POSTGRES_PASSWORD REDIS_PASSWORD TEST_PASSCODE; do
  grep -q "^$k=" "$DIR/.env" && continue
  len=32; [ "$k" = SECRET_KEY_BASE ] && len=64; [ "$k" = TEST_PASSCODE ] && len=9
  echo "$k=$(openssl rand -hex $len)" >> "$DIR/.env"
done

echo "2/5 image"
if ! docker image inspect gulfotel/midyaf-test:current > /dev/null 2>&1; then
  # Take turns with the live auto-deploy: its image clean-up can delete a download that is still unpacking.
  flock -w 300 /run/gulfotel-autodeploy.lock docker pull -q --platform linux/amd64 "$IMG" > /dev/null || die "cannot download $IMG"
  docker tag "$IMG" gulfotel/midyaf-test:current
fi

echo "3/5 database and start"
dc up -d postgres redis > /dev/null 2>&1 || die "the database did not start"
dc run --rm --no-deps rails bundle exec rails db:chatwoot_prepare > "$DIR/last-migrate.log" 2>&1 || die "database set-up failed, see $DIR/last-migrate.log"
dc up -d > /dev/null 2>&1 || die "the containers did not start"
for _ in $(seq 60); do
  [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H 'X-Forwarded-Proto: https' http://127.0.0.1:3302/api)" = 200 ] && up=1 && break
  sleep 3
done
[ "${up:-}" = 1 ] || die "the test copy does not answer on port 3302"
dc exec -T rails bundle exec rails runner - < "$DIR/seed.rb" 2> /dev/null | tail -1
# Never go online with the first-administrator page open, or with a way out to the internet.
[ "$(curl -s -o /dev/null -w '%{http_code}' -H 'X-Forwarded-Proto: https' http://127.0.0.1:3302/installation/onboarding)" = 302 ] || die "the set-up page is still open"
dc exec -T sidekiq ruby -rsocket -rtimeout -e 'begin; Timeout.timeout(6) { TCPSocket.new("1.1.1.1", 443) }; exit 1; rescue StandardError; exit 0; end' || die "the copy can reach the internet"

echo "4/5 web address"
if ! grep -q '^test\.midyaf\.gulfotel\.online {' "$CADDY"; then
  bak=$CADDY.bak-before-midyaf-test-$(date -u +%Y%m%dT%H%M%SZ)
  cp -p "$CADDY" "$bak"
  cat "$HERE/Caddyfile.snippet" >> "$CADDY"
  if ! caddy validate --config "$CADDY" --adapter caddyfile > /dev/null 2>&1; then cp -p "$bak" "$CADDY"; die "Caddy refused the new block; the old file is back"; fi
  systemctl reload caddy
fi

echo "5/5 automatic updates"
cat > /etc/systemd/system/midyaf-test.service <<U
[Unit]
Description=Midyaf test copy: move to the newest test build
[Service]
Type=oneshot
ExecStart=$DIR/update.sh
U
cat > /etc/systemd/system/midyaf-test.timer <<U
[Unit]
Description=Check for a new Midyaf test build every 5 minutes
[Timer]
OnBootSec=8min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
U
chmod 644 /etc/systemd/system/midyaf-test.{service,timer}
systemctl daemon-reload
systemctl enable --now midyaf-test.timer > /dev/null 2>&1
echo "done: https://test.midyaf.gulfotel.online"
