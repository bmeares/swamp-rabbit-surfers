#!/bin/sh
# Render every sound (tools/audio/synth.py, ~2 min) and the music fragments (music_synth.py, ~8 min) into game/assets/v2/audio/, then verify them.
cd "$(dirname "$0")/../.." || exit 1
python3 tools/audio/synth.py && python3 tools/audio/music_synth.py && python3 tools/audio/check_audio.py
