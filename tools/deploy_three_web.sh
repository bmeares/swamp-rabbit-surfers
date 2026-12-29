#!/usr/bin/env bash
# The old web3 build is retired. Public /v2/ links lead to the download page.
set -euo pipefail
printf '%s\n' 'The /v2/ build is retired. For the Three.js game at /new/, see trail/README.md and use python3 tools/deploy_hsna.py trail.' >&2
exit 1
