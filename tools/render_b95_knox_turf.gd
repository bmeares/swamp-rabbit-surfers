extends SceneTree
# b95 Knox finale turf (Bennett: "turf for Knox White mission clips through ground"). Boots the actual Story world with the
# chapter at the park step, rolls out every turf cell of the Open Park lawns (the turf job's own _show_cell), measures how
# far the laid turf sits above / below the real ground under every cell, and renders low views across each lawn, then the
# finished (grown-in) lawns. Software renderer under Xvfb, like render_b93_knox_finale.gd:
#   python3 tools/render_b93_cup_ui.py render_b95_knox_turf.gd build/b95/knox/turf-after --display=:197
# Prints KNOX_TURF lines: per lawn the worst depth of ground above the turf (clipping) and the worst gap under it (floating).
const RULES = preload("res://district/jobs/rules.gd")
const KIT = preload("res://district/district_kit.gd")
const Q := "q_knox_district"
const BEFORE := ["q_mike_pizza", "q_ty_trail_connections", "q_steve_concert", "q_shannon_tour", "q_mary_parade", "q_tima_daycare"]
var host: Node
var content: Node
var world: Node
var rider: Node3D
var fin: Node
var dist: Node
var out := ""
var cam: Camera3D
var legacy := false
var partial := false

func _initialize(): call_deferred("run")
func frames(n := 3):
	for i in n: await process_frame
func until(test: Callable, seconds := 20.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000)
	while not test.call() and Time.get_ticks_msec() < end: await process_frame
	return test.call()

func teleport(at: Vector2, yaw := 0.0):
	rider.velocity = Vector3.ZERO; rider.speed = 0.0
	world.terrain.stream(at); world.stream_focus = at; world.stream([at])
	rider.global_position = host.ground(at) + Vector3.UP * .3; rider.rotation.y = yaw
	await until(func(): return world.ring_progress(at, 60, false) >= .999, 60)
	world.update_colliders([rider.global_position])
	await frames(10)

func shot(name: String, settle := 20):
	await frames(settle)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("KNOX_TURF_SHOT ", name)

func look(from: Vector3, at: Vector3, fov := 55.0):
	if cam == null:
		cam = Camera3D.new(); host.add_child(cam)
	cam.fov = fov; cam.near = .05; cam.far = 3000.0
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.current = true

# --- measuring: every triangle of a surface, sampled densely, against the visible ground under it: the terrain (gy) and
# the site's own dirt and tyre-track drapes (district_view "site_dirt" / "site_tracks"), whichever is highest.
var _buckets := {}   # Vector2i(4 m cell) -> [[a, b, c], ...] of the site's drapes
func index_site():
	_buckets.clear()
	for mi in dist.view.find_children("*", "MeshInstance3D", true, false):
		if not str(mi.name) in ["site_dirt", "site_tracks"]: continue
		for tri in tris_of(mi.mesh, mi.global_transform):
			var lo := Vector2(minf(tri[0].x, minf(tri[1].x, tri[2].x)), minf(tri[0].z, minf(tri[1].z, tri[2].z)))
			var hi := Vector2(maxf(tri[0].x, maxf(tri[1].x, tri[2].x)), maxf(tri[0].z, maxf(tri[1].z, tri[2].z)))
			tri.append(str(mi.name))
			for i in range(floori(lo.x / 4.0), floori(hi.x / 4.0) + 1):
				for j in range(floori(lo.y / 4.0), floori(hi.y / 4.0) + 1):
					_buckets.get_or_add(Vector2i(i, j), []).append(tri)

func tris_of(mesh: Mesh, xf: Transform3D) -> Array:
	var out: Array = []
	for si in mesh.get_surface_count():
		var arrays: Array = mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx = arrays[Mesh.ARRAY_INDEX]
		var count: int = idx.size() if idx is PackedInt32Array and idx.size() > 0 else verts.size()
		for t in range(0, count, 3):
			var ia: int = idx[t] if count != verts.size() else t
			var ib: int = idx[t + 1] if count != verts.size() else t + 1
			var ic: int = idx[t + 2] if count != verts.size() else t + 2
			out.append([xf * verts[ia], xf * verts[ib], xf * verts[ic]])
	return out

