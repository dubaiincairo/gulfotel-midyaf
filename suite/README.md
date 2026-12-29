# The new Midyaf

The enhanced chat (built first for one client) without that client's name, logo, people, numbers or data. It is the base
every new client starts from. The live Midyaf is installed from `live/`.

| Part | What it is |
| --- | --- |
| `app/`, `bot/`, `Caddyfile` | Made by `import.py`. **Never edit them by hand**: the next import writes them again |
| `import.py`, `edits.py` | Copy the source, swap the client's words, take out its lists. Stops if a name, number, drawn logo or unseen picture is left |
| `pictures.txt` | Pictures somebody looked at (a picture cannot be searched for a name) |
| `hotels.patch` | One program, an account for every hotel: the places in `app/` and `bot/` where the source knows one hotel only. Made by `import.py … --save` |
| `overlay/` | Midyaf's own icons and logos, and the way in from the Gulfotel portal |
| `setup/base.rb` | The clean start for a new client: company, labels, ticket fields, inside channels, the two bots |
| `setup/sample.rb` | An invented hotel. Test copy only |
| `test/` | The sealed test copy |

Take over a newer version of the source: `python3 suite/import.py <folder of the source repository>`, then look at the
change and commit it. The list of the client's words stays in the client's repository (`deploy/client-words.tsv`).

## Two ways in

1. Midyaf's own sign-in page, `/app/login`.
2. From the Gulfotel portal (`/gulfotel/sso/enter`), with a one-time ticket signed by the portal. The key both share (made from the
   portal's secret, one for the test portal and one for the live one; never printed) goes into the installation setting `GULFOTEL_PORTAL_SSO_KEYS`; without it this way is closed.

## The test copy

https://test.midyaf.gulfotel.online, on the Mumbai server in `/opt/midyaf-test`, port 3302. Set up with `test/setup.sh`; it then
follows the branch `test` (`test/update.sh`, every 5 minutes, log `/var/log/midyaf-test.log`). A commit that does not
start is not kept. It has no way out to the internet, so it cannot reach a guest.
All its settings are in one file, `/opt/midyaf-test/.env` (root only). Coolify holds it since 27 December 2026 ("Midyaf (TEST)",
file `coolify-uuid` there), so `compose.yml` belongs to Coolify: a change of `test/compose.yml` here must be made there too, and the log says
so. The containers are named `<service>-<that id>`; from `/opt/midyaf-test`, `docker compose exec rails …` finds them without the id.

People: `khalid@`, `noura@`, `omar@` (administrators), `faisal@`, `reem@`, `yousef@`, `lama@` (reception), `majed@` (finance, tickets only),
all `@test.midyaf.gulfotel.online`. One password for all, made on the server and kept only there: `SAMPLE_PASSWORD` in `/opt/midyaf-test/.env`.

Remove it: `docker compose down -v` in `/opt/midyaf-test`, `systemctl disable --now midyaf-test.timer`, and take its block out of the
Caddyfile.

## The live Midyaf

**Live since 27 December 2026.** One program for every client at https://midyaf.gulfotel.online. The old Midyaf and the previous Jaras were deleted
the same day, with the owner's yes. Final backup: `/var/backups/midyaf-final` on the server and `midyaf-final/` in the backup bucket. The one-time scripts
that made the switch and the deletion are in the history (commit `e889058`, `suite/live/switch.sh` and `remove-old.sh`).

- **Where:** `/opt/midyaf`, port 3304, held by Coolify since the same day (file `coolify-uuid`). Containers are named `<service>-<that id>`; from `/opt/midyaf`,
  `docker compose exec rails …` finds them without the id. A change of `live/compose.yml` must be made in Coolify too; the log says so.
- **Never again on this copy:** `live/setup.sh` (it refuses while `coolify-uuid` is there) and `compose.yml.before-coolify`: a second database on the same storage.
  `setup.sh` is only for a new server. Address blocks: `live/Caddyfile.snippet`.
- **Accounts:** account 1 is Gulfotel's own; every client's account is made, complete, when somebody of that company first comes in from the portal.
- **Jaras** keeps its name and address: `jaras.gulfotel.online` sends people to the portal's `/go/jaras`, which opens the tickets inside Midyaf (the portal sets the two-minute mark `midyaf_go`).
- **Updates:** `test/update.sh` serves both sides. The live one takes a commit only after the test copy has run it, and copies the database first.
- **Never on live:** `sample.rb`, `SAFE_FETCH_ALLOW_PRIVATE_NETWORK`, `GULFOTEL_COMPANY_ID` (that is for a client with a program of their own: `infra/clients` in the
  `gulfotel` repository). `GULFOTEL_PORTAL_URL` is left out: the real portal is the default.
- **E-mail** is not set, as on the old Midyaf: people come in through the portal, so nobody needs an invitation. For invitations, "forgot your password" and e-mail
  alerts add to `/opt/midyaf/.env`: `SMTP_ADDRESS`, `SMTP_PORT`, `SMTP_USERNAME`, `SMTP_PASSWORD`, `SMTP_DOMAIN`, `SMTP_AUTHENTICATION`, `SMTP_ENABLE_STARTTLS_AUTO`,
  `MAILER_SENDER_EMAIL`.
- **Speed:** the program's own files are packed once while the image is built (`pack/pack.mjs`); without it the first visit waits 14 seconds for one file.
- **Backup:** `live/backup.sh` at 02:25 (database, files, the bot's data, settings) into the folder that the nightly backup takes off the server at 02:40. One client
  cannot be restored alone: all accounts are in one database.

## One program, an account for every hotel

- A new company that comes in from the portal gets its own account, complete at once: tags, inner inboxes, its own two bots with their own
  keys, its own ticket clerk (`overlay/app/config/initializers/midyaf_base.rb`). Nothing is installed or set by hand.
- Every setting, answer, role, closing question, log line, meeting and ticket belongs to one account. Code asks `MidyafAccount.id`; when
  no hotel is known it stops with an error, it never takes "the first one". What an older copy had saved belongs to its first hotel.
- One bot program serves all: it asks the app for the list of hotels every minute (`/midyaf-inside/hotels`, signed, closed from outside) and
  keeps each hotel's files apart (`/data/a<number>/`; the first hotel keeps its old place).
- A person leaves: `POST /gulfotel/sso/leave` with a portal ticket of act `leave`. Membership, sessions, keys and open pages end; messages keep the name.
- Checks: `node --test suite/test/bot/hotels.test.ts` (also run by every import) and `suite/test/hotels-check.rb`, on a throw-away copy only.
- Text messages (`overlay/app/config/initializers/midyaf_sms.rb`, page `?sms=1`): every hotel connects its own Taqnyat, Corbit or 4jawaly account in Settings. Service
  messages (booking confirmation, arrival reminder, "WhatsApp did not arrive") are sent from here. **Advertising is only prepared, never sent**: the Saudi
  anti-spam rules do not let a program hand a campaign to the SMS company, so the hotel downloads the list and sends it on the company's website.
  Check: `suite/test/sms-check.rb` with three stand-in companies, on a throw-away copy only. 4jawaly was built from its own published package
  (`n8n-nodes-fourjawaly` on npm) because its guide was not reachable; it gives no delivery reports there, so its messages stay "sent". Ramadan dates for the allowed hours are listed until January 2032.
