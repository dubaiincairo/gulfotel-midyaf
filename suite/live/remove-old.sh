#!/bin/bash
# Deletes the old Midyaf and the previous Jaras for good. Run as root, holding the server lock, after the owner's yes, some days after switch.sh.
#   remove-old.sh check     says what would go and what is in the way
#   remove-old.sh delete    does it. After this there is no way back except the final backup (/var/backups/midyaf-final)
# Goes: their two entries in Coolify with the containers, the three storages and images of the old Midyaf, its folder and update steps, Jaras's token.
# Stays: /opt/gulfotel-tools/data, the session secret and the sign-in keys (Daftar and Minzar use the same ones), /opt/gulfotel-brand (other sites).
set -uo pipefail
umask 077
DIR=${DIR:-/opt/midyaf}; KEEP=${KEEP:-/var/backups/midyaf-final/switch}; R=${R:-}
AUTO=$R/opt/gulfotel-autodeploy/gulfotel-autodeploy.sh; NAMES=$R/opt/gulfotel-image-names/keep.sh; NIGHT=$R/opt/gulfotel-backup/nightly.sh
TOOLS=$R/opt/gulfotel-tools/update.sh; HOSTS=$R/opt/gulfotel-coolify/visits/hosts; API=http://127.0.0.1:8000/api/v1/services
VOLUMES="gulfotel_storage_data gulfotel_redis_data gulfotel_postgres_data"
bad=0; no() { echo "in the way: $*"; bad=1; }
one() { docker ps -a --format '{{.Names}}' | grep -E "$1" | head -1; }
web() { curl -s -o /dev/null -w "%{$2}" --max-time 15 --resolve "$1:443:127.0.0.1" "https://$1${3:-/}"; }
OLD=$(one '^gulfotel-rails-'); OLD=${OLD#gulfotel-rails-}; JARAS=$(one '^jaras-[a-z0-9]{20,}$'); JARAS=${JARAS#jaras-}
others() { docker ps --format '{{.Names}} {{.ID}}' | grep -vE "${OLD:-none}|${JARAS:-none}" | sort; }

[ "$(id -u)" = 0 ] || { echo "run as root"; exit 1; }
[ -s "$KEEP/blocks.old" ] && (cd "$KEEP" && sha256sum -c --quiet SHA256) || no "the switch was not made, or its backup is not whole ($KEEP)"
[ -n "$OLD" ] && [ -n "$JARAS" ] || no "the old programs were not found"
[ "$(web midyaf.gulfotel.online http_code /midyaf-bot/tickets/me)" = 401 ] || no "midyaf.gulfotel.online does not lead to the new Midyaf"
[ "$(web jaras.gulfotel.online redirect_url)" = https://my.gulfotel.online/go/midyaf ] || no "jaras.gulfotel.online does not lead to the new tickets"
grep -q /opt/midyaf "$NIGHT" || no "the nightly backup still calls a missing old Midyaf a failure (nightly.sh)"
! grep -q 'jaras:3204' "$TOOLS" || no "the tools' update still starts the previous Jaras (its update.sh)"
! grep -qs 'gulfotel/dashboard:current' "$R/opt/gulfotel-rooms/render-room.mjs" || no "new client rooms are still made from the old image (render-room.mjs)"
for v in $VOLUMES; do
  used=$(docker ps -a --filter "volume=$v" --format '{{.Names}}' | grep -v "$OLD"); [ -z "$used" ] || no "storage $v is also used by $used"
done
users=$(docker ps -a --format '{{.Names}}' | grep -vE "${OLD:-none}|${JARAS:-none}" | xargs -r docker inspect --format '{{.Name}} {{.Config.Image}} {{range .Mounts}}{{.Source}} {{end}}' | grep -E 'gulfotel/dashboard|gulfotel-dashboard|jaras-midyaf-token' | cut -d' ' -f1)
[ -z "$users" ] || no "the old image or token is also used by $users"
echo "would go: Coolify entries $OLD (old Midyaf) and $JARAS (previous Jaras); storages $VOLUMES; images gulfotel/dashboard; /opt/gulfotel-dashboard"
[ $bad = 0 ] || exit 1
[ "${1:-}" = delete ] || { echo "nothing is in the way; nothing was deleted"; exit 0; }

mkdir -p "$KEEP/files"; others > "$KEEP/others.before"
echo "1/4 update steps"
cp -p "$AUTO" "$NAMES" "$HOSTS" "$KEEP/files/"
python3 -I - "$AUTO" "$NAMES" <<'P' || { echo "stopped: the update scripts are not as expected; nothing was deleted"; exit 1; }
import re, sys
auto, names = (open(p).read() for p in sys.argv[1:])
new, n = re.subn(r"# -+ Dashboard\n.*?(?=# Gulfotel tools \()", "", auto, flags=re.S)
keep, m = re.subn(r"(?m)^(NAMES=\".*?) ?gulfotel/dashboard:current(.*)$", r"\1\2", names)
if n != 1 or m != 1: sys.exit(1)
open(sys.argv[1], "w").write(new); open(sys.argv[2], "w").write(keep)
P
if ! bash -n "$AUTO" || ! bash -n "$NAMES"; then cat "$KEEP/files/gulfotel-autodeploy.sh" > "$AUTO"; cat "$KEEP/files/keep.sh" > "$NAMES"; echo "stopped: nothing was deleted"; exit 1; fi
sed -i -E "/ ($OLD|$JARAS)\$/d" "$HOSTS"
echo "2/4 programs"
for u in "$OLD" "$JARAS"; do
  curl -sS -m 25 -X DELETE -H @<(printf 'Authorization: Bearer %s\n' "$(cat "$R/root/coolify-api-token.txt")") "$API/$u?delete_volumes=false&delete_connected_networks=false&docker_cleanup=false&delete_configurations=true"; echo
done
for _ in $(seq 40); do [ -z "$(docker ps -aq --filter "name=$OLD")$(docker ps -aq --filter "name=$JARAS")" ] && gone=1 && break; sleep 1; done
[ "${gone:-}" = 1 ] || { echo "stopped: Coolify has not removed the containers yet; run this again later"; exit 1; }
echo "3/4 storages and images"
docker volume rm $VOLUMES > /dev/null || bad=1
docker images --format '{{.Repository}}:{{.Tag}}' | grep -E '^(gulfotel/dashboard|ghcr.io/dubaiincairo/gulfotel-dashboard):' | xargs -r docker rmi > /dev/null || bad=1
echo "4/4 files"
for f in opt/gulfotel-dashboard opt/gulfotel-dashboard-rebuild.sh root/coolify-dashboard-uuid root/gulfotel-jaras-midyaf-token.txt; do [ ! -e "$R/$f" ] || mv "$R/$f" "$KEEP/files/"; done
others > "$KEEP/others.after"; diff "$KEEP/others.before" "$KEEP/others.after" > /dev/null && echo "all other programs untouched" || { echo "other programs changed meanwhile:"; diff "$KEEP/others.before" "$KEEP/others.after"; }
[ $bad = 0 ] && echo "done: the old Midyaf and the previous Jaras are gone" || { echo "finished, but something above was not removed"; exit 1; }
