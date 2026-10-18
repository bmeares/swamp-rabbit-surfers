extends SceneTree
# A saved game outside downtown must load the gorge's replacement ground before
# Falls Park fast travel uncovers the world. Uses isolated userdata via run_check.
var failed := false

func _initialize(): call_deferred("run")

func run():
	load("res://world/env.gd").save_quality("Basic")
	var host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host.save = {"position": [-1768.0, 10.0, -2616.0], "free_play": true}
	await host._start(true)
	host._offline()
	for frame in 2: await process_frame
	host.menus.hide_title()
	host.lifestyle.director.set_process(false)
	var world = host.get_node("World")
	var falls = world.landmarks.falls_park
	print("FALLS_TRAVEL before children=", falls.get_child_count())
	host.fast_travel(0)
	while host.travel_pending: await process_frame
	var p = host.me()
	var ground = falls.find_child("falls_park_terrain", true, false)
	var hit: Dictionary = root.get_world_3d().direct_space_state.intersect_ray(
		PhysicsRayQueryParameters3D.create(p.global_position + Vector3.UP * 0.2,
			p.global_position - Vector3.UP * 4.0))
	failed = ground == null or not ground.is_visible_in_tree() or hit.is_empty()
	print("FALLS_TRAVEL arrival=", p.global_position, " ground=", ground != null,
		" collision=", hit.get("position", "none"), " pass=", not failed)
	quit(int(failed))
