#!/bin/bash
# The switch. Run as root, holding the server lock, after the owner's separate yes.
#   switch.sh check     looks at everything the switch needs and changes nothing
#   switch.sh go        final backup of the old Midyaf and the previous Jaras, the portal's key, then the two addresses
#                       midyaf.gulfotel.online and jaras.gulfotel.online lead to the new Midyaf. The old programs keep running, unseen.
#   switch.sh back      the two addresses lead to the old programs again (possible until remove-old.sh)
set -uo pipefail
umask 077
DIR=${DIR:-/opt/midyaf}; HERE=$DIR/src/suite/live; CADDY=${CADDY:-/etc/caddy/Caddyfile}; NAMES="midyaf.gulfotel.online jaras.gulfotel.online"
KEEP=${KEEP:-/var/backups/midyaf-final/switch}
die() { echo "stopped, nothing changed: $*" >&2; exit 1; }
dc() { docker compose -f "$DIR/compose.yml" --env-file "$DIR/.env" "$@"; }
one() { docker ps --format '{{.Names}}' | grep -E "$1" | head -1; }
code() { curl -s -o /dev/null -w '%{http_code}' --max-time 8 -H 'Host: midyaf.gulfotel.online' -H 'X-Forwarded-Proto: https' "http://127.0.0.1:3304$1"; }
web() { curl -s -o /dev/null -w "%{$2}" --max-time 15 --resolve "$1:443:127.0.0.1" "https://$1${3:-/}"; }
put() { # file with the new blocks
  local bak=$CADDY.bak-before-midyaf-$(date -u +%Y%m%dT%H%M%SZ)
  python3 -I "$HERE/caddy-blocks.py" "$CADDY" "$1" > "$KEEP/Caddyfile.new" || return 1
  caddy validate --config "$KEEP/Caddyfile.new" --adapter caddyfile > "$KEEP/caddy.log" 2>&1 || { echo "Caddy refused it, see $KEEP/caddy.log"; return 1; }
  cp -p "$CADDY" "$bak" && cat "$KEEP/Caddyfile.new" > "$CADDY" && systemctl reload caddy || { cat "$bak" > "$CADDY"; systemctl reload caddy; return 1; }
}
OLDRAILS=$(one '^gulfotel-rails-'); OLDDB=$(one '^gulfotel-postgres-'); JARAS=$(one '^jaras-[a-z0-9]{20,}$')
old_sql() { docker exec -i "$OLDDB" psql -U postgres -d chatwoot -XtA -c "$1" < /dev/null; }

look() {
  [ "$(id -u)" = 0 ] || die "run as root"
  [ -e "$DIR/live" ] || die "the new Midyaf is not installed (setup.sh)"
  [ -n "$OLDRAILS" ] && [ -n "$OLDDB" ] && [ -n "$JARAS" ] || die "the old Midyaf or the previous Jaras does not run"
  [ "$(code /api)" = 200 ] && [ "$(code /midyaf-bot/tickets/me)" = 401 ] || die "the new Midyaf does not answer"
  [ "$(code /installation/onboarding)" = 302 ] || die "the page \"create the first administrator\" is open"
  ! grep -q '^SAFE_FETCH' "$DIR/.env" || die "SAFE_FETCH_ALLOW_PRIVATE_NETWORK is set"
  systemctl is-active -q midyaf-backup.timer || die "the daily backup is not on"
  # The old one was empty when this was prepared. Anything real in it must be looked at by a person first.
  [ "$(old_sql 'select (select count(*) from conversations)+(select count(*) from messages)+(select count(*) from contacts)')" = 0 ] || die "the old Midyaf is no longer empty"
  python3 -I "$HERE/caddy-blocks.py" "$CADDY" "$HERE/Caddyfile.snippet" > /dev/null || die "the Caddyfile is not as expected"
  python3 -I - /opt/gulfotel-tools/data <<'P' || die "the previous Jaras is no longer empty"
import os, sqlite3, sys
n = 0
for d, _, fs in os.walk(sys.argv[1]):
    for f in fs:
        if f.endswith(".sqlite"):
            c = sqlite3.connect(f"file:{os.path.join(d, f)}?mode=ro", uri=True)
            for (t,) in c.execute("select name from sqlite_master where type='table' and name in ('jaras_tickets','jaras_staff','jaras_settings')").fetchall():
                n += c.execute(f"select count(*) from {t}").fetchone()[0]
sys.exit(1 if n else 0)
P
  echo "all in order: the switch can be made"
}

