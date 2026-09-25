#!/bin/sh
# Render every sound into game/assets/v2/audio/ and verify: the CC0 field recordings for the water and wind beds
# (fetch_field.sh -> import_field.py, ~1 min), the synthesized beds and effects (synth.py, ~4 min; it keeps any
# field-recorded bed and deletes retired sounds), and the music fragments (music_synth.py on the CC0 samples
# fetched by fetch_samples.sh, ~9 min). Then: godot --headless --path game --import.
cd "$(dirname "$0")/../.." || exit 1
sh tools/audio/fetch_field.sh && sh tools/audio/fetch_samples.sh && python3 tools/audio/synth.py && python3 tools/audio/music_synth.py && python3 tools/audio/check_audio.py
