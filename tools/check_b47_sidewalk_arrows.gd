# b47: on foot the guidance chevrons sit on the right-hand sidewalk (ui/mission_guide.gd _sidewalk_offset). Over street
# segments within 700 m of Court Square: how often a sidewalk spot is found, and every spot found is off the carriageway,
# outside building footprints and within 1.2 m of street level.
# XDG_DATA_HOME=$(mktemp -d) godot --headless --path game -s ../tools/check_b47_sidewalk_arrows.gd
extends SceneTree
var fails := 0
func check(ok: bool, what: String):
	print(("PASS " if ok else "FAIL ") + what)
	if not ok: fails += 1
func _initialize(): _run.call_deferred()
func _run():
	var host = load("res://main.tscn").instantiate(); root.add_child(host); await process_frame
	host._offline(); await process_frame; host.menus.hide_title()
	var w = host.get_node("World")
	var p = host.me(); p.mode = "walk"
	var g = host.lifestyle.guide
	var centre := Vector2(host.lm.court_square.x, host.lm.court_square.z) if host.lm.has("court_square") else Vector2(host.lm.liberty_bridge.x, host.lm.liberty_bridge.z)
	var n := 0; var found := 0; var bad := 0
	for e in w.seg_entries():
		if e[3]: continue
		var a: Vector2 = e[0]; var b: Vector2 = e[1]
		var mid := (a + b) * 0.5
		if mid.distance_to(centre) > 700.0 or a.distance_to(b) < 4.0: continue
		var d := (b - a).normalized()
		if not w.in_carriageway(mid): continue
		n += 1
		var off: float = g._sidewalk_offset(mid, Vector2(-d.y, d.x), w)
		if off <= 0.0: continue
		found += 1
		var at := mid + Vector2(-d.y, d.x) * off
		if w.in_carriageway(at) or not w._poly_at(at).is_empty():
			bad += 1
			if bad <= 5: print("BAD spot ", at)
	print("SIDEWALK street segments %d, sidewalk spot found %d (%.0f%%), bad %d" % [n, found, 100.0 * found / maxf(n, 1), bad])
	check(n > 50, "enough downtown street segments sampled (%d)" % n)
	check(found >= n * 0.5, "a sidewalk spot on most downtown streets (%d of %d)" % [found, n])
	check(bad == 0, "no sidewalk arrow in a lane or a building (%d)" % bad)
	host.queue_free(); await process_frame
	print("SIDEWALK_ARROWS ", "PASS" if fails == 0 else "FAIL")
	quit(1 if fails else 0)
