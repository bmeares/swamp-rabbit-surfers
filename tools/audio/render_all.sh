#!/bin/sh
# Render every sound (tools/audio/synth.py, ~2 min) and the music fragments (music_synth.py on the CC0 samples
# fetched by fetch_samples.sh, ~9 min) into game/assets/v2/audio/, then verify them.
cd "$(dirname "$0")/../.." || exit 1
sh tools/audio/fetch_samples.sh && python3 tools/audio/synth.py && python3 tools/audio/music_synth.py && python3 tools/audio/check_audio.py
