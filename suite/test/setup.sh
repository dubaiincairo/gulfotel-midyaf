#!/bin/bash
# Creates (or repairs) the Midyaf test copy on the Gulfotel server: https://test.midyaf.gulfotel.online
# Run as root while holding the server lock in PARALLEL.md. Safe to run again. Never touches a live chat.
#   git clone -q --depth 1 --branch <branch> https://github.com/dubaiincairo/gulfotel-midyaf /opt/midyaf-test/src
#   /opt/midyaf-test/src/suite/test/setup.sh            (LOCAL=yes: only up to the answer on port 3302, for a trial elsewhere)
set -euo pipefail
umask 077
DIR=${DIR:-/opt/midyaf-test}
SRC=$DIR/src/suite
CADDY=/etc/caddy/Caddyfile
die() { echo "stopped: $*" >&2; exit 1; }
dc() { docker compose -f "$DIR/compose.yml" --env-file "$DIR/.env" "$@"; }
code() { curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H 'Host: test.midyaf.gulfotel.online' -H 'X-Forwarded-Proto: https' "http://127.0.0.1:3302$1"; }

[ "$(id -u)" = 0 ] || die "run as root"
[ ! -e "$DIR/coolify-uuid" ] || die "Coolify holds this copy now; running this again would start a second database on the same storage"
[ -f "$SRC/test/compose.yml" ] || die "clone the repository to $DIR/src first"
if [ -z "$(docker ps -q -f name=midyaf-test-door)" ] && ss -ltnH | grep -q ':3302 '; then die "port 3302 is already used"; fi
[ "$(free -m | awk '/^Mem:/{print $7}')" -ge 1800 ] || [ -n "$(docker ps -q -f name=midyaf-test-rails)" ] || die "less than 1.8 GB of memory is free"

echo "1/5 files and passwords"
chmod 700 "$DIR"; chmod -R go+rX "$DIR/src/suite"; mkdir -p "$DIR/out"; chmod 755 "$DIR/out"
[ -d "$DIR/out/first-rules.json" ] && rmdir "$DIR/out/first-rules.json"
install -m 644 "$SRC/test/compose.yml" "$DIR/compose.yml"
install -m 755 "$SRC/test/update.sh" "$DIR/update.sh"
touch "$DIR/.env"; chmod 600 "$DIR/.env"
for k in SECRET_KEY_BASE POSTGRES_PASSWORD REDIS_PASSWORD; do
  grep -q "^$k=" "$DIR/.env" || echo "$k=$(openssl rand -hex 32)" >> "$DIR/.env"
done
grep -q '^SAMPLE_PASSWORD=' "$DIR/.env" || echo "SAMPLE_PASSWORD=Midyaf-$(openssl rand -hex 6)!" >> "$DIR/.env"   # of every invented person

echo "2/5 images"
"$DIR/update.sh" build || die "the images were not built"

echo "3/5 database, clean base, invented hotel, start"
dc up -d postgres redis > "$DIR/last-start.log" 2>&1 || die "the database did not start, see $DIR/last-start.log"
if ! grep -q '^FIRST_RULES_FILE=' "$DIR/.env" "$DIR/out/bot.env" 2> /dev/null; then
  dc run --rm seed bundle exec rails db:chatwoot_prepare > "$DIR/last-migrate.log" 2>&1 || die "database set-up failed, see $DIR/last-migrate.log"
  for part in base sample; do
    dc run --rm seed bundle exec rails runner "/setup/$part.rb" > "$DIR/last-$part.log" 2>&1 || die "$part.rb failed, see $DIR/last-$part.log"
  done
  chmod 600 "$DIR/out/bot.env"; chmod 644 "$DIR/out/first-rules.json"
fi
"$DIR/update.sh" settings
dc up -d > "$DIR/last-start.log" 2>&1 || die "the containers did not start, see $DIR/last-start.log"
for _ in $(seq 60); do [ "$(code /api)" = 200 ] && [ "$(code /midyaf-bot/tickets/me)" = 401 ] && up=1 && break; sleep 2; done
[ "${up:-}" = 1 ] || die "the test copy does not answer on port 3302"
# Never go online with the first-administrator page open, or with a way out to the internet.
[ "$(code /installation/onboarding)" = 302 ] || die "the set-up page is still open"
for s in sidekiq rails; do
  dc exec -T $s ruby -rsocket -rtimeout -e 'begin; Timeout.timeout(6) { TCPSocket.new("1.1.1.1", 443) }; exit 1; rescue StandardError; exit 0; end' || die "$s can reach the internet"
done
dc exec -T bot node -e 'const s=require("net").connect(443,"1.1.1.1",()=>process.exit(1));s.on("error",()=>process.exit(0));setTimeout(()=>process.exit(0),5000)' || die "the bot can reach the internet"
[ "${LOCAL:-}" = yes ] && { echo "done: port 3302 answers"; exit 0; }

echo "4/5 web address"
if ! grep -q '^test\.midyaf\.gulfotel\.online {' "$CADDY"; then
  bak=$CADDY.bak-before-midyaf-test-$(date -u +%Y%m%dT%H%M%SZ)
  cp -p "$CADDY" "$bak"
  cat "$SRC/test/Caddyfile.snippet" >> "$CADDY"
  if ! caddy validate --config "$CADDY" --adapter caddyfile > /dev/null 2>&1; then cp -p "$bak" "$CADDY"; die "Caddy refused the new block; the old file is back"; fi
  systemctl reload caddy
fi

echo "5/5 automatic updates"
cat > /etc/systemd/system/midyaf-test.service <<U
[Unit]
Description=Midyaf test copy: move to the newest commit of its branch
[Service]
Type=oneshot
ExecStart=$DIR/update.sh
U
cat > /etc/systemd/system/midyaf-test.timer <<U
[Unit]
Description=Check for a new Midyaf test commit every 5 minutes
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
