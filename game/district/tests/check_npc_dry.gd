extends SceneTree
# b36 DISTRICT (content owner): no resident spawns standing in the Reedy / the falls pool / a lake, at any hour.
# (SOCIAL saw Rosa Alvarado and the rider in the river at Falls Park.) Headless:
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s res://district/tests/check_npc_dry.gd
var main: Node
func _initialize(): call_deferred("run")
func run():
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main._offline()
	await process_frame
	if main.menus and main.menus.title_ui: main.menus.hide_title()
	var deadline := Time.get_ticks_msec() + 240000
	while not main.world_ready and Time.get_ticks_msec() < deadline: await process_frame
	for i in 10: await physics_frame
	var c = main.content
	var wet := 0
	var total := 0
	for h in [7, 10, 18, 19]:
		main.env.set_hour(float(h) + 0.5)
		main.hour = h
		c.spawn_npcs()
		for i in 6: await physics_frame
		for id in c.npcs:
			var n: Node3D = c.npcs[id]
			if not is_instance_valid(n) or n.get_meta("sit", false): continue
			total += 1
			if not c._dry(n.global_position):
				wet += 1
				print("NPCDRY WET h=%d %s at %s" % [h, id, n.global_position])
	print("NPCDRY DONE %d wet of %d" % [wet, total])
	quit(1 if wet > 0 else 0)
