#!/usr/bin/env bash
# Install/update the production co-op relay on hsna. See deploy/README.md.
set -euo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
ssh bmeares@hsna 'sudo install -d -m 755 -o bmeares -g bmeares /srv/swamp-rabbit-surfers/relay && test -x /srv/swamp-rabbit-surfers/relay/venv/bin/python || python3 -m venv /srv/swamp-rabbit-surfers/relay/venv'
ssh bmeares@hsna '/srv/swamp-rabbit-surfers/relay/venv/bin/pip install websockets==15.0.1'
scp "$ROOT/server/relay/relay.py" bmeares@hsna:/srv/swamp-rabbit-surfers/relay/relay.py
scp "$ROOT/deploy/srs-relay.service" bmeares@hsna:/tmp/srs-relay.service
ssh bmeares@hsna 'sudo install -m 644 /tmp/srs-relay.service /etc/systemd/system/srs-relay.service && sudo systemctl daemon-reload && sudo systemctl enable srs-relay && sudo systemctl restart srs-relay'
curl --retry 5 --retry-connrefused --retry-delay 1 -fsS https://swamprabbitsurfers.com/relay/health
