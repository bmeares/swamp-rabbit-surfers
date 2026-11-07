#!/usr/bin/env bash
# The Three.js edition is retired; public /v2/ links lead to Godot /play/.
set -euo pipefail
printf '%s\n' 'The Three.js edition is retired. Build with game/web/export_web.sh and publish with tools/deploy_godot_web.sh.' >&2
exit 1
