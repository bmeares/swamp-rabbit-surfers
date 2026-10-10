#!/usr/bin/env bash
# b48: install / update the online co-op relay (docs/CHECKPOINT-b48-online.md).
#  1. relay.py -> ~/.local/lib/srs-relay/, systemd --user unit srs-relay (linger is on for bmeares), restart it.
#  2. nginx: game/web/nginx-relay.conf -> /etc/nginx/greenville.relay.conf, included from greenville.locations.conf
#     (inside bmeares.com's HTTPS server), nginx -t, reload. Needs sudo; skip with --no-nginx.
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
python3 -c "import websockets" || { echo "pip install --user websockets"; exit 1; }
install -d ~/.local/lib/srs-relay ~/.config/systemd/user
install -m 644 "$ROOT/server/relay/relay.py" ~/.local/lib/srs-relay/relay.py
install -m 644 "$ROOT/server/relay/srs-relay.service" ~/.config/systemd/user/srs-relay.service
systemctl --user daemon-reload
systemctl --user enable srs-relay.service
systemctl --user restart srs-relay.service
sleep 1
curl -fsS http://127.0.0.1:8770/health
[ "${1:-}" = "--no-nginx" ] && exit 0
sudo -n install -m 644 "$ROOT/game/web/nginx-relay.conf" /etc/nginx/greenville.relay.conf
if ! sudo -n grep -q '^include /etc/nginx/greenville.relay.conf;' /etc/nginx/greenville.locations.conf; then
 sudo -n cp -a /etc/nginx/greenville.locations.conf /etc/nginx/greenville.locations.conf.before-relay
 printf '\ninclude /etc/nginx/greenville.relay.conf;\n' | sudo -n tee -a /etc/nginx/greenville.locations.conf >/dev/null
fi
sudo -n nginx -t
sudo -n systemctl reload nginx
sleep 1
curl -fsS https://bmeares.com/greenville/relay/health
