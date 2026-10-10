# b48 probe: N Main / N Academy junction ground layers and the (385, -977) building slot.
# For every 0.5 m point in a box round the junction: every drawn ground triangle over it (a downward ray through all
# ribbon meshes); reports points where the top two surfaces lie within 1.2 cm (visible z-fight / doubled surface) and
# carriageway points with no surface. Then the slot audit between the buildings near (385, -977).
#   cd game && XDG_DATA_HOME=$(mktemp -d) godot --headless --path . -s res://../tools/probe_b48_junction.gd
extends SceneTree

const J := Vector2(453.5, -1299.4)
const R := 34.0
const STEP := 0.5
const OFF := Vector2(0.137, 0.291)  # off the grid: a point on a shared triangle edge would count twice

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var w: Node3D = load("res://world/world_builder.gd").new()
	w.force_quality = "Low"
	root.add_child(w)
	await process_frame
	var keys := []
	for off in [Vector2(-R, -R), Vector2(R, R), Vector2(-R, R), Vector2(R, -R)]:
		var k: Vector2i = w._tkey(J + off)
		if not keys.has(k): keys.append(k)
	for k in keys:
		if not w._built.has(k): w._build_tile(k)
	var kinds: Array = w.STREET_KINDS
	var box := Rect2(J - Vector2(R, R), Vector2(R, R) * 2.0)
	var pts := {}  # Vector2i -> [[y, layer]]
	for k in keys:
		var tile: Node3D = w.tiles.get(k)
		if tile == null: continue
		for node in tile.get_children():
			if not node is MeshInstance3D or node.mesh == null or not node.visible: continue
			var nm := str(node.name)
			var kind: String = w.kind_of(nm)
			if kind in ["buildings", "water"]: continue
			var xf: Transform3D = (node as Node3D).global_transform
			for si in node.mesh.get_surface_count():
				var arr: Array = node.mesh.surface_get_arrays(si)
				var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				var cs = arr[Mesh.ARRAY_COLOR]
				var idx = arr[Mesh.ARRAY_INDEX]
				var indexed: bool = idx != null and idx.size() > 0
				var nt: int = (idx.size() if indexed else vs.size()) / 3
				for t in nt:
					var i0: int = idx[t * 3] if indexed else t * 3
					var i1: int = idx[t * 3 + 1] if indexed else t * 3 + 1
					var i2: int = idx[t * 3 + 2] if indexed else t * 3 + 2
					var a: Vector3 = xf * vs[i0]
					var b: Vector3 = xf * vs[i1]
					var c: Vector3 = xf * vs[i2]
					var tr := Rect2(Vector2(a.x, a.z), Vector2.ZERO).expand(Vector2(b.x, b.z)).expand(Vector2(c.x, c.z))
					if not tr.intersects(box): continue
					var g := (b - a).cross(c - a)
					if g.length_squared() < 1e-6 or absf(g.normalized().y) < 0.7: continue
					var layer := nm
					if kind == "streets" and cs != null and cs.size() > i0:
						var ki := int(round(cs[i0].a * 255.0))
						layer = kinds[ki] if ki >= 0 and ki < kinds.size() else "streets?%d" % ki
					elif kind != "streets":
						layer = kind
					var tri := PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)])
					var ix0 := ceili((maxf(tr.position.x, box.position.x) - OFF.x) / STEP)
					var ix1 := floori((minf(tr.end.x, box.end.x) - OFF.x) / STEP)
					var iz0 := ceili((maxf(tr.position.y, box.position.y) - OFF.y) / STEP)
					var iz1 := floori((minf(tr.end.y, box.end.y) - OFF.y) / STEP)
					for ix in range(ix0, ix1 + 1):
						for iz in range(iz0, iz1 + 1):
							var p := Vector2(ix, iz) * STEP + OFF
							if Geometry2D.is_point_in_polygon(p, tri):
								var n := g
								var y := a.y - (n.x * (p.x - a.x) + n.z * (p.y - a.z)) / n.y
								pts.get_or_add(Vector2i(ix, iz), []).append([y, layer])
	var fights := {}
	var n_fight := 0
	var n_pts := 0
	var holes := 0
	var tops := {}
	var stacked := {}  # any two neighbouring layers within 1.2 cm, hidden or not (the audit's measure)
	var npx := int(2.0 * R / STEP) + 1
	var img := Image.create(npx, npx, false, Image.FORMAT_RGB8)
	var pal := {"junction": Color(0.15, 0.15, 0.15), "main_st": Color(0.35, 0.35, 0.45), "roads_trunk": Color(0.2, 0.3, 0.6), "roads_tertiary": Color(0.5, 0.3, 0.6),
		"main_walk": Color(0.8, 0.6, 0.4), "sidewalk": Color(0.75, 0.75, 0.7), "crosswalk": Color(1, 1, 1), "bulbout": Color(0.9, 0.8, 0.3)}
	for ix in range(ceili((box.position.x - OFF.x) / STEP), floori((box.end.x - OFF.x) / STEP) + 1):
		for iz in range(ceili((box.position.y - OFF.y) / STEP), floori((box.end.y - OFF.y) / STEP) + 1):
			var p := Vector2(ix, iz) * STEP + OFF
			var l: Array = pts.get(Vector2i(ix, iz), [])
			var ty: float = w.terrain.height(p.x, p.y)
			l = l.filter(func(e): return e[0] > ty - 0.5)  # drapes, not some deck far below
			if w.in_carriageway(p):
				n_pts += 1
				if l.is_empty() or l.all(func(e): return e[0] < ty - 0.005):
					holes += 1
					if holes <= 5: print("HOLE at ", p)
			var px := Vector2i(int((p.x - box.position.x) / STEP), int((p.y - box.position.y) / STEP))
			if l.size() < 2:
				if l.size() == 1:
					tops[l[0][1]] = tops.get(l[0][1], 0) + 1
					if px.x < npx and px.y < npx: img.set_pixelv(px, pal.get(l[0][1], Color(0.2, 0.6, 0.2)))
				continue
			l.sort_custom(func(a, b): return a[0] > b[0])
			for si in l.size() - 1:
				if l[si][0] - l[si + 1][0] < 0.012:
					var sk := "%s|%s" % [l[si][1], l[si + 1][1]]
					stacked[sk] = stacked.get(sk, 0) + 1
			tops[l[0][1]] = tops.get(l[0][1], 0) + 1
			if px.x < npx and px.y < npx:
				img.set_pixelv(px, Color(1, 0, 0) if l[0][0] - l[1][0] < 0.012 else pal.get(l[0][1], Color(0.2, 0.6, 0.2)))
			if l[0][0] - l[1][0] < 0.012:
				n_fight += 1
				var key := "%s|%s" % [l[0][1], l[1][1]]
				var e: Array = fights.get_or_add(key, [0, p])
				e[0] += 1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--img="):
			img.resize(npx * 4, npx * 4, Image.INTERPOLATE_NEAREST)
			img.save_png(a.trim_prefix("--img="))
	print("JUNCTION (%.1f, %.1f) r %.0f: %d carriageway points, %d holes; top layers %s" % [J.x, J.y, R, n_pts, holes, JSON.stringify(tops)])
	print("JUNCTION stacked coplanar pairs (any depth, 0.25 m2 each): %s" % JSON.stringify(stacked))
	print("JUNCTION visible z-fight points (top two within 1.2 cm, 0.25 m2 each): %d  %s" % [n_fight, JSON.stringify(fights)])
	# the slot
	var A = load("res://../tools/geometry_audit.gd").new()
	A.setup(w)
	var near := Rect2(Vector2(385, -977) - Vector2(60, 60), Vector2(120, 120))
	A.collect(func(r: Rect2, poly: PackedVector2Array) -> bool: return r.intersects(near))
	A.pairs()
	var slots := 0
	for f in A.findings:
		if f.kind in ["slot", "slit", "overlap", "inside", "zfight_wall"] and Vector2(f.at[0], f.at[1]).distance_to(Vector2(385, -977)) < 30.0:
			print("SLOT-AREA ", f.kind, " ", f.at, " ", f.ids, " ", f.detail)
			if f.kind == "slot": slots += 1
	print("SLOT (385, -977): %d wedge slots within 30 m" % slots)
	quit(0)
