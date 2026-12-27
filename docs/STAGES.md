# Test and live

Every Gulfotel tool has the same two stages (owner's rule, 2026-12-25). For Midyaf:

| | Test | Live |
| --- | --- | --- |
| Branch | `test` | `live` |
| Address | `test.midyaf.gulfotel.online` | `midyaf.gulfotel.online` |
| Image | Built on the server from `suite/` | `ghcr.io/dubaiincairo/gulfotel-dashboard:live` |
| Runs on | Mumbai server, `/opt/midyaf-test`, port 3302 | Mumbai server, Coolify, port 3000 |
| Data | An invented hotel (`suite/setup/sample.rb`) | The hotels' real data, backed up every night |
| Sign-in | Its own sign-in page, or the Gulfotel test portal | Gulfotel portal |
| Messages to guests | Impossible: no way out to the internet | On |

`main` holds the current code between releases; nothing on the server follows it.

## Release

1. Work on a `claude/*` branch.
2. Push it to `test`. The server takes it within 5 minutes.
   Check it on the test address.
3. With the owner's go-ahead, push the same commit to `live` and to `main`.

If a new test version does not start, the one before it comes back by itself. Log on the server: `/var/log/midyaf-test.log`.

## The test copy

Since 2026-12-27 the test copy runs the new Midyaf from `suite/`, not the image above. How it is installed, who can sign in and what it
cannot do: `suite/README.md`. The live Midyaf still runs the old one until the owner decides to replace it. The new live one
is prepared (`suite/live`, see `suite/README.md`): it is built on the server from `suite/` too, on port 3304, and takes a commit of `live` only after the test copy has run it.
The job that built the old image from `live` is gone, so a push to `live` changes nothing on the old Midyaf.
