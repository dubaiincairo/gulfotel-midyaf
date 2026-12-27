#!/bin/bash
# Moves the Midyaf test copy to the newest commit of the branch it was cloned from. Run every 5 minutes by midyaf-test.timer.
# A commit that does not start is not tried again; the one before it comes back. Log: /var/log/midyaf-test.log
#   update.sh build   only builds the images of the code that is there (setup.sh)
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd "$(dirname "$0")" || exit 1
log() { echo "[$(date -u +%FT%TZ)] $*" >> /var/log/midyaf-test.log; }
dc() { docker compose -f compose.yml --env-file .env "$@"; }
build() {   # takes turns with the live auto-deploy: its image clean-up can delete a layer that is still being made
  flock -w 300 /run/gulfotel-autodeploy.lock docker build -q -t midyaf-test/app:current src/suite > last-build.log 2>&1 &&
    docker build -q -t midyaf-test/bot:current src/suite/bot >> last-build.log 2>&1
}
[ "${1:-}" = build ] && { build; exit; }
exec 9> /run/midyaf-test.lock; flock -n 9 || exit 0
healthy() {
  for _ in $(seq 60); do
    [ "$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H 'Host: test.midyaf.gulfotel.online' -H 'X-Forwarded-Proto: https' http://127.0.0.1:3302/api)" = 200 ] && return 0
    sleep 3
  done
  return 1
}
start() { install -m 644 src/suite/test/compose.yml compose.yml && dc run --rm seed bundle exec rails db:chatwoot_prepare > last-migrate.log 2>&1 && dc up -d > last-start.log 2>&1 && dc restart caddy > /dev/null 2>&1 && healthy; }

branch=$(git -C src rev-parse --abbrev-ref HEAD) && git -C src fetch -q --depth 1 origin "$branch" 2> /dev/null || exit 0
new=$(git -C src rev-parse FETCH_HEAD); old=$(git -C src rev-parse HEAD)
[ "$new" = "$old" ] && exit 0
[ "$new" = "$(cat failed 2> /dev/null)" ] && exit 0
log "new commit ${new:0:7}, updating"
for i in app bot; do docker tag midyaf-test/$i:current midyaf-test/$i:previous; done   # without a name of its own the old image would be gone
git -C src reset -q --hard "$new"; chmod -R go+rX src/suite
if build && start; then rm -f failed; log "on ${new:0:7}"; exit 0; fi
echo "$new" > failed
log "${new:0:7} did not start (see last-*.log), going back"
git -C src reset -q --hard "$old"; chmod -R go+rX src/suite
for i in app bot; do docker tag midyaf-test/$i:previous midyaf-test/$i:current; done
install -m 644 src/suite/test/compose.yml compose.yml; dc up -d > /dev/null 2>&1; dc restart caddy > /dev/null 2>&1
healthy && log "the commit before it runs again" || log "the commit before it does not answer either: needs a person"
exit 1
