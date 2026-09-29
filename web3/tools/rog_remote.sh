#!/bin/bash
# runs ON rog: rog_remote.sh <only>   reads spots from ~/b3web/spots.txt (name:query)
export XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=wayland-0 DISPLAY=:0 DBUS_SESSION_BUS_ADDRESS=unix:path=/run/user/1000/bus
pkill -f "user-data-dir=/tmp/cd[p]"; sleep 1
cd ~/b3web; mkdir -p res2; rm -f res2/*
while IFS=: read n q; do
  case $n in
    *"$1"*)
      timeout 150 node cdp.mjs "http://localhost:8080/index.html?shot=1&$q&mode=bike" res2/$n shot 6 </dev/null >/dev/null 2>&1
      pkill -f "user-data-dir=/tmp/cd[p]"; sleep 1;;
  esac
done < spots.txt
ls res2