var _top := "terrain"   # which surface visible_ground() found highest
func visible_ground(q: Vector2) -> float:
	var y: float = dist.gy(q)
	_top = "terrain"
	for tri in _buckets.get(Vector2i(floori(q.x / 4.0), floori(q.y / 4.0)), []):
		var a2 := Vector2(tri[0].x, tri[0].z); var b2 := Vector2(tri[1].x, tri[1].z); var c2 := Vector2(tri[2].x, tri[2].z)
		var area := (b2 - a2).cross(c2 - a2)
		if absf(area) < 1e-6: continue
		var wb := (q - a2).cross(c2 - a2) / area
		var wc := (b2 - a2).cross(q - a2) / area
		if wb >= -1e-4 and wc >= -1e-4 and wb + wc <= 1.0001:
			var ty: float = tri[0].y * (1.0 - wb - wc) + tri[1].y * wb + tri[2].y * wc
			if ty > y: y = ty; _top = tri[3]
	return y

# Worst visible-ground-above-surface (clipping, m) and gap (m) over triangles; `cells` groups them for a clipped count.
func probe(tris: Array, per_cell := 0) -> Dictionary:
	var worst_in := -INF; var worst_gap := 0.0; var n := 0; var clipped := 0; var bad := 0
	var cell_in := -INF
	var worst_at := Vector2.ZERO; var worst_src := ""; var by_src := {}
	for k in tris.size():
		var tri: Array = tris[k]
		for u in 4:
			for v in 4 - u:
				var w := 3 - u - v
				var p: Vector3 = (tri[0] * u + tri[1] * v + tri[2] * w) / 3.0
				var d: float = visible_ground(Vector2(p.x, p.z)) - p.y
				cell_in = maxf(cell_in, d)
				if d > worst_in: worst_in = d; worst_at = dist.to_local_uv(Vector2(p.x, p.z)).round(); worst_src = _top
				worst_gap = maxf(worst_gap, -d); n += 1
				if d > -0.01: bad += 1; by_src[_top] = int(by_src.get(_top, 0)) + 1
		if per_cell > 0 and (k + 1) % per_cell == 0:
			if cell_in > -0.01: clipped += 1
			cell_in = -INF
	return {"tris": tris.size(), "cells_clipping": clipped, "samples_clipping_or_touching": bad, "by_surface": by_src, "samples": n,
		"worst_ground_above_m": snappedf(worst_in, .001), "worst_at_uv": worst_at, "worst_on": worst_src, "worst_gap_m": snappedf(worst_gap, .001)}

# The pre-b95 turf exactly: a flat CELL+0.3 m PlaneMesh per cell at its centre's ground + 0.16, turned to the site frame.
func legacy_tiles(entry: Dictionary) -> Array:
	var out: Array = []
	var h := (RULES.CELL + .3) * .5
	for i in entry.covered:
		var at: Vector2 = dist.to_world_uv(entry.cells[i])
		var xf := Transform3D(dist.frame.basis, Vector3(at.x, dist.gy(at), at.y) + Vector3.UP * .16)
		var c := [xf * Vector3(-h, 0, -h), xf * Vector3(h, 0, -h), xf * Vector3(h, 0, h), xf * Vector3(-h, 0, h)]
		out.append([c[0], c[1], c[2]]); out.append([c[0], c[2], c[3]])
	return out

func legacy_node(entry: Dictionary) -> MeshInstance3D:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tri in legacy_tiles(entry):
		for p in tri: st.set_normal(Vector3.UP); st.add_vertex(p)
	var mi := MeshInstance3D.new(); mi.mesh = st.commit()
	var m := StandardMaterial3D.new(); m.albedo_color = Color("5f9a40"); m.roughness = .95; m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	return mi

# The pre-b95 grown lawn: district_view.lawn_node's drape at _ground_lift + 0.04 with 4 m segments.
func legacy_lawn(l: Dictionary) -> MeshInstance3D:
	var st := KIT.begin()
	KIT.drape_poly(st, dist.view.lawn_world(l), Callable(dist, "gy"), 0.07 + 0.04, Color("5b8a3a"), 4.0)
	return KIT.mesh_node(st, KIT.vc_mat(0.95, true), "grass", false)

