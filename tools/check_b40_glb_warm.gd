extends SceneTree
# b40 ROBUST: a landmark whose load cost the main thread >= KEEP_WARM_MS (Falls Park) stays loaded when the rider leaves
# its range and comes back (no re-entry instantiate). Boot at the Falls, ride 3 km away, wait, ride back.
#   tools/run_check.sh --fps --timeout=400 check_b40_glb_warm
var fails := 0
func ok(c: bool, t: String):
	print("GLB_WARM ", "PASS " if c else "FAIL ", t)
	if not c: fails += 1
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("High")
	var host: Node = load("res://main.tscn").instantiate()
	root.add_child(host)
	for i in 2: await process_frame
	host._offline()
	for i in 2: await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	host.SAVE = "user://glb_warm_fixture.json"
	var t0 := Time.get_ticks_msec()
	while not (host.world_ready and host.me() != null) and Time.get_ticks_msec() - t0 < 180000: await process_frame
	var w: Node = host.get_node("World")
	var p: CharacterBody3D = host.me()
	p.set_physics_process(false)
	var falls := Vector2(0, 96)
	var far := Vector2(-1800, -2300)
	for i in 120:
		p.global_position = host.ground(falls) + Vector3.UP * 0.3
		await process_frame
	var falls_e = null
	for e in w._glbs:
		if e.size() > 4 and String(e[4]).contains("falls_core"): falls_e = e
	ok(falls_e != null and not falls_e[1].is_empty(), "Falls Park loaded at the Falls")
	print("GLB_WARM warm set: ", w._glb_warm.size(), " ", w._glbs.filter(func(e): return w._glb_warm.has(e[0].get_instance_id())).map(func(e): return String(e[0].name)))
	for i in 600:  # 10 s away
		p.global_position = host.ground(far) + Vector3.UP * 0.3
		await process_frame
	ok(falls_e != null and not falls_e[1].is_empty(), "Falls Park still loaded 3 km away (kept warm)")
	w.slow_steps.clear()
	var n0: int = w.glb_activation_metrics.instantiations
	for i in 300:
		p.global_position = host.ground(falls) + Vector3.UP * 0.3
		await process_frame
	var falls_steps: Array = w.slow_steps.filter(func(s): return String(s[1]).contains("falls"))
	ok(falls_steps.is_empty(), "no Falls instantiate on re-entry (slow steps %s, instantiations %d)" % [str(falls_steps), w.glb_activation_metrics.instantiations - n0])
	print("GLB_WARM COMPLETE failures=", fails)
	quit(int(fails > 0))
