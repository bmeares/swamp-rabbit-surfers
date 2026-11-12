extends SceneTree
# b93 Greenville Welcome geography probe (read-only): samples Falls Park and Main Street footing so the
# chapter's authored walk, pennant field and dash points sit on real, dry, open ground.
#   tools/run_check.sh --timeout=600 probe_b93_greenville_welcome -- --area=falls|main|path --out=build/b93/greenville-welcome/probe
var host: Node
var world: Node
var out := "build/b93/greenville-welcome/probe"

func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < end: await process_frame
	return test.call()

func stream_at(at: Vector2):
	var p: Node3D = host.me()
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	p.global_position = host.ground(at) + Vector3.UP * .3
	await until(func(): return world.ring_progress(at, 60, false) >= .999, 40)
	world.update_colliders([p.global_position])
	await frames(6)

func top_hit(xz: Vector2, from_y := 60.0) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = host.get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(xz.x, from_y, xz.y), Vector3(xz.x, -40, xz.y))
	q.exclude = [host.me().get_rid()]
	return space.intersect_ray(q)

func run():
	var area := "falls"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--area="): area = arg.trim_prefix("--area=")
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(out)
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b93-gw-probe.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 300)
	world = host.get_node("World")
	var c: Node = host.content
	var lines := PackedStringArray()
	var box := Rect2(-135, -165, 200, 310) if area == "falls" else Rect2(60, -560, 140, 260)
	if area == "path": box = Rect2(-100, -360, 260, 240)
	var step := 4.0
	var centers := []
	var y := box.position.y
	while y <= box.end.y:
		var x := box.position.x
		while x <= box.end.x:
			centers.append(Vector2(x, y)); x += 60.0
		y += 60.0
	for cc in centers:
		await stream_at(cc)
	lines.append("x,z,ground,walk,top,top_n,dry,poly,wet,carriage")
	y = box.position.y
	while y <= box.end.y:
		var x := box.position.x
		while x <= box.end.x:
			var q := Vector2(x, y)
			if Engine.get_process_frames() % 50 == 0: await process_frame
			var g: Vector3 = host.ground(q)
			var w: Vector3 = c._walk_y(q)
			var hit := top_hit(q)
			var top: float = hit.position.y if hit else NAN
			var tn: float = hit.normal.y if hit else NAN
			lines.append("%.1f,%.1f,%.2f,%.2f,%.2f,%.2f,%d,%d,%d,%d" % [x, y, g.y, w.y if w.is_finite() else NAN, top, tn, int(c._dry(g)), int(not world._poly_at(q).is_empty()), int(world._wet_at(q)), int(world.in_carriageway(q, .3))])
			x += step
		y += step
	var f := FileAccess.open(out.path_join("grid_%s.csv" % area), FileAccess.WRITE)
	f.store_string("\n".join(lines)); f.close()
	print("GW_PROBE ", area, " ", lines.size(), " samples ", host.lm.get("liberty_bridge"), " ", host.lm.get("main_street"))
	host.free(); await frames()
	quit(0)
