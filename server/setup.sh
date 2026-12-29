#!/bin/bash
# Installs or updates the Ski Together group server on a Linux machine with systemd.
#
#   sudo bash setup.sh ski.example.org            groups can only be created with a code
#   sudo bash setup.sh ski.example.org --open     anyone can create groups
#   sudo bash setup.sh --uninstall                removes everything, including the data
#
# With Caddy installed, the HTTPS address is set up too. Running it again updates the
# server and keeps settings, groups and the code.
set -euo pipefail

REPO=https://github.com/johannwzk/ski-together
BIN_DIR=/opt/ski-together
ENV_FILE=/etc/ski-together.env
UNIT=/etc/systemd/system/ski-together.service
SITE=/etc/caddy/ski-together.caddy
CADDYFILE=/etc/caddy/Caddyfile
PORT=${SKI_PORT:-8770}

fail() { echo "Error: $*" >&2; exit 1; }
step() { echo "- $*"; }

[ "$(id -u)" = 0 ] || fail "please run as root (sudo bash setup.sh ...)."
command -v systemctl >/dev/null || fail "this needs a Linux system with systemd."
command -v curl >/dev/null || fail "please install curl first."

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

reload_caddy() {
  caddy validate --config "$CADDYFILE" --adapter caddyfile >/dev/null 2>"$TMP/caddy.log" &&
    systemctl reload-or-restart caddy
}

if [ "${1:-}" = --uninstall ]; then
  systemctl disable --now ski-together 2>/dev/null || true
  if [ -f "$SITE" ]; then
    sed -i '\|^import /etc/caddy/ski-together.caddy$|d' "$CADDYFILE"
    rm -f "$SITE"
    reload_caddy || { cat "$TMP/caddy.log" >&2; echo "Caddy could not be reloaded."; }
  fi
  rm -rf "$BIN_DIR" "$ENV_FILE" "$UNIT" /var/lib/ski-together
  systemctl daemon-reload
  id ski-together >/dev/null 2>&1 && userdel ski-together
  echo "Ski Together is removed."
  exit 0
fi

DOMAIN=${1:-}
MODE=${2:-}
[[ $DOMAIN =~ ^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$ ]] || fail "usage: sudo bash setup.sh ski.example.org [--open]"
[ -z "$MODE" ] || [ "$MODE" = --open ] || fail "unknown option: $MODE"

case $(uname -m) in
  x86_64) ARCH=x64 ;;
  aarch64) ARCH=arm64 ;;
  *) fail "there is no ready-made server for $(uname -m)." ;;
esac

if ! systemctl is-active -q ski-together && ss -ltnH "sport = :$PORT" | grep -q .; then
  fail "port $PORT is in use. Choose another: sudo SKI_PORT=8771 bash setup.sh $DOMAIN"
fi

# --- program -----------------------------------------------------------------
FILE=ski-together-server-linux-$ARCH
if [ -n "${SKI_LOCAL_BINARY:-}" ]; then
  cp "$SKI_LOCAL_BINARY" "$TMP/$FILE"
else
  step "Downloading the server"
  curl -fsSL -o "$TMP/$FILE" "$REPO/releases/latest/download/$FILE"
  curl -fsSL -o "$TMP/SHA256SUMS" "$REPO/releases/latest/download/SHA256SUMS"
  (cd "$TMP" && grep " $FILE\$" SHA256SUMS | sha256sum -c --quiet) || fail "the download is damaged."
fi

step "Installing it with its own user and no special rights"
id ski-together >/dev/null 2>&1 ||
  useradd --system --no-create-home --home-dir /nonexistent --shell /usr/sbin/nologin ski-together
install -d -m 755 "$BIN_DIR"
install -m 755 "$TMP/$FILE" "$BIN_DIR/server.new"
mv "$BIN_DIR/server.new" "$BIN_DIR/server"

# --- settings: written once, never overwritten ---------------------------------
if [ ! -f "$ENV_FILE" ]; then
  CODE=
  [ "$MODE" = --open ] || CODE=$(tr -dc 'a-hjkmnp-z2-9' < <(head -c 4096 /dev/urandom) | head -c 10)
  (
    umask 077
    cat > "$ENV_FILE" <<EOF
# Settings of the Ski Together server. After a change: systemctl restart ski-together
SKI_NAME=Ski Together
SKI_PUBLIC_URL=https://$DOMAIN
SKI_PORT=$PORT
# Needed to create groups (joining only needs an invite). Empty: anyone may create groups.
SKI_CREATE_CODE=$CODE
EOF
  )
