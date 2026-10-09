extends SceneTree
# b47: when do the opening card, its backdrop and title text first reach the screen after Start game, and how long is
# the main loop blocked on the way there? Prints a timeline of process-frame gaps > 100 ms and the first frame each
# piece of the opening is visible. Headless (no draws): it measures main-thread stalls only.
var t0 := 0
var last := 0
func ms() -> int: return Time.get_ticks_msec() - t0
func _initialize(): _run.call_deferred()
func _run():
	root.size = Vector2i(1280, 800)
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	current_scene = host
	for i in 3: await process_frame
	t0 = Time.get_ticks_msec()
	last = t0
	host.menus.start_new_game(1, "story", 0, {})
	var seen := {}
	while ms() < 120000:
		await process_frame
		var now := Time.get_ticks_msec()
		if now - last > 100: print("TL %6d ms  frame gap %d ms" % [ms(), now - last])
		last = now
		host = current_scene
		if not is_instance_valid(host): continue
		var cs = host.get("cutscenes")
		var v = cs.view if cs and cs.get("view") else null
		var marks := {"loading": host.menus != null and host.menus.get("_load") != null,
			"backdrop": v != null and v.backdrop.visible, "card": v != null and v.card.visible,
			"text_full": v != null and v.card.visible and v.card_text.visible_characters < 0,
			"world_ready": bool(host.get("world_ready"))}
		for k in marks:
			if marks[k] and not seen.has(k):
				seen[k] = ms()
				print("TL %6d ms  %s" % [ms(), k])
		if marks.world_ready: break
	quit()
