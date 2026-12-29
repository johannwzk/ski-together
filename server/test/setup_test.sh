#!/bin/bash
# Runs setup.sh for real. Only for throwaway machines such as CI runners.
set -euo pipefail
[ "${CI:-}" = true ] || { echo "Refusing to run outside CI."; exit 1; }
cd "$(dirname "$0")/.."
export SKI_LOCAL_BINARY=$1
check() { echo "== $1"; shift; "$@" || { echo "FAILED"; exit 1; }; }
trap 'c=$?; [ $c = 0 ] || { systemctl status caddy ski-together --no-pager; sudo journalctl -u caddy -n 40 --no-pager; }; exit $c' EXIT
run() { sudo SKI_LOCAL_BINARY="$SKI_LOCAL_BINARY" bash setup.sh "$@"; }

sudo apt-get install -yq caddy >/dev/null || {
  sudo apt-get update -q && sudo apt-get install -yq caddy >/dev/null
} || {
  curl -fsSL "https://caddyserver.com/api/download?os=linux&arch=amd64" -o /tmp/caddy
  sudo install /tmp/caddy /usr/bin/caddy
}
sudo mkdir -p /etc/caddy
# Some CI runners keep 127.0.0.2:443 for themselves, so Caddy only takes 127.0.0.1.
printf '{\n\tdefault_bind 127.0.0.1\n}\nother.localhost {\n\trespond "other site"\n}\n' | sudo tee /etc/caddy/Caddyfile >/dev/null
if ! systemctl cat caddy >/dev/null 2>&1; then
  printf '[Service]\nEnvironment=HOME=/root\nExecStart=/usr/bin/caddy run --config /etc/caddy/Caddyfile\nExecReload=/usr/bin/caddy reload --config /etc/caddy/Caddyfile\n' |
    sudo tee /etc/systemd/system/caddy.service >/dev/null
  sudo systemctl daemon-reload
fi
sudo systemctl restart caddy
sleep 2
systemctl is-active caddy || { sudo journalctl -u caddy -n 40 --no-pager; sudo ss -ltnp; }

site() { curl -fsk --resolve "$1:443:127.0.0.1" "https://$1$2"; }
wait_for() { for _ in $(seq 20); do site "$@" >/dev/null && return; sleep 0.5; done; return 1; }

run ski.localhost | tee /tmp/first
code=$(sed -n 's/^Code for creating groups: *//p' /tmp/first)
check "a code was made" test ${#code} = 10
check "reachable through Caddy" wait_for ski.localhost /healthz
check "the other site still works" test "$(site other.localhost /)" = "other site"
check "create code required" grep -q '"createCodeRequired":true' <(site ski.localhost /api/info)
pid=$(systemctl show -p MainPID --value ski-together)
check "runs as its own user" test "$(stat -c %U "/proc/$pid")" = ski-together
check "settings are private" test "$(sudo stat -c %a /etc/ski-together.env)" = 600

expires=$((($(date +%s) + 3600) * 1000))
body="{\"groupName\":\"T\",\"memberName\":\"A\",\"color\":1,\"expiresAt\":$expires,\"createCode\":\"$code\"}"
invite=$(curl -fsk --resolve ski.localhost:443:127.0.0.1 -d "$body" https://ski.localhost/api/groups |
  sed 's/.*"inviteCode":"\([A-Z0-9]*\)".*/\1/')
check "invite page uses the public address" grep -q 'https%3A%2F%2Fski.localhost' <(site ski.localhost "/j/$invite?get")
page=$(site ski.localhost "/j/$invite")
script=$(echo "$page" | sed -n 's/.*src="\(.*main\.js\)".*/\1/p')
check "following in the browser is built in" test "$(site ski.localhost "$script" | wc -c)" -gt 10000

run ski.localhost >/tmp/second
check "an update keeps the code" grep -q "$code" /tmp/second
check "an update keeps groups" wait_for ski.localhost "/j/$invite"
check "imported once" test "$(grep -c ski-together /etc/caddy/Caddyfile)" = 1

run ski.localhost --open >/tmp/third
check "an update does not open it by itself" grep -q "To let anyone create groups" /tmp/third
check "still needs the code" grep -q '"createCodeRequired":true' <(wait_for ski.localhost /healthz; site ski.localhost /api/info)

if run 'bad..domain{' 2>/dev/null; then echo "accepted a bad domain"; exit 1; fi

run --uninstall
run ski.localhost --open >/tmp/open
check "open to anyone" grep -q "Anyone who knows the address" /tmp/open
check "no code required" grep -q '"createCodeRequired":false' <(wait_for ski.localhost /healthz; site ski.localhost /api/info)
run --uninstall
check "uninstalled" test ! -e /opt/ski-together -a ! -e /var/lib/ski-together -a ! -e /etc/caddy/ski-together.caddy
check "the other site survived" test "$(site other.localhost /)" = "other site"
echo "All good."
