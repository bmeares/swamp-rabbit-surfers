#!/usr/bin/env bash
# Run on the host with USB access. Installs without clearing the player's saved data.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ADB="${ADB:-$HOME/Android/Sdk/platform-tools/adb}"
APK="${SRS_PHONE_APK:-$ROOT/build/b10-release/android/swamp_rabbit_surfers_b10.apk}"
OUT="$ROOT/build/b9-qa/phone-$(date -u +%Y%m%dT%H%M%SZ)"
PKG=com.swamprabbitanalytics.surfers
mkdir -p "$OUT"
"$ADB" -d get-state
"$ADB" -d install -r "$APK" | tee "$OUT/install.log"
"$ADB" -d shell getprop ro.product.model > "$OUT/model.txt"
"$ADB" -d shell am force-stop "$PKG"
"$ADB" -d shell am start -W -n "$PKG/com.godot.game.GodotAppLauncher" | tee "$OUT/launch.log"
sleep 3
PHONE_PID=$("$ADB" -d shell pidof "$PKG" | tr -d '\r')
"$ADB" -d logcat --pid="$PHONE_PID" -v threadtime > "$OUT/gameplay.log" &
CAPTURE_PID=$!
trap 'kill "$CAPTURE_PID" 2>/dev/null || true' EXIT
printf '%s\n' 'On the phone: enable Settings > Frame rate, test Basic at Main Street and Unity Park, start a Free Play minigame and fast travel out, then test Ultra and the nature audio.'
read -r -p 'Press Enter after those checks (keeps recording meanwhile). ' _
kill "$CAPTURE_PID" 2>/dev/null || true
wait "$CAPTURE_PID" 2>/dev/null || true
"$ADB" -d shell dumpsys meminfo "$PKG" > "$OUT/memory.txt"
"$ADB" -d shell dumpsys gfxinfo "$PKG" > "$OUT/android-ui-frames.txt"
# Android UI frame statistics are context; they do not establish the Godot Vulkan frame rate.
if "$ADB" -d shell dumpsys activity activities | rg -q '(mResumedActivity|topResumedActivity).*com.swamprabbitanalytics.surfers'; then
 "$ADB" -d exec-out screencap -p > "$OUT/gameplay.png"
fi
"$ADB" -d shell am force-stop "$PKG"
"$ADB" -d shell am start -W -n "$PKG/com.godot.game.GodotAppLauncher" > "$OUT/restart.log"
sleep 3
PHONE_PID=$("$ADB" -d shell pidof "$PKG" | tr -d '\r')
"$ADB" -d logcat --pid="$PHONE_PID" -v threadtime > "$OUT/restart-game.log" &
CAPTURE_PID=$!
printf '%s\n' 'Open Settings and check that Ultra is still selected after restart.'
read -r -p 'Press Enter after checking persistence. ' _
kill "$CAPTURE_PID" 2>/dev/null || true
wait "$CAPTURE_PID" 2>/dev/null || true
trap - EXIT
printf 'Phone evidence saved to %s\n' "$OUT"
