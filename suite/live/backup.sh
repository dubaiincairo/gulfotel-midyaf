#!/bin/bash
# Daily backup of the live Midyaf: database, uploaded files, the bot's rules and tickets, settings. Run by midyaf-backup.timer at 02:25 Riyadh time,
# into the folder of the day (/var/backups/gulfotel/<day>/midyaf-new); the nightly backup at 02:40 copies that folder off the server and
# removes old days. Log: /var/log/gulfotel-backup.log       backup.sh <folder>: somewhere else (before the switch, or a trial)
set -uo pipefail
umask 077
DIR=${DIR:-/opt/midyaf}
D=${1:-/var/backups/gulfotel/$(date -u +%F)/midyaf-new}
LOG=${LOG:-/var/log/gulfotel-backup.log}
say() { echo "[$(date -u +%FT%TZ)] backup: midyaf-new $*" | tee -a "$LOG"; }
no() { say "FAILED: $*"; exit 1; }
dc() { docker compose -f "$DIR/compose.yml" --env-file "$DIR/.env" "$@"; }
renice -n 15 $$ > /dev/null 2>&1
mkdir -p "$D" || no "no folder"
dc exec -T postgres pg_dump -Fc -U postgres chatwoot < /dev/null > "$D/chat.dump" || no "database"
dc exec -T postgres pg_restore -l < "$D/chat.dump" > "$D/chat.list" && grep -q "TABLE DATA public conversations" "$D/chat.list" || no "the copy of the database cannot be read"
dc exec -T rails tar czf - -C /app storage < /dev/null > "$D/storage.tar.gz" || no "files"
dc exec -T bot tar czf - -C / data < /dev/null > "$D/bot.tar.gz" || no "bot"
gzip -t "$D/storage.tar.gz" "$D/bot.tar.gz" || no "a packed file cannot be read"
cp "$DIR/.env" "$D/env" || no "settings"
say "OK ($(du -sh "$D" | cut -f1))"