fi
PORT=$(sed -n 's/^SKI_PORT=//p' "$ENV_FILE")

cat > "$UNIT" <<EOF
[Unit]
Description=Ski Together group server
After=network-online.target
Wants=network-online.target

[Service]
User=ski-together
Group=ski-together
EnvironmentFile=$ENV_FILE
Environment=SKI_BIND=127.0.0.1
Environment=SKI_DATA_DIR=/var/lib/ski-together
ExecStart=$BIN_DIR/server
StateDirectory=ski-together
StateDirectoryMode=0700
UMask=0077
Restart=always
RestartSec=3
MemoryMax=300M
TasksMax=64
LimitNOFILE=65536
# Other services on this machine come first when it gets busy.
CPUWeight=50
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
ProtectKernelLogs=yes
ProtectClock=yes
ProtectHostname=yes
RestrictNamespaces=yes
RestrictSUIDSGID=yes
LockPersonality=yes
SystemCallArchitectures=native
RestrictAddressFamilies=AF_INET AF_INET6 AF_UNIX
CapabilityBoundingSet=

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable -q ski-together
systemctl restart ski-together

step "Checking that it runs"
for _ in $(seq 20); do
  curl -fs "http://127.0.0.1:$PORT/healthz" >/dev/null && break
  sleep 0.5
done
curl -fs "http://127.0.0.1:$PORT/healthz" >/dev/null ||
  fail "the server did not start. See: journalctl -u ski-together -n 30"

# --- HTTPS address through Caddy -------------------------------------------------
if command -v caddy >/dev/null && [ -f "$CADDYFILE" ]; then
  step "Adding $DOMAIN to Caddy"
  BACKUP=$CADDYFILE.before-ski-together-$(date +%Y%m%d-%H%M%S)
  cp -p "$CADDYFILE" "$BACKUP"
  OLD_SITE=
  [ -f "$SITE" ] && { cp -p "$SITE" "$TMP/site"; OLD_SITE=1; }
  cat > "$SITE" <<EOF
$DOMAIN {
	encode gzip
	header -Server
	reverse_proxy 127.0.0.1:$PORT
}
EOF
  chmod 644 "$SITE"
  grep -qx "import $SITE" "$CADDYFILE" || printf '\nimport %s\n' "$SITE" >> "$CADDYFILE"
  if reload_caddy; then
    cmp -s "$CADDYFILE" "$BACKUP" && rm "$BACKUP" || echo "  Previous Caddyfile kept as $BACKUP"
  else
    cp -p "$BACKUP" "$CADDYFILE"
    if [ -n "$OLD_SITE" ]; then cp -p "$TMP/site" "$SITE"; else rm -f "$SITE"; fi
    cat "$TMP/caddy.log" >&2
    fail "Caddy did not accept the change. Its old configuration is back in place."
  fi
else
  echo
  echo "Caddy was not found. Point your web server for https://$DOMAIN to 127.0.0.1:$PORT"
  echo "(WebSockets on, X-Forwarded-For and X-Forwarded-Proto set)."
fi

CODE=$(sed -n 's/^SKI_CREATE_CODE=//p' "$ENV_FILE")
echo
echo "Done. Type this server address in the app:  $DOMAIN"
if [ -n "$CODE" ]; then
  echo "Code for creating groups:                  $CODE"
  echo "(Friends who join only need your invite, not this code.)"
  [ "$MODE" != --open ] ||
    echo "It was installed with this code before. To let anyone create groups, empty SKI_CREATE_CODE in $ENV_FILE and run: systemctl restart ski-together"
else
  echo "Anyone who knows the address can create groups."
fi
grep -qx "SKI_PUBLIC_URL=https://$DOMAIN" "$ENV_FILE" ||
  echo "Invite links still use another address: change SKI_PUBLIC_URL in $ENV_FILE, then run: systemctl restart ski-together"
