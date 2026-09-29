#!/bin/bash
# local dev loop: char_run.sh <name> "<query>"  -> builds the stage and shoots into $S/<name>.png
S=/tmp/claude-1000/-home-bmeares-projects-swamp-rabbit-surfers/99354706-cc8d-4720-ae85-7874be7be81f/scratchpad
cd "$(dirname "$0")" && ./char_build.sh $S/stage | grep -i "error" ; python3 char_shot.py $S/stage $S/$1.png "$2"
