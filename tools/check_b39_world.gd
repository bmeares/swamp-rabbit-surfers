extends SceneTree
# b39 WORLD checks (read-only; headless, a fresh build: headless never reads the launch caches).
#  1. Unity Park lawns (Bennett: "mostly open fields, some trees clustered by the river"): no synthetic tree (park
#     scatter, unity_landscape groves) stands on the open lawn of the Unity Park polygons (world_builder _park_mask /
#     _park_wooded: away from aerial crowns and the river bank band). City inventory trees (TreePlotter, the real young
#     plantings) are counted but allowed.
#  2. The Swamp Rabbit Trail from Falls Park to Unity Park (the DIFFICULTY ride): walked every 1 m along the trail graph's
#     shortest path; down rays at the centre and +-1.0 m must hit a walkable surface within 0.6 m of the trail's ribbon
#     height, the centre line has no step > 0.3 m between samples, and a rider-sized box (0.6 x 1.2 m, 0.35 m up) is
#     clear of any collider (props, posts, trunks, walls in the path).
# Run: XDG_DATA_HOME=$(mktemp -d) godot --headless --path game --fixed-fps 60 -s res://../tools/check_b39_world.gd [-- --only=unity|srt]
const FALLS := Vector2(-46.6, 171.8)
const UNITY := Vector2(-906.8, -480.1)
var host: Node
var w: Node
var space: PhysicsDirectSpaceState3D

func _initialize(): call_deferred("run")

func _wait_ring(xz: Vector2, secs := 25.0):
	var t := Time.get_ticks_msec() + secs * 1000.0
	for i in 10: await physics_frame
	while Time.get_ticks_msec() < t and w.ring_progress(xz, 60.0, false) < 1.0:
		await process_frame
	for i in 6: await physics_frame

func _near_cell(d: Dictionary, p: Vector2) -> bool:
	var c := Vector2i((p / 2.0).floor())
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			if d.has(c + Vector2i(dx, dz)): return true
	return false

func _unity() -> int:
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var inv := {}
	var b := FileAccess.get_file_as_bytes("res://data/trees_inventory.bin")
	for i in b.size() / 12:
		inv[Vector2i((Vector2(b.decode_float(i * 12), b.decode_float(i * 12 + 4)) / 2.0).floor())] = true  # nudged off roads by up to ~2 m
	var polys := []
	for poly in wj.parks:
		var pts := PackedVector2Array(poly.map(func(q): return Vector2(q[0], q[1])))
		var c := Vector2.ZERO
		for q in pts: c += q
		c /= pts.size()
		if c.distance_to(Vector2(-1100, -720)) < 300.0: polys.append(pts)
	var open_syn := 0
	var open_inv := 0
	var wooded := 0
	var worst := []
	for pts: PackedVector2Array in polys:
		var mask: Dictionary = w._park_mask(Array(pts), wj)
		for i in w.tree_spots.size():
			var p: Vector2 = w.tree_spots[i]
			if not Geometry2D.is_point_in_polygon(p, pts): continue
			if w._park_wooded(p, mask):
				wooded += 1
			elif _near_cell(inv, p):
				open_inv += 1
			else:
				open_syn += 1
				if worst.size() < 8: worst.append("%s %s" % [p, w.tree_species[i]])
	var ok := open_syn == 0 and polys.size() >= 2
	print("B39W UNITY %s: %d park polygons; trees on open lawn: %d synthetic, %d city inventory (young plantings); %d in groves / the bank band %s" % [
		"PASS" if ok else "FAIL", polys.size(), open_syn, open_inv, wooded, worst])
	return 0 if ok else 1

# shortest path over the trail polylines (vertices within 2.5 m are joined)
func _srt_path() -> PackedVector2Array:
	var wj: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var pts := PackedVector2Array()
	var adj := []
	var cell := {}
	for line in wj.trail:
		var prev := -1
		for q in line:
			var p := Vector2(q[0], q[1])
			var k := Vector2i((p / 2.5).floor())
			var id := -1
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					for j: int in cell.get(k + Vector2i(dx, dz), []):
						if pts[j].distance_to(p) < 2.5: id = j
			if id < 0:
				id = pts.size()
				pts.append(p)
				adj.append([])
				cell.get_or_add(k, []).append(id)
			if prev >= 0 and prev != id:
				adj[prev].append(id)
				adj[id].append(prev)
			prev = id
	var near := func(q: Vector2) -> int:
		var best := 0
		for i in pts.size():
			if pts[i].distance_squared_to(q) < pts[best].distance_squared_to(q): best = i
		return best
	var a: int = near.call(FALLS)
	var z: int = near.call(UNITY)
	var dist := {a: 0.0}
	var from := {}
	var open := [a]
	while not open.is_empty():
		var bi := 0
		for i in open.size():
			if dist[open[i]] < dist[open[bi]]: bi = i
		var u: int = open.pop_at(bi)
		if u == z: break
		for v: int in adj[u]:
			var nd: float = dist[u] + pts[u].distance_to(pts[v])
			if nd < dist.get(v, INF):
				dist[v] = nd
				from[v] = u
				open.append(v)
	var path := PackedVector2Array()
	var c := z
	while c != a and from.has(c):
		path.insert(0, pts[c])
		c = from[c]
	path.insert(0, pts[a])
	return path

func _railed(p: Vector2, dir: Vector2, y: float) -> bool:  # a rail collider across the way from p toward dir (to 4 m)
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, y + 0.6, p.y), Vector3(p.x + dir.x * 4.0, y + 0.6, p.y + dir.y * 4.0))
	q.exclude = [host.me().get_rid()]
	var h := space.intersect_ray(q)
	return not h.is_empty() and _nm(h).contains("srt_bank_rails")

