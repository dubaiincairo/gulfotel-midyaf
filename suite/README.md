# The new Midyaf

The enhanced chat (built first for one client) without that client's name, logo, people, numbers or data. It is the base
every new client starts from. The live Midyaf is still built from the `Dockerfile` in the root; nothing here changes it.

| Part | What it is |
| --- | --- |
| `app/`, `bot/`, `Caddyfile` | Made by `import.py`. **Never edit them by hand**: the next import writes them again |
| `import.py`, `edits.py` | Copy the source, swap the client's words, take out its lists. Stops if a name, number, drawn logo or unseen picture is left |
| `pictures.txt` | Pictures somebody looked at (a picture cannot be searched for a name) |
| `overlay/` | Midyaf's own icons and logos, and the way in from the Gulfotel portal |
| `setup/base.rb` | The clean start for a new client: company, labels, ticket fields, inside channels, the two bots |
| `setup/sample.rb` | An invented hotel. Test copy only |
| `test/` | The sealed test copy |

Take over a newer version of the source: `python3 suite/import.py <folder of the source repository>`, then look at the
change and commit it. The list of the client's words stays in the client's repository (`deploy/client-words.tsv`).

## Two ways in

1. Midyaf's own sign-in page, `/app/login`.
2. From the Gulfotel portal (`/gulfotel/sso/enter`), with a one-time ticket signed by the portal. The portal's public key goes into
   the installation setting `GULFOTEL_PORTAL_SSO_KEYS`; without it this way is closed.

## The test copy

https://test.midyaf.gulfotel.online, on the Mumbai server in `/opt/midyaf-test`, port 3302. Set up with `test/setup.sh`; it then
follows the branch it was cloned from (`test/update.sh`, every 5 minutes, log `/var/log/midyaf-test.log`). A commit that does not
start is not kept. It has no way out to the internet, so it cannot reach a guest.
All its settings are in one file, `/opt/midyaf-test/.env` (root only). Coolify holds it since 27 December 2026 ("Midyaf (TEST)",
file `coolify-uuid` there), so `compose.yml` belongs to Coolify: a change of `test/compose.yml` here must be made there too, and the log says
so. The containers are named `<service>-<that id>`; from `/opt/midyaf-test`, `docker compose exec rails …` finds them without the id.

People: `khalid@`, `noura@`, `omar@` (administrators), `faisal@`, `reem@`, `yousef@`, `lama@` (reception), `majed@` (finance, tickets only),
all `@test.midyaf.gulfotel.online`. One password for all, made on the server and kept only there: `SAMPLE_PASSWORD` in `/opt/midyaf-test/.env`.

Remove it: `docker compose down -v` in `/opt/midyaf-test`, `systemctl disable --now midyaf-test.timer`, and take its block out of the
Caddyfile.

## A live copy for a client

Use the public address in `MIDYAF_BOT_URL` and do **not** set `SAFE_FETCH_ALLOW_PRIVATE_NETWORK`; run `base.rb` only, never `sample.rb`.
The bot, its rules and the company's look belong to the whole installation, so each client needs its own copy.
