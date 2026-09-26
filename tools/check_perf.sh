#!/bin/bash
# Frame-time gate (DESIGN.md "Art direction": a smooth 60 fps on the M1 Mac Mini reference box). Needs a GPU: run it
# ON the Mac from the repo root (this Linux box has none; the headless suite has check_world's frame proxy instead):
#   bash tools/check_perf.sh                  # the Mobile renderer on High (the gate) and Forward+ on Ultra (reported), every pose, 3D at 1080p
#   RENDERERS=forward_plus bash tools/check_perf.sh
#   GODOT=/path/to/Godot MIN_FPS=60 OUT=build/perf bash tools/check_perf.sh
# For each renderer it runs render_stills.gd (--quality=High, the stills and <out>/<renderer>/frametimes.json) under the
# shared render-box lock (/tmp/srs-mac.lock: only one Godot fits in the Mac's 8 GB), then fails when any pose measured
# under MIN_FPS. Launch-to-title is printed against its targets (8 s Forward+, 12 s Mobile) as a warning.
# Manual gate: README "Checks" (not part of tools/check_all.sh).
cd "$(dirname "$0")/.." || exit 1
GODOT=${GODOT:-$HOME/godot/Godot.app/Contents/MacOS/Godot}
MIN_FPS=${MIN_FPS:-60}
OUT=${OUT:-$PWD/build/perf}
RENDERERS=${RENDERERS:-"forward_plus mobile"}
LOCK=/tmp/srs-mac.lock
if ! mkdir "$LOCK" 2>/dev/null; then
	echo "check_perf: $LOCK is held (another render on this box); try again when it is released"
	exit 3
fi
trap 'rmdir "$LOCK" 2>/dev/null' EXIT
(cd game && "$GODOT" --headless --path . --import > /dev/null 2>&1)
rc=0
for r in $RENDERERS; do
	mkdir -p "$OUT/$r"
	# world-content round: High runs the Mobile renderer (the 60 fps gate); Ultra runs Forward+ (reported, not gated)
	extra=(--rendering-method forward_plus); q=Ultra
	[ "$r" = mobile ] && extra=(--rendering-method mobile) && q=High
	echo "== $r: rendering (a few minutes) ..."
	(cd game && "$GODOT" --audio-driver Dummy --path . --rendering-driver metal "${extra[@]}" --fullscreen \
		-s ../tools/render_stills.gd -- --out="$OUT/$r" --quality=$q --target-height=1080 --ultra-any-ram) > "$OUT/$r/run.log" 2>&1
	python3 - "$OUT/$r/frametimes.json" "$MIN_FPS" "$r" <<'EOF' || { [ "$r" = mobile ] && rc=1; }
import json, sys
path, lim, r = sys.argv[1], float(sys.argv[2]), sys.argv[3]
d = json.load(open(path))
poses = {k: v for k, v in d.items() if isinstance(v, dict) and "fps" in v}
bad = {k: v["fps"] for k, v in poses.items() if v["fps"] < lim}
for k, v in sorted(poses.items()):
    print("  %-26s %6.1f fps  p95 %6.2f ms  draws %4d  %s" % (k, v["fps"], v["p95_ms"], v["draw_calls"], "FAIL" if k in bad else "ok"))
lt = d.get("launch_to_title_ms")
if lt is not None:
    want = 10000
    print("  launch to title %.1f s (target %.0f s)%s" % (lt / 1000.0, want / 1000.0, "" if lt <= want else "  WARNING: over target"))
print("== %s: %s (%d poses, %d under %.0f fps)" % (r, "PASS" if not bad and poses else "FAIL", len(poses), len(bad), lim))
sys.exit(1 if bad or not poses else 0)
EOF
done
[ $rc -eq 0 ] && echo "check_perf: ALL PASS" || echo "check_perf: FAIL"
exit $rc