func _nm(h: Dictionary) -> String:
	var c = h.get("collider")
	return str(c.get_path()).get_slice("World/", 1) if c is Node else str(c)

func _down(p: Vector2, top: float) -> Dictionary:
	# a hair off the sample: a ray exactly on a Terrain3D collision cell edge (x = -16.0) can miss both shapes
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x + 0.013, top, p.y + 0.017), Vector3(p.x + 0.013, top - 8.0, p.y + 0.017))
	q.exclude = [host.me().get_rid()]
	return space.intersect_ray(q)

func _srt() -> int:
	var path := _srt_path()
	var total := 0.0
	for i in path.size() - 1: total += path[i].distance_to(path[i + 1])
	print("B39W SRT path: %d vertices, %.0f m from %s to %s" % [path.size(), total, path[0], path[path.size() - 1]])
	if total < 800.0:
		print("B39W SRT FAIL: no trail path Falls -> Unity")
		return 1
	var box := BoxShape3D.new()
	box.size = Vector3(0.6, 1.2, 0.6)
	var issues := []
	var holes := 0
	var railed := 0
	var steps := 0
	var blocked := 0
	var n := 0
	var last_y := NAN
	var last_load := Vector2(INF, INF)
	for i in path.size() - 1:
		var a := path[i]
		var b := path[i + 1]
		var L := a.distance_to(b)
		var d := (b - a) / maxf(L, 0.001)
		var nrm := Vector2(-d.y, d.x)
		var s := 0.0
		while s < L:
			var p := a + d * s
			s += 1.0
			if p.distance_to(last_load) > 120.0:
				await host.teleport(host.ground(p), false)
				host.me().set_physics_process(false)
				await _wait_ring(p)
				last_load = p
			n += 1
			var ry: float = w.surface_y(p, true)
			var top := ry + 3.0
			var h := _down(p, top)
			if h.is_empty() or absf(h.position.y - ry) > 0.6:
				# a deck over the trail (a bridge it passes under) returns the deck: try from just above the ribbon
				h = _down(p, ry + 1.5)
			if not h.is_empty() and _nm(h).contains("falls_tier_concrete") and h.position.y - ry < 1.3:
				pass  # the Falls district's own SRT slab (falls_district._tier_srt), level above the raster's ribbon
			elif h.is_empty() or absf(h.position.y - ry) > 0.6:
				holes += 1
				if issues.size() < 60: issues.append("hole/offset at %s ribbon %.2f hit %s" % [p, ry, "none" if h.is_empty() else "%.2f %s" % [h.position.y, _nm(h)]])
				last_y = NAN
				continue
			var y: float = h.position.y
			for side in [-1.0, 1.0]:
				var hs := _down(p + nrm * side, y + 1.5)
				if not hs.is_empty() and hs.position.y < y - 0.35 and _railed(p, nrm * side, y):
					railed += 1
					continue
				if hs.is_empty() or absf(hs.position.y - y) > 0.35:
					holes += 1
					if issues.size() < 60: issues.append("edge %+.0f at %s: %s" % [side, p, "none" if hs.is_empty() else "%.2f %s vs %.2f %s (ribbon %.2f)" % [hs.position.y, _nm(hs), y, _nm(h), ry]])
			if not is_nan(last_y) and absf(y - last_y) > 0.3:
				steps += 1
				if issues.size() < 60: issues.append("step %.2f m at %s on %s (ribbon %.2f)" % [y - last_y, p, _nm(h), ry])
			last_y = y
			var sq := PhysicsShapeQueryParameters3D.new()
			sq.shape = box
			sq.transform = Transform3D(Basis(Vector3.UP, atan2(d.x, d.y)), Vector3(p.x, y + 0.35 + 0.6, p.y))
			sq.exclude = [host.me().get_rid()]
			var hits := space.intersect_shape(sq, 4)
			if not hits.is_empty():
				blocked += 1
				if issues.size() < 60: issues.append("blocked at %s by %s" % [p, hits.map(func(x): return str(x.collider.name) if x.collider else "?")])
	for line in issues: print("B39W SRT  ", line)
	var ok := holes == 0 and steps == 0 and blocked == 0
	# b39: river-side bank drops are railed (world_builder._srt_bank_rails): an edge sample with a rail collider within
	# 1.5 m of the drop side does not let a rider off the bank
	print("B39W SRT %s: %d samples, %d holes/edges (%d railed), %d steps, %d blocked; bank rails %s" % ["PASS" if ok else "FAIL", n, holes, railed, steps, blocked, w.stats.get("srt_bank_rails", 0)])
	return 0 if ok else 1

func run():
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="): only = a.trim_prefix("--only=")
	load("res://world/env.gd").save_quality("High")
	host = load("res://main.tscn").instantiate()
	root.add_child(host)
	await process_frame
	host._offline()
	await process_frame
	if host.menus.title_ui: host.menus.hide_title()
	host.content.zones_enabled = false
	w = host.get_node("World")
	space = root.get_world_3d().direct_space_state
	var t := Time.get_ticks_msec() + 240000
	while not host.world_ready and Time.get_ticks_msec() < t: await process_frame
	var fails := 0
	if only == "" or only == "unity": fails += _unity()
	if only == "" or only == "srt": fails += await _srt()
	print("B39W %s" % ("PASS" if fails == 0 else "FAIL"))
	quit(1 if fails else 0)
