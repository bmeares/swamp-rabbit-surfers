extends SceneTree
# b40 BRIDGES: ride every Swamp Rabbit Trail centreline (world.json "srt" lines, Travelers Rest to Unity / Conestee and the
# eastern lines) and check what a rider meets. Headless; writes only user:// (use a temp XDG_DATA_HOME).
#   tools/run_check.sh --timeout=900 check_b40_srt_bridges [-- --near=x,z,r] [-- --step=2] [-- --strict-slope] [-- --dump=/abs/slopes.json]
# Every --step m along each line (trail bed b = surface_y(p, under), ribbon r = b + lift_at):
#   overhead  a collider between r + 0.3 and r + 3.0 m straight above the centreline (a deck too low over the trail, a
#             beam, a sign): FAIL
#   block     a 1.2 x 1.4 x 0.4 m box at rider height (r + 0.45 .. r + 1.85) on the centreline hits any collider other
#             than the terrain (a portal, wall or railing across the trail): FAIL
#   buried    the terrain collider more than 0.3 m over the trail's own bed there (surface_y(p, under)): FAIL
#   snap      ground_y(p, under=true) (crowd trail walkers) or recover-style ground_y(p, near_y = r) more than 1 m
#             above the ribbon where the line is not itself on a deck / truss / tunnel floor: FAIL
#   slope     the trail surface's (b41: surface_y under, was the raster's) cross-slope across the 4 m ribbon (h(+2 m) - h(-2 m)) / 4 and either half over 4 %, outside the
#             places other geometry carries the trail (decks, trusses, the Falls glb, the Springer tunnel): reported;
#             --strict-slope makes it a FAIL. Listed with the zone the grading leaves alone (path_grade.py).
# Exit 1 on any FAIL. Prints B40B lines and a JSON summary.
var host: Node
var w: Node

func arg(name: String, fallback := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % name): return a.get_slice("=", 1)
	return fallback

func _initialize(): call_deferred("run")