go() {
  look
  [ ! -e "$KEEP/blocks.old" ] || die "the switch was made already ($KEEP)"
  mkdir -p "$KEEP"
  echo "1/3 final backup"
  docker exec "$OLDDB" pg_dump -Fc -U postgres chatwoot < /dev/null > "$KEEP/old-midyaf.dump" || die "database of the old Midyaf"
  docker exec -i "$OLDDB" pg_restore -l < "$KEEP/old-midyaf.dump" | grep "TABLE DATA public accounts" > /dev/null || die "the copy cannot be read"
  tar czf "$KEEP/settings.tgz" --ignore-failed-read -C / opt/gulfotel-dashboard etc/caddy/Caddyfile root/gulfotel-jaras-midyaf-token.txt \
    "data/coolify/services/${OLDRAILS#gulfotel-rails-}" "data/coolify/services/${JARAS#jaras-}" 2> /dev/null; [ "$(tar tzf "$KEEP/settings.tgz" | grep -cE "^(opt/gulfotel-dashboard/.env|etc/caddy/Caddyfile|data/coolify/services/.*/docker-compose.yml)$")" = 4 ] || die "settings"
  python3 -I - /opt/gulfotel-tools/data "$KEEP/tools" <<'P' || die "data of the previous Jaras"
import os, sqlite3, sys
src, out = sys.argv[1:]; n = 0
for d, _, fs in os.walk(src):
    for f in fs:
        if f.endswith(".sqlite"):
            to = os.path.join(out, os.path.relpath(d, src), f); os.makedirs(os.path.dirname(to), exist_ok=True)
            c = sqlite3.connect(to); sqlite3.connect(os.path.join(d, f)).backup(c)
            assert c.execute("pragma integrity_check").fetchone()[0] == "ok"; n += 1
sys.exit(0 if n else 1)
P
  "$HERE/backup.sh" "$KEEP/new-midyaf" || die "the new Midyaf could not be backed up"
  (cd "$KEEP" && find . -type f ! -name SHA256 ! -name '*.log' ! -name 'Caddyfile.new' -exec sha256sum {} + > SHA256)
  if [ -r /root/gulfotel-backup-bucket.env ]; then   # the same bucket and key as the nightly backup
    docker run --rm --env-file /root/gulfotel-backup-bucket.env -e AWS_DEFAULT_REGION=ap-south-1 -v "$KEEP:/b:ro" --entrypoint sh amazon/aws-cli:latest -c \
      'aws s3 sync /b "s3://$BUCKET/midyaf-final/switch" --only-show-errors' < /dev/null > "$KEEP/bucket.log" 2>&1 || die "the copy off the server failed, see $KEEP/bucket.log"
  fi
  echo "2/3 the portal's key"   # goes from one program into the other, never shown
  local read='c = InstallationConfig.find_by(name: "GULFOTEL_PORTAL_SSO_KEYS"); puts "KEY:" + [c.value.to_json].pack("m0")'
  local key; key=$(docker exec "$OLDRAILS" bundle exec rails runner "$read" < /dev/null 2> /dev/null | sed -n 's/^KEY://p'); [ -n "$key" ] || die "the key was not found"
  printf '%s' "$key" | dc exec -T rails bundle exec rails runner 'v = JSON.parse(STDIN.read.unpack1("m0"), quirks_mode: true) rescue abort("no key")
    c = InstallationConfig.find_or_initialize_by(name: "GULFOTEL_PORTAL_SSO_KEYS"); c.value = v; c.save!; GlobalConfig.clear_cache' > "$KEEP/key.log" 2>&1 || die "the key was not saved"
  [ "$(dc exec -T rails bundle exec rails runner "$read" < /dev/null 2> /dev/null | sed -n 's/^KEY://p')" = "$key" ] || die "the key is not the same"
  echo "3/3 the addresses"
  python3 -I "$HERE/caddy-blocks.py" "$CADDY" --only $NAMES > "$KEEP/blocks.old" || die "the old blocks could not be kept"
  put "$HERE/Caddyfile.snippet" || { rm -f "$KEEP/blocks.old"; die "the addresses could not be changed; the old ones are in use"; }
  for _ in $(seq 10); do
    [ "$(web midyaf.gulfotel.online http_code /midyaf-bot/tickets/me)" = 401 ] && [ "$(web midyaf.gulfotel.online http_code /api)" = 200 ] &&
      [ "$(web jaras.gulfotel.online redirect_url)" = https://my.gulfotel.online/go/midyaf ] && { echo "done: both addresses lead to the new Midyaf"; exit 0; }
    sleep 2
  done
  echo "the new addresses do not answer as they should, going back"; back
}

back() {
  [ -s "$KEEP/blocks.old" ] || die "there is no switch to take back"
  put "$KEEP/blocks.old" || { echo "the old addresses could not be put back: needs a person" >&2; exit 1; }
  mv "$KEEP" "$KEEP-taken-back-$(date -u +%Y%m%dT%H%M%SZ)"
  echo "both addresses lead to the old programs again"; exit 1
}
case "${1:-}" in check) look ;; go) go ;; back) back ;; *) echo "usage: $0 check|go|back" >&2; exit 2 ;; esac
