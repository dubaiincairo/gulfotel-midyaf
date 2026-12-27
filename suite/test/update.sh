#!/bin/bash
# Moves a Midyaf to the newest commit of the branch it was cloned from: the test copy (/opt/midyaf-test, branch test) or the live one
# (/opt/midyaf, branch live; the file `live` there). Run every 5 minutes by midyaf-test.timer and midyaf.timer.
# Live only: a commit is taken when the test copy has run it, and the database is copied first (backups/, the last 10).
# A commit that does not start is not tried again; the one before it comes back. Log: /var/log/<midyaf-test or midyaf>.log
#   update.sh build      only builds the images of the code that is there (setup.sh)
#   update.sh settings   adds the bot's keys to .env, the one settings file, if they are missing (never printed)
# Once Coolify holds the copy (file coolify-uuid), compose.yml belongs to Coolify: this script leaves it alone and says in the log
# when the repository's compose.yml changed, because that change must then be made in Coolify too.
set -u
export PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
cd "$(dirname "$0")" || exit 1
if [ -e live ]; then N=midyaf SIDE=live PORT=3304 HOST=midyaf.gulfotel.online; else N=midyaf-test SIDE=test PORT=3302 HOST=test.midyaf.gulfotel.online; fi
log() { echo "[$(date -u +%FT%TZ)] $*" >> /var/log/$N.log; }
dc() { docker compose -f compose.yml --env-file .env "$@"; }
build() {   # takes turns with the live auto-deploy: its image clean-up can delete a layer that is still being made
  flock -w 300 /run/gulfotel-autodeploy.lock docker build -q -t $N/app:current src/suite > last-build.log 2>&1 &&
    docker build -q -t $N/bot:current src/suite/bot >> last-build.log 2>&1
}
settings() { ( umask 077; [ -f out/bot.env ] && grep -E "^[A-Z_]+=" out/bot.env | while IFS= read -r line; do grep -q "^${line%%=*}=" .env || printf "%s\n" "$line" >> .env; done ); return 0; }
files() { [ -e coolify-uuid ] || install -m 644 src/suite/$SIDE/compose.yml compose.yml; }
[ "${1:-}" = build ] && { build; exit; }
[ "${1:-}" = settings ] && { settings; exit; }
exec 9> /run/$N.lock; flock -n 9 || exit 0
code() { curl -s -o /dev/null -w '%{http_code}' --max-time 5 -H "Host: $HOST" -H 'X-Forwarded-Proto: https' "http://127.0.0.1:$PORT$1"; }
healthy() {   # the app answers, and so does the bot (401: it asks who you are)
  for _ in $(seq 60); do
    [ "$(code /api)" = 200 ] && [ "$(code /midyaf-bot/tickets/me)" = 401 ] && return 0
    sleep 3
  done
  return 1
}
start() { settings && files && dc run --rm --no-deps rails bundle exec rails db:chatwoot_prepare > last-migrate.log 2>&1 && dc up -d > last-start.log 2>&1 && dc restart caddy > /dev/null 2>&1 && healthy; }

branch=$(git -C src rev-parse --abbrev-ref HEAD) && git -C src fetch -q --depth 1 origin "$branch" 2> /dev/null || exit 0
new=$(git -C src rev-parse FETCH_HEAD); old=$(git -C src rev-parse HEAD)
[ "$new" = "$old" ] && exit 0
[ "$new" = "$(cat failed 2> /dev/null)" ] && exit 0
if [ $SIDE = live ]; then
  if ! grep -q " on ${new:0:7}" /var/log/midyaf-test.log; then
    [ "$new" = "$(cat waiting 2> /dev/null)" ] || log "${new:0:7} waits: the test copy has not run it"
    echo "$new" > waiting; exit 0
  fi
  b=backups/$(date -u +%Y%m%dT%H%M%SZ)-before-${new:0:7}.dump; mkdir -p backups; umask 077
  dc exec -T postgres pg_dump -Fc -U postgres chatwoot < /dev/null > "$b" && dc exec -T postgres pg_restore -l < "$b" | grep "TABLE DATA public conversations" > /dev/null || { rm -f "$b"; log "the database could not be copied: nothing changed"; exit 1; }
  umask 022; ls -1t backups/*-before-*.dump | tail -n +11 | xargs -r rm --
fi
log "new commit ${new:0:7}, updating"
for i in app bot; do docker tag $N/$i:current $N/$i:previous; done   # without a name of its own the old image would be gone
[ -e coolify-uuid ] && ! git -C src diff --quiet "$old" "$new" -- suite/$SIDE/compose.yml && log "compose.yml changed in ${new:0:7}: make the same change in Coolify"
git -C src reset -q --hard "$new"; chmod -R go+rX src/suite
if build && start; then rm -f failed; install -m 755 src/suite/test/update.sh update.sh; log "on ${new:0:7}"; exit 0; fi
echo "$new" > failed
log "${new:0:7} did not start (see last-*.log), going back"
git -C src reset -q --hard "$old"; chmod -R go+rX src/suite
for i in app bot; do docker tag $N/$i:previous $N/$i:current; done
files; dc up -d > /dev/null 2>&1; dc restart caddy > /dev/null 2>&1
healthy && log "the commit before it runs again" || log "the commit before it does not answer either: needs a person"
exit 1
