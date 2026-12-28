#!/bin/bash
# Thirty seconds from each original game recording, starting on a phrase change.
set -euo pipefail
cd "$(dirname "$0")"
source_dir=../../../game/assets/v2/audio/music_b40
excerpt(){
    ffmpeg -nostdin -v error -y -ss "$2" -i "$source_dir/$1.ogg" -t 30 -map_metadata -1 \
        -af "volume=$3,afade=t=in:d=0.1,afade=t=out:st=28:d=2" -codec:a libmp3lame -b:a 128k "$1.mp3"
}
excerpt five_flowers 14.88 1dB
excerpt river_windows 26.54 4dB
