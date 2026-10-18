# b47 GEOMETRY: which City massing wall triangles each hero facade skin covers (data/hero_massing_cull.json). The world
# drops them from the massing it draws under a skin (world_builder._dt_hero_inset), so the massing can neither z-fight
# with the skin's wall nor stand in front of its recessed windows / arcades (tools/audit_geometry.gd skin_zfight,
# skin_poke). A massing wall triangle is covered when, at 3 of its 4 sample points, a ray out of it along its normal
# meets a skin face within REACH, or a ray into it meets, within BEHIND, a skin facade facing the same way. Rerun after a hero skin or a City massing glb changes:
#   cd game && godot --headless --path . -s res://../tools/bake_hero_massing_cull.gd -- --write
# Limit a refresh to named facade ids with --only=id,id; other records are retained.
extends SceneTree

const OUT := "res://data/hero_massing_cull.json"
const REACH := 2.5   # a skin face this far in front of a massing wall covers it
const BEHIND := 1.5  # a skin facade facing the same way this far behind a massing wall: the massing stands proud of it

func _initialize() -> void:
	var args:=OS.get_cmdline_user_args()
	if "--write" not in args and OS.get_environment("SRS_ALLOW_DATA_WRITE")!="1":
		push_error("Generator requires --write; see docs/TESTING.md"); quit(3); return
	var only:=PackedStringArray()
	for arg in args:
		if arg.begins_with("--only="): only=arg.trim_prefix("--only=").split(",")
	var w: Node3D = load("res://world/world_builder.gd").new()
	w._dt_load()
	var out := {"version": 1, "reach_m": REACH, "massings": {}}
	if not only.is_empty() and FileAccess.file_exists(OUT):
		out=JSON.parse_string(FileAccess.get_file_as_string(OUT))
	var total := 0
	for b in w.dt_list:
		if not w.dt_hero_skins.has(b.slug) or b.slug == "dt_p0051_m0087": continue
		if not only.is_empty() and not w.dt_hero_skins[b.slug].any(func(h): return h.id in only): continue
		var skin_tris := []
		for hero in w.dt_hero_skins[b.slug]:
			if hero.style == "curtain": continue
			var sk: Node3D = load(hero.model).instantiate()
			skin_tris.append_array(_tris(sk))
			sk.free()
		if skin_tris.is_empty(): continue
		var grid := {}
		for i in skin_tris.size():
			var t: Array = skin_tris[i]
			var r := Rect2(Vector2(t[0].x, t[0].z), Vector2.ZERO).expand(Vector2(t[1].x, t[1].z)).expand(Vector2(t[2].x, t[2].z))
			for x in range(floori(r.position.x / 4.0), floori(r.end.x / 4.0) + 1):
				for z in range(floori(r.position.y / 4.0), floori(r.end.y / 4.0) + 1):
					grid.get_or_add(Vector2i(x, z), []).append(i)
		for path in [b.path, b.lod1]:
			out.massings.erase(path)
			var host: Node3D = load(path).instantiate()
			var drops := {}
			for mi: MeshInstance3D in host.find_children("*", "MeshInstance3D", true, false):
				var xf := _xf(host, mi)
				for si in mi.mesh.get_surface_count():
					var arr: Array = mi.mesh.surface_get_arrays(si)
					var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
					var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
					var idx = arr[Mesh.ARRAY_INDEX]
					var indexed: bool = idx != null and idx.size() > 0
					var nt: int = (idx.size() if indexed else vs.size()) / 3
					var list := PackedInt32Array()
					for t in nt:
						var ii := [idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]] if indexed else [t * 3, t * 3 + 1, t * 3 + 2]
						var a: Vector3 = xf * vs[ii[0]]
						var bb: Vector3 = xf * vs[ii[1]]
						var c: Vector3 = xf * vs[ii[2]]
						var n: Vector3 = (xf.basis * (ns[ii[0]] + ns[ii[1]] + ns[ii[2]])).normalized()
						if absf(n.y) > 0.5: continue
						var cc := (a + bb + c) / 3.0
						var hits := 0
						for p: Vector3 in [cc, cc.lerp(a, 0.6), cc.lerp(bb, 0.6), cc.lerp(c, 0.6)]:
							if _covered(p + n * 0.01, n, skin_tris, grid, REACH, false) or _covered(p - n * 0.01, -n, skin_tris, grid, BEHIND, true): hits += 1
						if hits >= 3: list.append(t)
					if not list.is_empty():
						drops["%s:%d" % [host.get_path_to(mi), si]] = Array(list)
						total += list.size()
			host.free()
			if not drops.is_empty():
				out.massings[path] = drops
			print("HERO CULL %s %s: %d triangles" % [b.slug, path.get_file(), drops.values().reduce(func(s, l): return s + l.size(), 0)])
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "", false))
	f.close()
	print("HERO CULL wrote %s: %d triangles" % [OUT, total])
	w.free()
	quit(0)

func _xf(host: Node, n: Node) -> Transform3D:
	var xf := Transform3D()
	var up: Node = n
	while up != host and up is Node3D:
		xf = (up as Node3D).transform * xf
		up = up.get_parent()
	return xf

func _tris(node: Node3D) -> Array:  # host-local triangles (skins are added at the massing's origin)
	var out := []
	var mis: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D: mis.push_front(node)
	for mi: MeshInstance3D in mis:
		var xf := node.transform * _xf(node, mi)  # the skin root sits at the massing's origin (world_builder._dt_hero_add)
		for si in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx = arr[Mesh.ARRAY_INDEX]
			var indexed: bool = idx != null and idx.size() > 0
			var nt: int = (idx.size() if indexed else vs.size()) / 3
			for t in nt:
				var ii := [idx[t * 3], idx[t * 3 + 1], idx[t * 3 + 2]] if indexed else [t * 3, t * 3 + 1, t * 3 + 2]
				out.append([xf * vs[ii[0]], xf * vs[ii[1]], xf * vs[ii[2]]])
	return out

func _covered(p: Vector3, n: Vector3, tris: Array, grid: Dictionary, reach: float, facing: bool) -> bool:
	var seen := {}
	for s in 3:
		var q := p + n * (reach * s / 2.0)
		for i in grid.get(Vector2i(floori(q.x / 4.0), floori(q.z / 4.0)), []):
			if seen.has(i): continue
			seen[i] = true
			var t: Array = tris[i]
			if facing and ((t[2] - t[0]).cross(t[1] - t[0])).normalized().dot(-n) < 0.9: continue  # front (clockwise) normal along the wall's
			var hit = Geometry3D.ray_intersects_triangle(p, n, t[0], t[1], t[2])
			if hit != null and (hit - p).dot(n) <= reach: return true
	return false
