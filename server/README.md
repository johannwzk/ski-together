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

## Behind another web server

Forward everything for the domain to the port above, allow WebSockets, and set
`X-Forwarded-For` and `X-Forwarded-Proto`.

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
