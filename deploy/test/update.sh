#!/bin/bash
# Moves the Midyaf test copy to the newest build of the `test` branch. Run every 5 minutes by midyaf-test.timer.
# A build that does not start is not tried again; the one before it comes back. Log: /var/log/midyaf-test.log
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd /opt/midyaf-test || exit 1
IMG=ghcr.io/dubaiincairo/gulfotel-dashboard:test
CUR=gulfotel/midyaf-test:current
OLD=gulfotel/midyaf-test:previous
exec 9> /run/midyaf-test.lock; flock -n 9 || exit 0
log() { echo "[$(date -u +%FT%TZ)] $*" >> /var/log/midyaf-test.log; }
dc() { docker compose -f compose.yml --env-file .env "$@"; }
healthy() {
  for _ in $(seq 60); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H 'X-Forwarded-Proto: https' http://127.0.0.1:3302/api)" = 200 ] && return 0
    sleep 3
  done
  return 1
}
start() { dc run --rm --no-deps rails bundle exec rails db:chatwoot_prepare > last-migrate.log 2>&1 && dc up -d > /dev/null 2>&1 && healthy; }

# Take turns with the live auto-deploy: its image clean-up can delete a download that is still unpacking.
flock -n /run/gulfotel-autodeploy.lock docker pull -q --platform linux/amd64 "$IMG" > /dev/null 2>&1 || exit 0
new=$(docker image inspect -f '{{.Id}}' "$IMG") || exit 0
[ "$new" = "$(docker image inspect -f '{{.Id}}' "$CUR" 2> /dev/null)" ] && exit 0
[ "$new" = "$(cat failed 2> /dev/null)" ] && exit 0
version=$(docker image inspect -f '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$IMG" | cut -c1-7)
log "new test build $version, updating"
docker tag "$CUR" "$OLD"; docker tag "$IMG" "$CUR"
if start; then rm -f failed; log "on $version"; exit 0; fi
echo "$new" > failed
log "$version did not start (see /opt/midyaf-test/last-migrate.log), going back"
docker tag "$OLD" "$CUR"; dc up -d > /dev/null 2>&1
healthy && log "the build before it runs again" || log "the build before it does not answer either: needs a person"
exit 1
