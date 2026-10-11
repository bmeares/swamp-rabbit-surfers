extends SceneTree
# b51 release gate (fast): the game boots to the title, then a new Free Play slot loads into the world.
#   XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../tools/gate_b51_boot.gd
var errors := 0

func _initialize(): call_deferred("run")

func until(cond: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec() + int(secs * 1000)
	while not cond.call():
		if Time.get_ticks_msec() > t: return false
		await process_frame
	return true

func run():
	load("res://world/env.gd").save_quality("Basic")
	var main: Node = load("res://main.tscn").instantiate()
	root.add_child(main)
	current_scene = main
	var title := await until(func(): return main.menus != null and main.menus.title_ui != null and main.menus.title_ui.has_node("Menu/Friends"), 120)
	print("GATE title ", "ok" if title else "FAIL")
	if not title: quit(1); return
	main.select_slot(2, "free")
	var t := Time.get_ticks_msec() + 300000
	var ok := false
	while Time.get_ticks_msec() < t:
		await process_frame
		var m: Node = current_scene
		if m and m.has_method("me") and m.get("world_ready") and not m.get("begin_pending") and m.me() != null:
			ok = m.free_play() and m.me().free_play
			break
	print("GATE free_play_slot ", "ok" if ok else "FAIL")
	for i in 120: await process_frame
	print("GATE ", "PASS" if ok else "FAIL")
	quit(0 if ok else 1)
