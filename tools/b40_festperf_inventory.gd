# b40 FESTPERF: headless cost inventory of each first-wave festival at the render_b40_events timing camera, per tier.
# GPU cost proxy: what the festival adds to the frame near the camera (dressed bodies, mesh instances, shadow casters,
# triangles incl. MultiMesh instances inside their visibility range); CPU: Events._process_body usec/frame (mean of 240).
# Run: cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless -s ../tools/b40_festperf_inventory.gd [-- --tiers=Basic,Low,High]
extends SceneTree

var host: Node
var ev: Node

func frames(n := 2):
	for i in n: await process_frame

func nth(y: int, m: int, wd: int, n: int) -> int:
	var w1: int = Time.get_datetime_dict_from_unix_time(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": 1, "hour": 12})).weekday
	return 1 + (wd - w1 + 7) % 7 + 7 * (n - 1)

func year_for(m: int) -> int:
	return ev.epoch.year if m >= ev.epoch.month else ev.epoch.year + 1

static func tris(mesh: Mesh) -> int:
	if mesh == null: return 0
	var t := 0
	for s in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(s)
		var idx = a[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t

var _tri_cache := {}
func ctris(mesh: Mesh) -> int:
	if mesh == null: return 0
	if not _tri_cache.has(mesh): _tri_cache[mesh] = tris(mesh)
	return _tri_cache[mesh]

func inventory(id: String, eye: Vector3) -> Dictionary:
	var r := {"bodies": 0, "mi": 0, "shadow_mi": 0, "tris": 0, "shadow_tris": 0, "mm_tris": 0}
	var roots: Array = ev.props.get(id, []).duplicate()
	if ev.festival_crowds.has(id): roots.append(ev.festival_crowds[id])
	roots.append_array(ev.festival_cast.get(id, []))
	for n in roots:
		if not is_instance_valid(n) or not n.is_visible_in_tree(): continue
		var gis: Array = n.find_children("*", "GeometryInstance3D", true, false)
		if n is GeometryInstance3D: gis.append(n)
		r.bodies += n.find_children("ParadeBandMember", "", true, false).size() + (1 if n.name.begins_with("EventCast") else 0)
		for g: GeometryInstance3D in gis:
			if not g.is_visible_in_tree(): continue
			var d := eye.distance_to(g.global_position)
			if g.visibility_range_end > 0.0 and d > g.visibility_range_end and not g is MultiMeshInstance3D: continue
			if g is MeshInstance3D:
				if d > 400.0: continue
				var t := ctris(g.mesh)
				r.mi += 1
				r.tris += t
				if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					r.shadow_mi += 1
					r.shadow_tris += t
			elif g is MultiMeshInstance3D and g.multimesh:
				var t: int = ctris(g.multimesh.mesh) * g.multimesh.instance_count
				r.mm_tris += t
				if g.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF: r.shadow_tris += t
	return r

func cpu(n := 240) -> float:
	ev.set_process(false)
	var tot := 0
	for i in n:
		await process_frame
		var t := Time.get_ticks_usec()
		ev._process_body(1.0 / 60.0)
		tot += Time.get_ticks_usec() - t
	ev.set_process(true)
	return float(tot) / n

func _initialize():
	var tiers := ["Basic", "Low", "High"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--tiers="): tiers = a.trim_prefix("--tiers=").split(",")
	load("res://world/env.gd").save_quality(tiers[0])
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await frames(2)
	host._offline()
	await frames(2)
	if host.menus.title_ui: host.menus.hide_title()
	host.lifestyle.director.set_process(false)
	ev = root.get_node("Events")
	var t0 := Time.get_ticks_msec()
	while not (host.world_ready and host.me() != null) and Time.get_ticks_msec() - t0 < 150000: await process_frame
	if host.content: host.content.zones_enabled = false
	var cam := Camera3D.new()
	root.add_child(cam)
	# [id, month, day fn, hour, s fraction, lateral, ahead] = render_b40_events' timing view
	var cases := [["saturday_market", 10, func(): return nth(year_for(10), 10, 6, 1), 9.6, .15, 3.0, 40.0],
		["artisphere", 5, func(): return nth(year_for(5), 5, 0, 2) - 1, 13.5, .78, 2.5, 45.0],
		["fall_for_greenville", 10, func(): return nth(year_for(10), 10, 6, 2), 13.5, .62, 2.0, 45.0],
		["christmas_parade", 12, func(): return nth(year_for(12), 12, 6, 1), 19.2, .7, 0.0, 40.0]]
	for tier in tiers:
		load("res://world/env.gd").save_quality(tier)
		for c in cases:
			var id: String = c[0]
			ev.set_date(year_for(3), 3, 10, 12.0)
			await frames(3)
			ev.set_date(year_for(c[1]), c[1], c[2].call(), c[3])
			await frames(3)
			var path: PackedVector2Array = ev.main_st_path(ev.defs[id].place.main_st)
			var L: float = ev.path_len(path)
			var a: Array = ev.path_at(path, L * c[4])
			var q: Vector2 = a[0] + a[1].orthogonal() * c[5]
			cam.global_position = ev.ground(q) + Vector3.UP * 1.7
			var b: Array = ev.path_at(path, L * c[4] + c[6])
			cam.look_at(ev.ground(b[0]) + Vector3.UP * 1.4)
			cam.make_current()
			await frames(4)
			var us := await cpu()
			var r := inventory(id, cam.global_position)
			print("FESTPERF %-5s %-20s cpu=%6.0f us  bodies=%2d  mesh_inst=%3d (shadow %3d)  tris=%7d  shadow_tris=%7d  multimesh_tris=%7d" % [tier, id, us, r.bodies, r.mi, r.shadow_mi, r.tris, r.shadow_tris, r.mm_tris])
	quit()
