#!/bin/zsh
# on the Mac: srs-b36-camera.sh <outdir>; caller holds /tmp/srs-mac.lock (Linux box)
OUT=$1
rm -rf $OUT; mkdir -p $OUT
cd ~/projects/srs-b36-camera
SRS_MAX_LOAD=99 SRS_MIN_IDLE=0 tools/mac_isolated_run.sh zsh -c "~/godot/Godot.app/Contents/MacOS/Godot --audio-driver Dummy --path game --rendering-driver metal --resolution 1600x900 -s res://camera/tests/check_b36_camera.gd -- --render --out=$OUT > $OUT/godot.log 2>&1; echo done" > $OUT/wrap.log 2>&1
tail -2 $OUT/wrap.log; grep -E "B36C|SCRIPT ERROR" $OUT/godot.log | grep -v PASS | tail -30; grep -c "B36C PASS" $OUT/godot.log; ls $OUT
