# Test and live

Every Gulfotel tool has the same two stages (owner's rule, 2026-12-25). For Midyaf:

| | Test | Live |
| --- | --- | --- |
| Branch | `test` | `live` |
| Address | `test.midyaf.gulfotel.online` | `midyaf.gulfotel.online` |
| Image | `ghcr.io/dubaiincairo/gulfotel-dashboard:test` | `ghcr.io/dubaiincairo/gulfotel-dashboard:live` |
| Runs on | Mumbai server, `/opt/midyaf-test`, port 3302 | Mumbai server, Coolify, port 3000 |
| Data | An invented hotel (`deploy/test/seed.rb`) | The hotels' real data, backed up every night |
| Sign-in | A passcode at `/enter` | Gulfotel portal |
| Messages to guests | Impossible: no way out to the internet | On |

`main` holds the current code between releases; nothing on the server follows it.

## Release

1. Work on a `claude/*` branch.
2. Push it to `test`. GitHub builds the image, and the server takes it within 5 minutes of the build.
   Check it on the test address.
3. With the owner's go-ahead, push the same commit to `live` and to `main`.

If a new test build does not start, the one before it comes back by itself. Log on the server: `/var/log/midyaf-test.log`.

## Limits of the test copy

It cannot test the portal sign-in, Jaras, or real WhatsApp, e-mail and social messages, because it holds no keys and
cannot reach the internet. That is on purpose: a mistake on the test copy cannot reach a guest. Never copy real guests
or a client's keys into it.

## The passcode

It is made on the server and kept only there. SSH is closed, so read it through the AWS console: Systems Manager, region
Mumbai, Run Command, document `AWS-RunShellScript`, server `gulfotel-mumbai`, command
`grep TEST_PASSCODE /opt/midyaf-test/.env`. To change it, edit that file and run `deploy/test/setup.sh` again.

## Install the test copy (once)

1. DNS (Vercel, `gulfotel.online`): `A test.midyaf -> 13.206.55.97`.
2. Push to `test` and wait for the first image.
3. Take the server lock in `PARALLEL.md` (repository `gulfotel`), then run `deploy/test/setup.sh` on the server as root.
   Files in `deploy/test/` do not update themselves: after changing one, run `setup.sh` again.

To remove it: `docker compose down -v` in `/opt/midyaf-test`, `systemctl disable --now midyaf-test.timer`, and take its
block out of the Caddyfile.
