# Ski Together server

Lets a group see each other. It keeps the newest position of each member in memory and
forgets it when the group ends. It never receives tracks.

## Set up

You need a Linux server with systemd, a domain pointing to it, and preferably
[Caddy](https://caddyserver.com) for HTTPS.

```sh
curl -fsSLO https://github.com/johannwzk/ski-together/releases/latest/download/setup.sh
sudo bash setup.sh ski.example.org
```

At the end it prints the code you need to create groups. Add `--open` if anyone may create
groups. Run the same two commands again to update; settings and groups stay.
`sudo bash setup.sh --uninstall` removes everything.

## Friends without the app

An invite link opens the app on Android. On an iPhone or a computer the same link follows the
group in the browser: a map with everybody on it, the meeting point and the route. Whoever wants
to can share their own location there, as long as the page is open and the phone is not locked.

## Settings

In `/etc/ski-together.env`; run `systemctl restart ski-together` after a change.

| Name | Default | Meaning |
|---|---|---|
| `SKI_NAME` | Ski Together | Name shown in the app |
| `SKI_PUBLIC_URL` | from the request | Address used in invite links |
| `SKI_CREATE_CODE` | empty | Code for creating groups; empty means open to all |
| `SKI_PORT`, `SKI_BIND` | 8770, 127.0.0.1 | Where it listens |
| `SKI_DATA_DIR` | `data` | Groups and learned lift times |
| `SKI_MAX_GROUPS`, `SKI_MAX_MEMBERS` | 500, 40 | Limits |
| `SKI_APP_URL` | APK of the latest release | Download link on the invite page |
| `SKI_APP_CERTIFICATE` | that of the official app | SHA-256 of your signing certificate, if you publish your own build of the app |
| `SKI_APPLE_TEAM` | empty | Team ID of the Apple developer account that signs the iPhone app; without it invite links open in the browser there, see [docs/IOS.md](../docs/IOS.md) |

## Behind another web server

Forward everything for the domain to the port above, allow WebSockets, and set
`X-Forwarded-For` and `X-Forwarded-Proto`.

## Open to everybody

With an empty `SKI_CREATE_CODE` strangers can create groups too, but only see groups they have an
invite for. So that nobody can use up the server, these limits count per address (with IPv6 per
/64 network):

- 10 new groups at once, then one per hour. Not with a code.
- 20 tries at once with invite codes, then one every ten seconds.
- 200 requests at once, then five per second; each has one minute to finish.
- 100 live connections, 500 in all, 3 per member. Each takes about 250 KB.

What it stores: groups, names, meeting points and routes in `groups.json` until the group ends (at
the latest after 14 days), and how long lifts take in `lift-times.json`, without names. Positions are
only kept in memory, the newest one of each person for at most six hours. The log holds no names,
addresses or invite codes.

## Develop

`dart run bin/server.dart` starts it on port 8770, `dart test` runs the tests. The protocol is
in [docs/PROTOCOL.md](../docs/PROTOCOL.md).

The page for following in the browser is in `web/`. It is packed into the released program:

```sh
dart run tool/build_web.dart
dart compile exe build/server.dart -o ski-together-server
```

Started from `bin/server.dart`, the server works the same but does not offer that page.
[MapLibre GL JS](https://github.com/maplibre/maplibre-gl-js) (BSD licence) is fetched once with a
fixed version and checksum and served by the server itself.