func park_state() -> Dictionary:
	dist._ensure_site()
	var pp := {"v": 1, "stage": "park", "started": true, "done": {}, "dig": {}, "placed": {}, "paths": {}, "stars": 0, "built": false}
	for k in dist.kiosks: pp.done[k.id] = true
	for o in dist.olds: pp.done[o.id] = true
	for p in dist.poles: pp.done[p.id] = true
	for g in dist.pole_groups: pp.done[g.id] = true
	for pa in dist.patches: pp.done[pa.id] = true
	for z in dist.zones: pp.done[z.id] = true
	for s in dist.data.garage.sections: pp.dig[s.id] = 1.0
	for id in ["junior_ballroom", "grand_ballroom", "hotel_annex", "office_2", "office_1", "multifamily"]:
		pp.placed[id] = {"u": 0.0, "v": 0.0, "rot": 0.0, "fit": true, "iou": 1.0, "medal": "gold"}
	RULES.snap_to_pads(pp)
	return pp

func run():
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): out = arg.trim_prefix("--out=")
		if arg == "--legacy": legacy = true
		if arg == "--partial": partial = true
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	host = load("res://main.tscn").instantiate(); host.SAVE = "user://b95-knox-turf.json"; root.add_child(host); await frames(2)
	host.save.free_play = false; host.save.new_slot = false; host.save.quests = {}; host.save.done = BEFORE.duplicate(); host.save.story_completed = BEFORE.duplicate()
	host.save.owned = ["bike", "scooter"]; host.save.bucks = 500; host.save.difficulty = 1
	await host.begin(false)
	await until(func(): return host.world_ready and host.me() != null and host.content != null, 300)
	if host.menus.title_ui: host.menus.hide_title()
	host.env.set_hour(15.5); host.env.frozen = true
	content = host.content; content.zones_enabled = false
	world = host.get_node("World"); rider = host.me(); fin = content.district_finale
	dist = host.get_node("District")
	await until(func(): return dist._ready_world, 60)
	if host.get("tutorial"): host.tutorial = null
	host._ensure_cutscenes()
	rider.mode = "bike"
	host.save.district = park_state()
	host.save.quests = {Q: {"step": 4, "n": 0.0, "v": 36, "df_v": RULES.VERSION, "df": {}}}
	host.save.cutscenes_seen = ["pre:" + Q, "district:groundbreaking", "district:plan_review", "district:workers_lunch", "district:tree_planting"]
	content._repaired = {}; content.st()
	dist.state(); dist.refresh_world()
	await teleport(dist.to_world_uv(Vector2(70, 110)), 0.0)
	await until(func(): return fin.job_id == "turf", 30)
	var tf = fin.job
	print("KNOX_TURF job=", fin.job_id, " lawns=", tf.lawns.size() if tf else -1, " legacy=", legacy)
	if tf == null: quit(1); return
	fin.set_physics_process(false)  # hold the job still: no lawn completes, the views below see the cells as laid
	rider.visible = false
	index_site()
	print("KNOX_TURF site drape buckets=", _buckets.size())
	if partial:  # --partial: only a rider's few passes laid (cells left of each lawn's middle), then a view and out
		for entry in tf.lawns:
			var mid_u := 0.0
			for c in entry.cells: mid_u += c.x / entry.cells.size()
			for i in entry.cells.size():
				if entry.cells[i].x < mid_u and int(entry.cells[i].y) % 8 < 4: tf._show_cell(entry, i)
			tf.flush(entry)
		await frames(10)
		var m2: Vector2 = dist.to_world_uv(Vector2(100, 110))
		look(host.ground(m2 + Vector2(-30, 35)) + Vector3.UP * 26.0, host.ground(m2), 55.0)
		await shot("turf_partial_overview", 20)
		var a2: Vector2 = dist.to_world_uv(Vector2(58, 110)); var b2: Vector2 = dist.to_world_uv(Vector2(100, 132))
		await teleport(a2, 0.0); rider.visible = false
		look(host.ground(a2) + Vector3.UP * 1.7, host.ground(a2.lerp(b2, .6)) + Vector3.UP * .2)
		await shot("turf_partial_green", 25)
		fin.set_physics_process(true); fin._end_job(); host.free(); await frames(); quit(0); return
	for entry in tf.lawns:
		for i in entry.cells.size(): tf._show_cell(entry, i)
		tf.flush(entry)
		var now := probe(tris_of(entry.mi.mesh, entry.mi.global_transform), 2 * tf.SUB * tf.SUB)
		var old := probe(legacy_tiles(entry), 2)
		print("KNOX_TURF cells ", entry.l.id, " cells=", entry.cells.size(), " draped=", now, " legacy_flat=", old)
		if legacy:
			entry.mi.visible = false
			tf.root.add_child(legacy_node(entry))
	await frames(10)
	# low views across each lawn (ground level, where clipping shows) and one from above
	var views := [["green", Vector2(58, 110), Vector2(100, 132)], ["green_b", Vector2(108, 136), Vector2(68, 114)], ["east", Vector2(119, 100), Vector2(148, 134)],
		["east_b", Vector2(150, 134), Vector2(122, 102)], ["calvin", Vector2(118, 74), Vector2(148, 90)]]
	for v in views:
		var a: Vector2 = dist.to_world_uv(v[1]); var b: Vector2 = dist.to_world_uv(v[2])
		await teleport(a, 0.0); rider.visible = false
		look(host.ground(a) + Vector3.UP * 1.7, host.ground(a.lerp(b, .6)) + Vector3.UP * .2)
		await shot("turf_%s" % v[0], 25)
	var mid: Vector2 = dist.to_world_uv(Vector2(100, 110))
	look(host.ground(mid + Vector2(-30, 35)) + Vector3.UP * 26.0, host.ground(mid), 55.0)
	await shot("turf_overview", 20)
	# the lawns grown in (district_view.lawn_node), still over the site's dirt (the park step)
	for l in dist.data.park.lawns:  # cost of building a grown lawn and of laying one turf cell
		var t0 := Time.get_ticks_usec()
		var tmp: Node3D = dist.view.lawn_node(l)
		var t1 := Time.get_ticks_usec()
		tmp.free()
		print("KNOX_TURF cost lawn_node ", l.id, " ", (t1 - t0) / 1000.0, " ms")
	tf._h = {}   # a cold cache: the cost of laying cells fresh
	var t2 := Time.get_ticks_usec()
	var e0: Dictionary = tf.lawns[0]
	var probe_entry := {"cells": e0.cells, "covered": {}, "verts": PackedVector3Array(), "idx": PackedInt32Array(), "dirty": false, "mi": null}
	for i in e0.cells.size(): tf._show_cell(probe_entry, i)
	print("KNOX_TURF cost per turf cell ", (Time.get_ticks_usec() - t2) / 1000.0 / e0.cells.size(), " ms")
	var t3 := Time.get_ticks_usec()
	dist.refresh_world()
	print("KNOX_TURF cost refresh_world ", (Time.get_ticks_usec() - t3) / 1000.0, " ms")
	await frames(10)
	for entry in tf.lawns.duplicate(): tf._lawn_done(entry)
	await frames(30)
	for l in dist.data.park.lawns:
		var n = dist.view.items.get(str(l.id))
		if not n is Node3D: continue
		var grass: MeshInstance3D = n.get_node("grass")
		var now := probe(tris_of(grass.mesh, grass.global_transform))
		var lg := legacy_lawn(l)
		var old := probe(tris_of(lg.mesh, Transform3D.IDENTITY))
		print("KNOX_TURF grown ", l.id, " now=", now, " legacy=", old)
		if legacy:
			for ch in n.get_children(): ch.visible = false
			n.add_child(lg)
		else: lg.free()
	for v in [views[0], views[2], views[4]]:
		var a: Vector2 = dist.to_world_uv(v[1]); var b: Vector2 = dist.to_world_uv(v[2])
		await teleport(a, 0.0); rider.visible = false
		look(host.ground(a) + Vector3.UP * 1.7, host.ground(a.lerp(b, .6)) + Vector3.UP * .2)
		await shot("grown_%s" % v[0], 25)
	print("KNOX_TURF_DONE")
	fin.set_physics_process(true)
	fin._end_job()
	host.free(); await frames()
	quit(0)
