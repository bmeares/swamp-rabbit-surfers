#!/bin/bash
# Optional actual-engine regression: impacts plus real six-player Bounce rules.
set -euo pipefail
cd "$(dirname "$0")/.."
env -u TMUX -u TMUX_PANE tools/run_check.sh --fps check_b88_ragdoll_contacts -- --attempts=64 --variant=regression-wall
env -u TMUX -u TMUX_PANE tools/run_check.sh --fps check_b88_ragdoll_contacts -- --attempts=64 --variant=regression-floor --floor-dives --no-toy
env -u TMUX -u TMUX_PANE tools/run_check.sh --fps check_b88_ragdoll_contacts -- --attempts=64 --variant=regression-falls --falls
env -u TMUX -u TMUX_PANE tools/run_check.sh --fps check_b88_ragdoll_bounce -- --seconds=90 --variant=regression-bounce-split
env -u TMUX -u TMUX_PANE tools/run_check.sh --fps check_b88_ragdoll_bounce -- --seconds=90 --camera=shared --variant=regression-bounce-shared
