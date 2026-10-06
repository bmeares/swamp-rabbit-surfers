extends SceneTree
# b36 helper (trail / road crossings): Mac stills of trail x road crossings, day and night, to look for flicker between
# road, crosswalk paint, trail and sidewalk, floating / sunk trail edges, seams. For each target place the nearest
# measured crossing (tools/check_b36_crossings.gd find_sites, kind "cross") is shot three ways: the rider's approach along
# the trail (1.7 m, 12 m back), a grazing far view along the trail (1.1 m, 32 m back: where coplanar layers flicker
# most), and an oblique view from the road side (7 m up).
# Run (Mac): ~/srs-b35-int.sh render_b36_crossings.gd ~/srs-b36-crossings-out [--tag=after] [--only=downtown] [--hours=13,21.5]
const TARGETS := [["downtown", Vector2(0.0, -60.0)], ["unity_park", Vector2(-1088.7, -736.1)], ["cleveland_park", Vector2(749.1, 468.2)],
	["hampton_station", Vector2(-1339.7, -2265.0)], ["swamp_rabbit_cafe", Vector2(-1886.3, -2699.8)], ["furman", Vector2(-3545.3, -9159.1)],
	["travelers_rest_main", Vector2(-3896.9, -13556.5)]]
var host: Node
var C: GDScript

func _initialize(): call_deferred("run")

func settle(secs: float):
	var w = host.get_node_or_null("World")
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 30: await process_frame
	while w and w.has_method("stream_pending") and w.stream_pending() > 0 and Time.get_ticks_msec() < t:
		await process_frame
	for i in 40: await process_frame

func run():
	C = load(get_script().resource_path.get_base_dir().path_join("check_b36_crossings.gd"))
	var out: String = C.arg("out", "/tmp/srs-b36-crossings")
	var tag: String = C.arg("tag", "shot")
	var only: String = C.arg("only", "")
	var hours: Array = Array(C.arg("hours", "13,21.5").split(",")).map(func(h): return float(h))
	DirAccess.make_dir_recursive_absolute(out)
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	root.disable_3d = false
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(1280, 800))
	root.size = Vector2i(1280, 800)
	root.get_node("Events").active = []
	root.get_node("Events").set_process(false)
	host.content.zones_enabled = false
	var w = host.get_node("World")
	var lines: Array = C.trail_lines()
	var sites: Array = C.find_sites(w, lines).filter(func(s): return s.kind == "cross" and s.skip == "" and s.roads.any(func(r): return r != "roads_pedestrian" and r != "roads_cycleway"))
	var p: Node3D = host.me()
	p.set_physics_process(false)
	p.visible = false
	var cam := Camera3D.new()
	cam.fov = 60
	host.add_child(cam)
	for tg in TARGETS:
		if only != "" and not Array(only.split(",")).any(func(o): return str(tg[0]).begins_with(o)): continue
		var best = null
		for s in sites:
			if best == null or (s.at as Vector2).distance_to(tg[1]) < (best.at as Vector2).distance_to(tg[1]): best = s
		if best == null: continue
		var line: PackedVector2Array = lines[best.li]
		var at: Vector2 = best.at
		var near = C.line_at(line, float(best.s) - 12.0)
		var far = C.line_at(line, float(best.s) - 32.0)
		var t: Vector2 = best.t
		var nrm := t.orthogonal()
		var g := func(q: Vector2, up: float) -> Vector3: return Vector3(q.x, w.surface_y(q, true) + up, q.y)
		var aim: Vector3 = g.call(at, 0.3)
		var shots := [
			["rider", g.call(near[0] if near != null else at - t * 12.0, 1.7), aim],
			["grazing", g.call(far[0] if far != null else at - t * 32.0, 1.1), aim],
			["oblique", g.call(at + nrm * 13.0 - t * 6.0, 7.0), aim],
		]
		print("CROSS_STILL_SITE %s at=(%.1f, %.1f) roads=%s" % [tg[0], at.x, at.y, ",".join(PackedStringArray(best.roads))])
		for hr in hours:
			host.env.load_state({"season": "fall", "hour": hr, "frozen": true})
			for sh in shots:
				for l in host.find_children("*", "CanvasLayer", true, false): l.visible = false
				var eye: Vector3 = sh[1]
				p.global_position = eye
				w.stream_focus = Vector2(eye.x, eye.z)
				w.stream([Vector2(eye.x, eye.z)])
				cam.global_transform = Transform3D(Basis(), eye).looking_at(sh[2], Vector3.UP)
				cam.make_current()
				await settle(25)
				await RenderingServer.frame_post_draw
				var fn := "%s_%s_%s_%s.png" % [tag, tg[0], sh[0], "night" if hr >= 19.0 or hr < 6.0 else "day"]
				root.get_texture().get_image().save_png(out.path_join(fn))
				print("CROSS still ", fn)
	quit(0)