func run() -> void:
	var step := float(arg("step", "2"))
	var near := arg("near", "")
	var strict := "--strict-slope" in OS.get_cmdline_user_args()
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	w = host.get_node("World")
	var t := Time.get_ticks_msec() + 300000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	preload("res://world/unity_trail_bridges.gd").reroute(wj)  # the trail as the game rides it over Willard Street
	var nc := Vector2.INF
	var nr := INF
	if near != "":
		var v := near.split(",")
		nc = Vector2(float(v[0]), float(v[1]))
		nr = float(v[2])
	# samples: [p, dir, line]
	var samples := []
	for li in wj.get("srt", []):
		var line: Array = wj.trail[int(li)]
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			var L := a.distance_to(b)
			if L < 0.01: continue
			var n := maxi(1, ceili(L / step))
			for k in n:
				var p := a.lerp(b, (float(k) + 0.5) / n)
				if nc != Vector2.INF and p.distance_to(nc) > nr: continue
				samples.append([p, (b - a) / L, int(li)])
	# chunks of 200 m cells, visited in order
	var chunks := {}
	for s in samples:
		chunks.get_or_add(Vector2i(floori(s[0].x / 200.0), floori(s[0].y / 200.0)), []).append(s)
	var me: Node3D = host.me()
	me.set_physics_process(false)
	var space := root.get_world_3d().direct_space_state
	var terrain_rid := RID()
	if w.terrain and w.terrain.get("t3d") and w.terrain.t3d.get_collision():
		terrain_rid = w.terrain.t3d.get_collision().get_rid()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.4, 0.4)
	var bq := PhysicsShapeQueryParameters3D.new()
	bq.shape = box
	bq.exclude = [me.get_rid()]
	var fails := {"overhead": [], "block": [], "snap": [], "buried": []}
	var slopes := []
	var cats := {}
	var tested := 0
	var keys := chunks.keys()
	keys.sort()
	var t0 := Time.get_ticks_msec()
	for ck in keys:
		var c := (Vector2(ck) + Vector2(0.5, 0.5)) * 200.0
		me.global_position = host.ground(c) + Vector3.UP * 0.3
		w.stream_focus = c
		var tw := Time.get_ticks_msec() + 15000
		for i in 3: await physics_frame
		while w.ring_progress(c, 180.0, true) < 1.0 and Time.get_ticks_msec() < tw: await process_frame
		for i in 3: await physics_frame
		for s in chunks[ck]:
			var p: Vector2 = s[0]
			var dir: Vector2 = s[1]
			tested += 1
			var bed: float = w.surface_y(p, true)
			var rib: float = bed + w.lift_at(p)
			var carried: bool = not is_inf(w._bridge8_approach_surface_y(p)) or w._on_bridge(p) >= 0 or w._on_span(p, 2.1, dir) or w.in_tunnel(p) or w._in_falls(p) or not is_nan(w.deck_top(p) if not w.dt_decks.is_empty() else NAN)
			# overhead
			var up := PhysicsRayQueryParameters3D.create(Vector3(p.x, rib + 3.0, p.y), Vector3(p.x, rib + 0.3, p.y))
			up.exclude = [me.get_rid()]
			up.hit_back_faces = true
			var hit := space.intersect_ray(up)
			if hit.is_empty():
				up = PhysicsRayQueryParameters3D.create(Vector3(p.x, rib + 0.3, p.y), Vector3(p.x, rib + 3.0, p.y))
				up.exclude = [me.get_rid()]
				up.hit_back_faces = true
				hit = space.intersect_ray(up)
			if not hit.is_empty() and not carried:
				if _name(hit).ends_with("/Terrain3D"):
					fails.buried.append([p, hit.position.y - rib, "terrain over the trail bed (surface_y under)", s[2]])
				else:
					fails.overhead.append([p, hit.position.y - rib, _name(hit), s[2]])
			# block
			if not carried:
				bq.transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y), Vector3.UP), Vector3(p.x, rib + 1.15, p.y))
				for h in space.intersect_shape(bq, 4):
					if h.rid == terrain_rid or _name(h).ends_with("/Terrain3D"): continue  # (steep ground beside: the slope test)
					fails.block.append([p, 0.0, _name(h), s[2]])
					break
			# snap
			if not carried:
				var g1: float = w.ground_y(p, true)
				var g2: float = w.ground_y(p, false, true, rib)
				if g1 - rib > 1.0 or g2 - rib > 1.0:
					fails.snap.append([p, maxf(g1, g2) - rib, "ground_y", s[2]])
			# cross-slope
			if not carried:
				var nrm := dir.orthogonal()
				# b41 TRAIL3: the trail's own surface (surface_y under: the raster, or what carries the trail there: the Paperclip
				# deck, a Falls district bench walk), not the raster alone
				var hl: float = w.surface_y(p + nrm * 2.0, true)
				var hr: float = w.surface_y(p - nrm * 2.0, true)
				var hc: float = w.surface_y(p, true)
				var sl := maxf(absf(hl - hr) / 4.0, maxf(absf(hl - hc), absf(hr - hc)) / 2.0 * 0.5)
				if sl > 0.04:
					var z := _zone(p)
					cats[z] = int(cats.get(z, 0)) + 1
					slopes.append([p, sl * 100.0, z, s[2]])
	var dump := arg("dump", "")  # b41 TRAIL3: every cross-slope sample as JSON [[x, z, pct, zone, line], ...]
	if dump != "":
		var f := FileAccess.open(dump, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(slopes.map(func(e): return [snappedf(e[0].x, 0.1), snappedf(e[0].y, 0.1), snappedf(e[1], 0.1), e[2], e[3]])))
	var bad := 0
	for k in fails:
		var cl := _cluster(fails[k])
		bad += cl.size()
		for e in cl:
			print("B40B FAIL %s line %d at (%.1f, %.1f) x%d: %+.2f m %s" % [k, e[3], e[0].x, e[0].y, e[4], e[1], e[2]])
	var sc := _cluster(slopes)
	sc.sort_custom(func(a, b): return a[4] > b[4])
	var free_slopes := 0
	for e in sc:
		if e[2] == "graded": free_slopes += e[4]
	for e in sc.slice(0, 40):
		print("B40B slope line %d at (%.1f, %.1f) x%d max %.0f%% zone=%s" % [e[3], e[0].x, e[0].y, e[4], e[1], e[2]])
	var ok := bad == 0 and (not strict or free_slopes == 0)
	print("B40B %s: %d samples (%d chunks, %.0f s); overhead %d, block %d, snap %d, buried %d clusters; cross-slope > 4%%: %d samples %s (graded-zone samples %d)" % [
		"PASS" if ok else "FAIL", tested, keys.size(), (Time.get_ticks_msec() - t0) / 1000.0, _cluster(fails.overhead).size(), _cluster(fails.block).size(),
		_cluster(fails.snap).size(), _cluster(fails.buried).size(), slopes.size(), JSON.stringify(cats), free_slopes])
	quit(0 if ok else 1)

func _name(h: Dictionary) -> String:
	var c = h.get("collider")
	if c is Node: return str(c.get_parent().name) + "/" + str(c.name)
	return "?"

# Neighbouring hits (within 6 m, same kind of thing) as one entry: [first p, worst value, name, line, count].
func _cluster(list: Array) -> Array:
	var out := []
	for e in list:
		var merged := false
		for o in out:
			if o[3] == e[3] and (o[5] as Vector2).distance_to(e[0]) < 6.0:
				o[5] = e[0]
				o[4] += 1
				if absf(e[1]) > absf(o[1]): o[1] = e[1]
				merged = true
				break
		if not merged:
			out.append([e[0], e[1], e[2], e[3], 1, e[0]])
	return out

# The zone path_grade.py leaves alone at p (its own owners), else "graded".
const PAPERCLIP := Vector2(1680.0, -625.0)
const WILLARD := Vector2(-1383.0, -1017.0)
const FIXED := [[Vector2(-1380.0, -976.0), 110.0], [Vector2(-22.0, -49.0), 110.0]]
func _zone(p: Vector2) -> String:
	if p.distance_to(PAPERCLIP) < 360.0: return "paperclip"
	for f in FIXED:
		if p.distance_to(f[0]) < f[1]: return "terrain_gd"
	if w._in_falls(p): return "falls"
	return "graded"
