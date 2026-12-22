extends SceneTree
# The rules of world/draw_thread.gd: which last session switches the drawing thread off, and when the game restarts once.
#   godot --headless --path game -s ../tools/check_draw_thread.gd
const DRAW := preload("res://world/draw_thread.gd")
var bad := 0

func _init():
	var V := "9.9.9"
	say("the first start of a version restarts once", DRAW.judge({}, V, false, true) and DRAW.note.tried)
	var kept: Dictionary = DRAW.note.duplicate()
	say("the start after that runs with the thread", not DRAW.judge(kept, V, true, true) and DRAW.note.state == "start" and not DRAW.note.get("off", false))
	say("and never restarts again", not DRAW.judge(kept, V, false, true))
	say("a test run is never restarted", not DRAW.judge({}, V, false, false) and not DRAW.note.get("tried", false))
	for ended in ["", "title", "quiet"]:
		say("ended %s: stays on" % (ended if ended != "" else "properly"), not DRAW.judge({"version": V, "tried": true, "state": ended}, V, true, true) and not DRAW.note.get("off", false))
	DRAW.judge({"version": V, "tried": true, "state": "busy"}, V, true, true)
	say("ended while riding: off", DRAW.note.get("off", false))
	var off: Dictionary = DRAW.note.duplicate()
	say("and stays off", not DRAW.judge(off, V, false, true) and DRAW.note.get("off", false))
	say("until the next version", DRAW.judge(off, "9.9.10", false, true) and not DRAW.note.get("off", false))
	DRAW.judge({"version": V, "tried": true, "state": "loading"}, V, true, true)
	say("ended once while loading: stays on", not DRAW.note.get("off", false) and DRAW.note.fails == 1)
	var once: Dictionary = DRAW.note.duplicate(); once.state = "start"
	DRAW.judge(once, V, true, true)
	say("and before the title the next time: off", DRAW.note.get("off", false))
	var args := DRAW.launch_args()
	say("sees every start argument", args.size() >= 3 and "--headless" in args and "--path" in args)
	say("nothing here on a headless run", not DRAW.fits())
	print("DRAW_THREAD_CHECK ", "PASS" if bad == 0 else "FAIL %d" % bad)
	quit(1 if bad else 0)

func say(what: String, ok: bool):
	print("  ok   " if ok else "  FAIL ", what)
	if not ok: bad += 1
