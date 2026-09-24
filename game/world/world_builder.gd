@tool
# Builds the city from res://data/world.json + landmarks.json at runtime (and in the editor for preview).
# ponytail: rebuilds every launch (~seconds); bake to world.tscn with PackedScene.pack() if startup gets slow.
extends Node3D

const ROAD_W = {"motorway": 14.0, "trunk": 12.0, "primary": 10.0, "secondary": 9.0, "tertiary": 8.0,
	"residential": 6.0, "unclassified": 6.0, "living_street": 5.0, "pedestrian": 4.0, "cycleway": 3.0}
const COL = {"road": Color("#343D44"), "trail": Color("#C07A45"), "river": Color("#43868A"),
	"park": Color("#659751"), "water": Color("#285B63"), "ground": Color("#A3BC64"), "landmark": Color("#DFA63D")}
const WALLS = [Color("#A65341"), Color("#D9B78C"), Color("#ADAFA7"), Color("#E8E5D7"), Color("#CA7852")]
const FLOOR_H = 3.2
const KIT = "res://assets/models/buildings/storefront_%s.glb"
const MAIN = ["North Main Street", "South Main Street"]
const CROSS = ["primary", "secondary", "tertiary", "residential"]
const FRONT_DIST = 16.0   # edge midpoint to Main St centerline, m
const DOWNTOWN_Z = -3000.0
const FALLS_HALF = Vector2(62, 40)  # falls_park.glb footprint 124 x 80 m (Codex manifest)
const TREES = ["tree_oak", "tree_pine", "tree_crepe_myrtle"]
const NATURE = "res://assets/models/nature/%s.glb"
const PROPS = "res://assets/models/props/%s.glb"
const CAP = 30000                   # nature instance cap
const CELL = 32.0                   # spatial hash cell, m
const MILE = 1609.0
const TILE = 256.0                  # world chunk size, m
const RANGE = {"roads": 900.0, "buildings": 900.0, "houses": 400.0, "trees": 500.0, "props": 250.0, "grass": 120.0}
# MultiMesh cell per category: visibility range is measured to the cell's AABB center, so cells must be
# small next to the range (grass 120 m needs 64 m cells, not 256 m tiles).
const CELLS = {"buildings": 256.0, "houses": 256.0, "trees": 256.0, "props": 128.0, "grass": 64.0}
const COLLIDE_RANGE = 300.0
const BLD = "res://assets/models/buildings/%s.glb"
# mill kit footprints (X along the row, Z depth) and heights, from blender/asset_manifest.json
const MILL = {"mill_wing_24m": Vector3(24, 8, 12), "mill_wing_12m": Vector3(12, 8, 12),
	"mill_smokestack": Vector3(4, 28, 4), "mill_water_tower": Vector3(7, 18.3, 7)}
# house shells (w, h, d) from the manifest; porch projects 2.55 m beyond the shell front (-Z)
const HOUSE = {"house_small": Vector3(6, 6.05, 8), "house_medium": Vector3(10, 9.05, 10), "house_mill_village": Vector3(4, 6.05, 12)}
const PORCH = 2.55
const HOUSE_TYPES = ["house", "residential", "detached"]

var landmarks := {}  # id -> Node3D, read by main for mini-games/shop
var server := false  # dedicated server: skip glb landmarks + MultiMesh visuals, keep geometry/collision
var kit := {}        # storefront id -> Array[Transform3D]
var stats := {}
var falls = null     # Transform3D of falls_park (shared origin with liberty_bridge) when its glb exists
var nature := {}     # nature id -> Array[Transform3D]
var props := {}      # prop id -> Array[Transform3D]
var seg_grid := {}   # Vector2i -> [[a, b, clearance, is_trail]] roads + trail
var bld_grid := {}   # Vector2i -> [PackedVector2Array] building footprints
var bld_spots := PackedVector2Array()  # one point 2 m outside each footprint (delivery targets)
var rng := RandomNumberGenerator.new()
var sts := {}          # "kind|x|y" -> [SurfaceTool, Color, vcol, kind, tile]
var tiles := {}        # Vector2i -> Node3D
var tile_bodies := {}  # Vector2i -> StaticBody3D; in the tree only near a rider
var _collide_t := 1.0
var lm_rects := []   # [Transform3D, Rect2 local xz] of landmark glbs; OSM boxes under them are dropped
var mills := []      # mill landmark positions (Vector2)
var mill_done := {}  # mill landmark id -> wings placed
var kits := {}       # mill + house module id -> Array[Transform3D]

func _ready():
	build()

func build():
	for c in get_children():
		c.free()
	nature.clear(); props.clear(); bld_spots.clear(); kit.clear(); seg_grid.clear(); bld_grid.clear(); stats.clear()
	sts.clear(); tiles.clear(); tile_bodies.clear(); lm_rects.clear(); mills.clear(); mill_done.clear(); kits.clear()
	var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
	var lms: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json"))
	for lm in lms:
		if lm.id == "falls_park" and ResourceLoader.exists(lm.model):
			falls = _lm_xf(lm)
		if lm.get("mill"):
			mills.append(Vector2(lm.x, lm.z))
		if ResourceLoader.exists(lm.model) and not lm.get("statue"):
			var inst: Node3D = load(lm.model).instantiate()
			var r := Rect2()
			for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				var a := m.get_aabb()
				r = r.merge(Rect2(a.position.x, a.position.z, a.size.x, a.size.z)) if r.has_area() else Rect2(a.position.x, a.position.z, a.size.x, a.size.z)
			inst.free()
			if r.get_area() > 100:
				lm_rects.append([_lm_xf(lm), r])
	_ground()
	for cls in ROAD_W:
		var lines: Array = w.roads.filter(func(r): return r["class"] == cls).map(func(r): return r.pts)
		_ribbons("roads_" + cls, lines, ROAD_W[cls], 0.05, COL.road)
		for l in lines:
			_index_line(l, maxf(3.0, ROAD_W[cls] / 2 + 1))
	_ribbons("trail", w.trail, 4.0, 0.08, COL.trail)
	for l in w.trail:
		_index_line(l, 3.0)
	_ribbons("river", w.river, 14.0, 0.03, COL.river, true)
	var parks: Array = w.parks.filter(func(p): return not _in_falls(_centroid(p)))
	_polys("parks", parks, 0.02, COL.park)
	_polys("water", w.water.filter(func(p): return not _in_falls(_centroid(p))), 0.03, COL.water)
	var blds: Array = w.buildings.filter(func(b): return not _in_falls(_centroid(b.pts)) and not _under_landmark(_centroid(b.pts)))
	for bl in blds:
		var fp := PackedVector2Array(bl.pts.map(_v2))
		_index_poly(fp)
		var c := _centroid(bl.pts)
		bld_spots.append(fp[0] + (fp[0] - c).normalized() * 2.0)
	blds = _mills(blds, lms)
	_buildings(blds, w.roads)
	_commit()
	_storefronts()
	for id in kits:
		_multimesh(id, BLD % id, kits[id], "houses" if id.begins_with("house") else "buildings")  # houses: 4.7M tris, 400 m
	stats.houses = kits.keys().filter(func(k): return k.begins_with("house")).map(func(k): return "%s=%d" % [k, kits[k].size()])
	stats.mill_modules = kits.keys().filter(func(k): return k.begins_with("mill")).map(func(k): return "%s=%d" % [k, kits[k].size()])
	_scatter(parks, w.trail)
	_furniture(w)
	_landmarks()

# --- tiles ------------------------------------------------------------------------------

func _tkey(p: Vector2, size := TILE) -> Vector2i:
	return Vector2i(floori(p.x / size), floori(p.y / size))

func _tile(k: Vector2i) -> Node3D:
	if not tiles.has(k):
		var t := Node3D.new()
		t.name = "tile_%d_%d" % [k.x, k.y]
		add_child(t)
		tiles[k] = t
	return tiles[k]

func _body(p: Vector3) -> StaticBody3D:
	var k := _tkey(Vector2(p.x, p.z))
	if not tile_bodies.has(k):
		tile_bodies[k] = StaticBody3D.new()
		tile_bodies[k].name = "colliders"
	return tile_bodies[k]

func _collide(shape: Shape3D, xf: Transform3D):
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = xf
	_body(xf.origin).add_child(cs)

func _st(kind: String, p: Vector2, c: Color, vcol := false) -> SurfaceTool:
	var k := _tkey(p)
	var key := "%s|%d|%d" % [kind, k.x, k.y]
	if not sts.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		sts[key] = [st, c, vcol, kind, k]
	return sts[key][0]

# One mesh per (kind, tile); buildings also give the tile its trimesh collider.
func _commit():
	for key in sts:
		var e: Array = sts[key]
		var st: SurfaceTool = e[0]
		if e[3] == "buildings":
			st.generate_normals()
		var m := MeshInstance3D.new()
		m.name = "%s_%d_%d" % [e[3], e[4].x, e[4].y]
		m.mesh = st.commit()
		m.material_override = _mat(e[1], e[2])
		m.visibility_range_end = RANGE.buildings if e[3] == "buildings" else RANGE.roads
		_tile(e[4]).add_child(m)
		if e[3] == "buildings":
			var cs := CollisionShape3D.new()
			cs.shape = m.mesh.create_trimesh_shape()
			_body(Vector3((e[4].x + 0.5) * TILE, 0, (e[4].y + 0.5) * TILE)).add_child(cs)
	sts.clear()

# Every second: tile colliders in the tree only within 300 m of a rider (group "collide_focus").
func _physics_process(dt):
	if Engine.is_editor_hint():
		return
	_collide_t += dt
	if _collide_t < 1.0:
		return
	_collide_t = 0.0
	update_colliders(get_tree().get_nodes_in_group("collide_focus").map(func(n): return n.global_position))

func update_colliders(focus: Array):
	var on := 0
	for k: Vector2i in tile_bodies:
		var r := Rect2(Vector2(k) * TILE, Vector2.ONE * TILE)
		var near := false
		for f: Vector3 in focus:
			var p := Vector2(f.x, f.z)
			near = near or p.distance_to(p.clamp(r.position, r.end)) < COLLIDE_RANGE
		var b: StaticBody3D = tile_bodies[k]
		if near and b.get_parent() == null:
			_tile(k).add_child(b)
		elif not near and b.get_parent() != null:
			b.get_parent().remove_child(b)
		on += int(near)
	stats.collider_tiles_on = on

func _exit_tree():
	for b in tile_bodies.values():
		if b.get_parent() == null:
			b.free()

func _under_landmark(p: Vector2) -> bool:
	for e in lm_rects:
		var l: Vector3 = e[0].affine_inverse() * Vector3(p.x, 0, p.y)
		if e[1].has_point(Vector2(l.x, l.z)):
			return true
	return false

func _area(pts: PackedVector2Array) -> float:
	var a := 0.0
	for i in pts.size():
		a += pts[i].cross(pts[(i + 1) % pts.size()])
	return absf(a) / 2

# Unit vector from c toward the nearest road, perpendicular to that road (so kits align with the street).
func _road_dir(c: Vector2) -> Vector2:
	var best := INF
	var out := Vector2(0, -1)
	var k := _cell(c)
	for dx in range(-3, 4):
		for dy in range(-3, 4):
			for sg in seg_grid.get(k + Vector2i(dx, dy), []):
				if sg[3]:
					continue
				var cp := Geometry2D.get_closest_point_to_segment(c, sg[0], sg[1])
				if c.distance_to(cp) < best:
					best = c.distance_to(cp)
					var n: Vector2 = (sg[1] - sg[0]).orthogonal().normalized()
					out = n if n.dot(cp - c) >= 0 else -n
	return out

func _kit(id: String, xf: Transform3D, box: Vector3):
	kits.get_or_add(id, []).append(xf)
	var bs := BoxShape3D.new()
	bs.size = box
	_collide(bs, xf * Transform3D(Basis(), Vector3(0, box.y / 2, 0)))

func _front_xf(at: Vector2, front: Vector2) -> Transform3D:
	var z := -Vector3(front.x, 0, front.y)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(at.x, 0, at.y))

# Mills: largest footprint >= 1000 m2 (not a house/church) within 150 m of each mill landmark becomes
# rows of wings parallel to its longest edge, front row on the road side, fronts (-Z) toward the road;
# smokestack + water tower just outside the two back corners. That footprint gets no extruded box.
func _mills(blds: Array, lms: Array) -> Array:
	if not ResourceLoader.exists(BLD % "mill_wing_24m"):
		return blds
	var used := {}
	for lm in lms:
		if not lm.get("mill"):
			continue
		var best := -1
		var best_a := 1000.0
		for i in blds.size():
			var b: Dictionary = blds[i]
			if used.has(i) or b.get("type", "") in HOUSE_TYPES + ["church", "apartments", "garage"]:
				continue
			var fp := PackedVector2Array(b.pts.map(_v2))
			var a := _area(fp)
			if a >= best_a and _centroid(b.pts).distance_to(Vector2(lm.x, lm.z)) < 150:
				best = i
				best_a = a
		if best < 0:
			continue
		used[best] = true
		mill_done[lm.id] = _mill_lot(PackedVector2Array(blds[best].pts.map(_v2)))
	var keep := []
	for i in blds.size():
		if not used.has(i):
			keep.append(blds[i])
	return keep

func _mill_lot(pts: PackedVector2Array) -> int:
	var c := _centroid(Array(pts))
	var e := Vector2.RIGHT
	var longest := 0.0
	for i in pts.size():
		var d := pts[(i + 1) % pts.size()] - pts[i]
		if d.length() > longest:
			longest = d.length()
			e = d.normalized()
	var n := e.orthogonal()
	n = n if n.dot(_road_dir(c)) >= 0 else -n  # rows face the road side
	var u0 := INF; var u1 := -INF; var v0 := INF; var v1 := -INF
	for p in pts:
		u0 = minf(u0, (p - c).dot(e)); u1 = maxf(u1, (p - c).dot(e))
		v0 = minf(v0, (p - c).dot(n)); v1 = maxf(v1, (p - c).dot(n))
	var wings := 0
	var v := v1 - 6.0
	while v >= v0 + 6.0 - 3.0 or wings == 0 and v > v0 - 6.0:
		var u := u0
		while u + 12.0 <= u1 + 2.0:
			var id := "mill_wing_24m" if u + 24.0 <= u1 + 2.0 else "mill_wing_12m"
			var half: float = MILL[id].x / 2
			var at := c + e * (u + half) + n * v
			if Geometry2D.is_point_in_polygon(at, pts):
				_kit(id, _front_xf(at, n), MILL[id])
				wings += 1
			u += MILL[id].x
		v -= 12.0
	_kit("mill_smokestack", _front_xf(c + e * (u0 - 3.0) + n * (v0 - 3.0), n), MILL.mill_smokestack)
	_kit("mill_water_tower", _front_xf(c + e * (u1 + 4.5) + n * (v0 - 4.5), n), MILL.mill_water_tower)
	return wings

# Houses: residential-looking hub footprints away from Main St storefronts. Variant by area / mill
# proximity, 50% alt palette, front toward the nearest road, centered, shifted back so the porch line
# stays inside the street edge (max 3 m). Returns true if placed (then no box).
func _house(bld: Dictionary, pts: PackedVector2Array, fronts: Array, alt: bool) -> bool:
	if not bld.get("hub") or not ResourceLoader.exists(BLD % "house_small"):
		return false
	var a := _area(pts)
	var t: String = bld.get("type", "")
	if not (t in HOUSE_TYPES or (t == "yes" and a >= 50 and a <= 250)):
		return false
	var c := _centroid(Array(pts))
	for f: Vector2 in fronts:
		if c.distance_to(f) < 30:
			return false
	var id := "house_small" if a < 90 else "house_medium"
	for m: Vector2 in mills:
		if c.distance_to(m) < 500:
			id = "house_mill_village"
			break
	var shell: Vector3 = HOUSE[id]
	var f := _road_dir(c)
	var edge := 0.0
	for p in pts:
		edge = maxf(edge, (p - c).dot(f))
	var shift := clampf(shell.z / 2 + PORCH - edge, 0.0, 3.0)
	_kit(id + ("_alt" if alt else ""), _front_xf(c - f * shift, f), shell)
	return true

func _lm_xf(lm) -> Transform3D:
	# heading clockwise from north; model front is -Z
	return Transform3D(Basis(Vector3.UP, deg_to_rad(-lm.heading_deg)), Vector3(lm.x, 0, lm.z))

func _centroid(pts: Array) -> Vector2:
	var c := Vector2.ZERO
	for q in pts:
		c += _v2(q)
	return c / maxf(1, pts.size())

func _in_falls(p: Vector2) -> bool:
	if falls == null:
		return false
	var l: Vector3 = falls.affine_inverse() * Vector3(p.x, 0, p.y)
	return absf(l.x) <= FALLS_HALF.x and absf(l.z) <= FALLS_HALF.y

# Flat ground; with Falls Park present, four quads around a rotated 124 x 80 m hole for its terrain.
func _ground():
	var m := MeshInstance3D.new()
	m.name = "ground"
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	if falls == null:
		m.mesh = PlaneMesh.new()
		m.mesh.size = Vector2(20000, 20000)
		shape.shape = WorldBoundaryShape3D.new()
	else:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_normal(Vector3.UP)
		var H := FALLS_HALF
		var F := 10000.0
		for r in [Rect2(-F, -F, F - H.x, 2 * F), Rect2(H.x, -F, F - H.x, 2 * F), Rect2(-H.x, -F, 2 * H.x, F - H.y), Rect2(-H.x, H.y, 2 * H.x, F - H.y)]:
			var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
			for i in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(falls * Vector3(c[i].x, 0, c[i].y))
		m.mesh = st.commit()
		shape.shape = m.mesh.create_trimesh_shape()
	m.material_override = _mat(COL.ground)
	body.add_child(shape)
	m.add_child(body)
	add_child(m)

# --- spatial hash for scatter rejection ---------------------------------------------

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))

func _index_line(line: Array, clear: float, is_trail := false):
	for i in line.size() - 1:
		var a := _v2(line[i])
		var b := _v2(line[i + 1])
		var lo := _cell(Vector2(minf(a.x, b.x), minf(a.y, b.y)) - Vector2.ONE * clear)
		var hi := _cell(Vector2(maxf(a.x, b.x), maxf(a.y, b.y)) + Vector2.ONE * clear)
		for x in range(lo.x, hi.x + 1):
			for y in range(lo.y, hi.y + 1):
				seg_grid.get_or_add(Vector2i(x, y), []).append([a, b, clear, is_trail])

func _index_poly(pts: PackedVector2Array):
	var r := Rect2(pts[0], Vector2.ZERO)
	for q in pts:
		r = r.expand(q)
	var lo := _cell(r.position)
	var hi := _cell(r.end)
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			bld_grid.get_or_add(Vector2i(x, y), []).append(pts)

func _free_spot(p: Vector2, check_roads := true) -> bool:
	if _in_falls(p):
		return false
	var c := _cell(p)
	for poly in bld_grid.get(c, []):
		if Geometry2D.is_point_in_polygon(p, poly):
			return false
	if check_roads:
		for sg in seg_grid.get(c, []):
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, sg[0], sg[1])) < sg[2]:
				return false
	return true

# --- nature --------------------------------------------------------------------------

func _yaw(p: Vector2, scale := 1.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale), Vector3(p.x, 0, p.y))

func _tree(p: Vector2):
	var id: String = TREES[rng.randi() % TREES.size()] + ("_small" if rng.randf() < 0.4 else "")
	nature.get_or_add(id, []).append(_yaw(p, rng.randf_range(0.85, 1.15)))
	if id.begins_with("tree_oak"):  # only oaks block riders: thin trunk cylinder
		var trunk := CylinderShape3D.new()
		trunk.radius = 0.3
		trunk.height = 4.0
		_collide(trunk, Transform3D(Basis(), Vector3(p.x, 2, p.y)))

# Parks: trees 1 / 80 m2, bushes 1 / 200 m2, grass 1 / 100 m2; trail: tree row both sides every 12 m.
func _scatter(parks: Array, trail: Array):
	if not ResourceLoader.exists(NATURE % "tree_oak"):
		return
	rng.seed = 7
	var total := 0
	for poly in parks:
		var pts := PackedVector2Array(poly.map(_v2))
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		var area := 0.0
		for i in pts.size():
			area += pts[i].cross(pts[(i + 1) % pts.size()])
		area = absf(area) / 2
		for kind in [["tree", 80.0], ["bush", 200.0], ["grass_tuft", 100.0]]:
			var want := int(area / kind[1])
			for i in want * 3:  # rejection sampling, jittered by randomness itself
				if want <= 0 or total >= CAP:
					break
				var p := r.position + Vector2(rng.randf(), rng.randf()) * r.size
				if not Geometry2D.is_point_in_polygon(p, pts) or not _free_spot(p):
					continue
				if kind[0] == "tree":
					_tree(p)
				else:
					nature.get_or_add(kind[0], []).append(_yaw(p, rng.randf_range(0.8, 1.2)))
				want -= 1
				total += 1
	for line in trail:
		var carry := 0.0
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			var L := a.distance_to(b)
			var nrm := (b - a).orthogonal().normalized()
			var s := 12.0 - carry
			while s <= L and total < CAP:
				for side in [-1, 1]:
					var p: Vector2 = a.lerp(b, s / L) + nrm * 5.0 * side
					if rng.randf() >= 0.3 and _free_spot(p):
						_tree(p)
						total += 1
				s += 12.0
			carry = L - (s - 12.0)
	stats.nature = total
	for id in nature:
		_multimesh("nature_" + id, NATURE % id, nature[id], "grass" if id == "grass_tuft" else ("props" if id == "bush" else "trees"))

# --- street furniture -----------------------------------------------------------------

func _prop(id: String, xf: Transform3D, box := Vector3.ZERO):
	props.get_or_add(id, []).append(xf)
	if box != Vector3.ZERO:
		var bs := BoxShape3D.new()
		bs.size = box
		_collide(bs, xf * Transform3D(Basis(), Vector3(0, box.y / 2, 0)))

func _facing_xf(at: Vector2, front: Vector2) -> Transform3D:
	var f := Vector3(front.x, 0, front.y).normalized()
	return Transform3D(Basis(Vector3.UP.cross(-f), Vector3.UP, -f), Vector3(at.x, 0, at.y))

func _furniture(w: Dictionary):
	if not ResourceLoader.exists(PROPS % "lamp_post"):
		return
	# lamp posts: every 20 m both sides of Main St downtown, 1.5 m beyond the curb, facing the street
	for r in w.roads:
		if r.get("name", "") not in MAIN or r.pts[0][1] <= DOWNTOWN_Z:
			continue
		var off: float = ROAD_W.get(r["class"], 8.0) / 2 + 1.5
		var carry := 0.0
		for i in r.pts.size() - 1:
			var a := _v2(r.pts[i])
			var b := _v2(r.pts[i + 1])
			var L := a.distance_to(b)
			var nrm := (b - a).orthogonal().normalized()
			var s := 20.0 - carry
			while s <= L:
				for side in [-1, 1]:
					var p: Vector2 = a.lerp(b, s / L) + nrm * off * side
					if _free_spot(p, false):
						_prop("lamp_post", _facing_xf(p, -nrm * side), Vector3(0.3, 5.3, 0.3))
				s += 20.0
			carry = L - (s - 20.0)
	# bench + bike rack in front of every 4th storefront, trash can beside every 3rd bench
	var n := 0
	var benches := 0
	for id in kit:
		for t: Transform3D in kit[id]:
			n += 1
			if n % 4:
				continue
			var bench := t * Transform3D(Basis(), Vector3(-1, 0, -5.5))
			_prop("bench", bench, Vector3(1.8, 1.0, 0.6))
			_prop("bike_rack", t * Transform3D(Basis(), Vector3(1.3, 0, -5.5)))
			benches += 1
			if benches % 3 == 0:
				_prop("trash_can", bench * Transform3D(Basis(), Vector3(-1.4, 0, 0)))
	# trail signs where the SRT crosses a road (one per 60 m cell, crossing angle > 30 deg), facing oncoming riders.
	# Connector routes are skipped: they run on streets, so every node would count as a crossing.
	var used := {}
	for idx in w.get("srt", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			for sg in seg_grid.get(_cell((a + b) / 2), []):
				if sg[3]:
					continue  # trail vs trail
				if absf((b - a).normalized().dot((sg[1] - sg[0]).normalized())) > 0.87:
					continue  # running alongside a road, not crossing it (< 30 deg)
				var hit = Geometry2D.segment_intersects_segment(a, b, sg[0], sg[1])
				if hit == null or used.has(Vector2i(hit / 60.0)):
					continue
				used[Vector2i(hit / 60.0)] = true
				var dir := (b - a).normalized()
				_prop("trail_sign", _facing_xf(hit - dir * 6 + dir.orthogonal() * 3, -dir))
	# mile markers along the SRT relation (member order), every 1609 game meters
	var dist := 0.0
	var next := MILE
	for idx in w.get("srt", []):
		var line: Array = w.trail[idx]
		for i in line.size() - 1:
			var a := _v2(line[i])
			var b := _v2(line[i + 1])
			var L := a.distance_to(b)
			while dist + L >= next:
				var p := a.lerp(b, (next - dist) / L)
				var xf := _facing_xf(p + (b - a).orthogonal().normalized() * 2.5, (a - b))
				_prop("mile_marker", xf)
				if not server:
					var lab := Label3D.new()
					lab.text = "Mile %d" % int(next / MILE)
					lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
					lab.position = xf.origin + Vector3.UP * 2
					lab.visibility_range_end = RANGE.props
					add_child(lab)
				next += MILE
			dist += L
	stats.props = props.keys().map(func(k): return "%s=%d" % [k, props[k].size()])
	for id in props:
		_multimesh("props_" + id, PROPS % id, props[id], "props")

# One MultiMeshInstance3D per (asset, cell), parented to its tile, with the category's visibility range.
func _multimesh(n: String, path: String, ts: Array, cat: String):
	if server or ts.is_empty():
		return
	var src: Node3D = load(path).instantiate()
	var mi: MeshInstance3D = src.find_children("*", "MeshInstance3D", true, false)[0]
	var groups := {}
	for t: Transform3D in ts:
		groups.get_or_add(_tkey(Vector2(t.origin.x, t.origin.z), CELLS[cat]), []).append(t)
	for k: Vector2i in groups:
		var g: Array = groups[k]
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "%s_%d_%d" % [n, k.x, k.y]
		mmi.multimesh = MultiMesh.new()
		mmi.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		mmi.multimesh.mesh = mi.mesh
		mmi.multimesh.instance_count = g.size()
		for i in g.size():
			mmi.multimesh.set_instance_transform(i, g[i] * mi.transform)
		mmi.visibility_range_end = RANGE[cat]
		var c := Vector3.ZERO
		for x: Transform3D in g:
			c += x.origin
		mmi.set_meta("center", c / g.size())  # for checks: headless MultiMesh AABBs/transforms read back empty
		_tile(_tkey((Vector2(k) + Vector2.ONE * 0.5) * CELLS[cat])).add_child(mmi)
	src.free()

func _mat(c: Color, vcol := false) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = c
	mat.vertex_color_use_as_albedo = vcol
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # ponytail: hides winding mistakes; fix winding if overdraw matters
	return mat

# One quad per segment; joints overlap instead of mitering. ponytail: fine at low-poly scale.
func _ribbons(kind: String, lines: Array, width: float, y: float, c: Color, skip_falls := false):
	for line in lines:
		for i in line.size() - 1:
			var a := Vector3(line[i][0], y, line[i][1])
			var b := Vector3(line[i + 1][0], y, line[i + 1][1])
			var mid := Vector2(a.x + b.x, a.z + b.z) / 2
			if skip_falls and _in_falls(mid):
				continue
			var st := _st(kind, mid, c)
			st.set_normal(Vector3.UP)
			var side := (b - a).cross(Vector3.UP).normalized() * width * 0.5
			for v in [a - side, b - side, b + side, a - side, b + side, a + side]:
				st.add_vertex(v)

func _polys(kind: String, polys: Array, y: float, c: Color):
	for p in polys:
		var pts := PackedVector2Array(p.map(_v2))
		var st := _st(kind, _centroid(p), c)
		st.set_normal(Vector3.UP)
		for i in Geometry2D.triangulate_polygon(pts):
			st.add_vertex(Vector3(pts[i].x, y, pts[i].y))

func _v2(q) -> Vector2:
	return Vector2(q[0], q[1])

func _segments(roads: Array, pred: Callable) -> Array:
	var out := []
	for r in roads:
		if pred.call(r):
			for i in r.pts.size() - 1:
				out.append([_v2(r.pts[i]), _v2(r.pts[i + 1])])
	return out

# Nearest parallel road segment to an edge: returns outward normal toward it, or ZERO if none within FRONT_DIST.
func _facing(a: Vector2, b: Vector2, segs: Array) -> Vector2:
	var mid := (a + b) / 2
	var dir := (b - a).normalized()
	var best := FRONT_DIST
	var n := Vector2.ZERO
	for sg in segs:
		var cp := Geometry2D.get_closest_point_to_segment(mid, sg[0], sg[1])
		var d := mid.distance_to(cp)
		if d < best and absf(dir.dot((sg[1] - sg[0]).normalized())) > 0.9:
			best = d
			n = dir.orthogonal()
			n = n if n.dot(cp - mid) > 0 else -n
	return n

# Main St rule: downtown footprint, one edge parallel to and within 16 m of North/South Main St gets
# storefront modules (8 m then 4 m, centered); if a neighbouring edge faces a named primary..residential
# street, the shared vertex gets a corner module. The rest of the lot stays an extruded box.
func _buildings(list: Array, roads: Array):
	var rng := RandomNumberGenerator.new()
	rng.seed = 42  # same city every launch
	var main := _segments(roads, func(r): return r.get("name", "") in MAIN and r.pts[0][1] > DOWNTOWN_Z) if ResourceLoader.exists(KIT % "1w") else []
	var reach := Rect2(main[0][0], Vector2.ONE) if main else Rect2()
	for sg in main:
		reach = reach.expand(sg[0]).expand(sg[1])
	reach = reach.grow(FRONT_DIST + 10)
	var cross := _segments(roads, func(r): return r["class"] in CROSS and r.get("name", "") != "" and r.name not in MAIN) \
		.filter(func(sg): return reach.has_point(sg[0]) or reach.has_point(sg[1]))
	var later := []
	for bld in list:
		var pts := PackedVector2Array(bld.pts.map(_v2))
		var st := _st("buildings", _centroid(bld.pts), Color.WHITE, true)
		var floors := rng.randi_range(1, 3)
		var h: float = bld.height if bld.height else (bld.levels * FLOOR_H if bld.levels else floors * FLOOR_H)
		st.set_color(WALLS[rng.randi() % WALLS.size()])
		var tall: bool = (bld.levels and bld.levels >= 3) or rng.randf() < 0.4
		var alt: bool = rng.randf() < 0.5 and ResourceLoader.exists(KIT % "1w_alt")
		var polys := [pts]
		var n0 := _kit_count()
		if main and pts[0].y > DOWNTOWN_Z and reach.has_point(pts[0]):
			polys = _front(pts, main, cross, "_3f" if tall else ("_alt" if alt else ""))
		if _kit_count() == n0:
			later.append([bld, pts, st, h, alt])  # no storefront: maybe a house (needs all storefronts first)
			continue
		for poly in polys:
			_extrude(st, poly, h)
	var fronts := []
	for id in kit:
		for t: Transform3D in kit[id]:
			fronts.append(Vector2(t.origin.x, t.origin.z))
	for e in later:
		if not _house(e[0], e[1], fronts, e[4]):
			_extrude(e[2], e[1], e[3])

func _kit_count() -> int:
	var n := 0
	for id in kit:
		n += kit[id].size()
	return n

func _extrude(st: SurfaceTool, pts: PackedVector2Array, h: float):
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		for v in [Vector3(a.x, 0, a.y), Vector3(b.x, 0, b.y), Vector3(b.x, h, b.y),
				Vector3(a.x, 0, a.y), Vector3(b.x, h, b.y), Vector3(a.x, h, a.y)]:
			st.add_vertex(v)
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, h, pts[i].y))

# Places modules along the Main St edge; returns what is left of the footprint behind them.
func _front(pts: PackedVector2Array, main: Array, cross: Array, suffix: String) -> Array:
	var m := pts.size()
	for i in m:
		var a := pts[i]
		var b := pts[(i + 1) % m]
		var L := a.distance_to(b)
		if L < 4:
			continue
		var nrm := _facing(a, b, main)
		if nrm == Vector2.ZERO:
			continue
		var dir := (b - a) / L
		var s0 := 0.0
		var s1 := L
		var corner := 0  # +1 corner at b, -1 corner at a
		if L >= 8 and _facing(b, pts[(i + 2) % m], cross) != Vector2.ZERO:
			_place("corner" + suffix.replace("_alt", ""), a + dir * (L - 4) - nrm * 4, nrm, dir)
			s1 = L - 8
			corner = 1
		elif L >= 8 and _facing(pts[(i - 1 + m) % m], a, cross) != Vector2.ZERO:
			_place("corner" + suffix.replace("_alt", ""), a + dir * 4 - nrm * 4, nrm, -dir)
			s0 = 8.0
			corner = -1
		var widths := []
		var rest := s1 - s0
		while rest >= 8:
			widths.append(8); rest -= 8
		if rest >= 4:
			widths.append(4); rest -= 4
		var at: float = s0 + (rest if corner == 1 else (0.0 if corner == -1 else rest / 2))
		var lo := 0.0 if corner == -1 else at
		for wd in widths:
			_place(("2w" if wd == 8 else "1w") + suffix, a + dir * (at + wd / 2.0) - nrm * 4, nrm, dir)
			at += wd
		var hi := L if corner == 1 else at
		if hi - lo < 1:
			return [pts]
		var strip := PackedVector2Array([a + dir * (lo - 0.3) + nrm, a + dir * (hi + 0.3) + nrm,
			a + dir * (hi + 0.3) - nrm * 8, a + dir * (lo - 0.3) - nrm * 8])
		return Geometry2D.clip_polygons(pts, strip)
	return [pts]

# Module front (-Z) faces the street normal; corner's +X facade must face the cross street (side),
# otherwise rotate it so the front takes the cross street and +X takes Main St.
func _place(id: String, at: Vector2, front: Vector2, side: Vector2):
	var f := Vector3(front.x, 0, front.y)
	var x := Vector3.UP.cross(-f)
	if id.begins_with("corner") and x.dot(Vector3(side.x, 0, side.y)) < 0:
		f = Vector3(side.x, 0, side.y)
		x = Vector3.UP.cross(-f)
	kit.get_or_add(id, []).append(Transform3D(Basis(x, Vector3.UP, -f), Vector3(at.x, 0, at.y)))

# One MultiMesh per module + one shell-box collider per module (awning excluded, per Codex).
func _storefronts():
	var total := 0
	for id in kit:
		var ts: Array = kit[id]
		total += ts.size()
		var size := Vector3(4 if id.begins_with("1w") else 8, 12 if id.ends_with("_3f") else 6, 8)
		var box := BoxShape3D.new()
		box.size = size
		for t in ts:
			_collide(box, t * Transform3D(Basis(), Vector3(0, size.y / 2, 0)))
		_multimesh("storefront_" + id, KIT % id, ts, "buildings")
	stats.storefronts = total
	stats.kit = kit.keys().map(func(k): return "%s=%d" % [k, kit[k].size()])

# glb from Codex if present (docs/ASSET_SPEC.md path = landmarks.json "model"), else a gold box.
func _landmarks():
	for lm in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		var node := Node3D.new()
		node.name = lm.id
		node.transform = _lm_xf(lm)
		add_child(node)
		landmarks[lm.id] = node
		if server or lm.get("hidden"):
			continue  # positions only (reedy_river_falls lives inside falls_park.glb)
		var top := 8.0
		if lm.id == "springer_street_tunnel":
			_tunnel(node)
			continue  # easter egg: no label
		if ResourceLoader.exists(lm.model):
			var inst: Node3D = load(lm.model).instantiate()
			node.add_child(inst)
			if lm.id == "falls_park":
				_falls_setup(inst)
			if lm.has("span_m"):
				_span(inst, lm.span_m)
			for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
				top = max(top, m.get_aabb().end.y)
		elif not mill_done.has(lm.id):  # mills with a placed kit need no placeholder
			var box := MeshInstance3D.new()
			box.mesh = BoxMesh.new()
			box.mesh.size = Vector3(6, 6, 6)
			box.position.y = 3
			box.material_override = _mat(COL.landmark)
			node.add_child(box)
		var label := Label3D.new()
		label.text = lm.name
		label.position.y = top + 3
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.pixel_size = 0.03
		label.font_size = 48
		label.no_depth_test = true
		node.add_child(label)

# Stretch a bridge along its span (local X) to the OSM way length; Y/Z stay 1. Colliders are rebuilt
# with scaled faces instead of scaling the physics node (non-uniform physics scale is unsupported).
func _span(inst: Node3D, span: float):
	var r := AABB()
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		r = r.merge(m.get_aabb()) if r.size != Vector3.ZERO else m.get_aabb()
	var sx := span / r.size.x
	stats.get_or_add("spans", []).append("%s x%.3f" % [inst.name, sx])
	for m: MeshInstance3D in inst.find_children("*", "MeshInstance3D", true, false):
		m.scale.x *= sx
		m.position.x *= sx
	for cs: CollisionShape3D in inst.find_children("*", "CollisionShape3D", true, false):
		if cs.shape is ConcavePolygonShape3D:
			var faces: PackedVector3Array = cs.shape.get_faces()
			for i in faces.size():
				faces[i].x *= sx
			var s2 := ConcavePolygonShape3D.new()
			s2.set_faces(faces)
			cs.shape = s2

# Falls Park: translucent water (no collider), trimesh collider on the terrain.
func _falls_setup(inst: Node3D):
	var water: MeshInstance3D = inst.find_child("water", true, false)
	if water:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.26, 0.53, 0.66, 0.6)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		water.material_override = m
	stats.falls_water_found = water != null
	var terrain: MeshInstance3D = inst.find_child("falls_park_terrain", true, false)
	if terrain:
		var body := StaticBody3D.new()
		body.name = "terrain_collider"
		var cs := CollisionShape3D.new()
		cs.shape = terrain.mesh.create_trimesh_shape()
		body.add_child(cs)
		terrain.add_child(body)

# Springer St tunnel: 40 m along the landmark's Z axis (heading faces S Church St, 9 m away, so the
# tunnel runs under it). Walls + ceiling with colliders, open ends, trail floor, hidden coin at center.
# ponytail: the world is flat, so Church St's ribbon passes through the ceiling; add terrain height to fix.
func _tunnel(node: Node3D):
	var body := StaticBody3D.new()
	node.add_child(body)
	for part in [[Vector3(0.5, 4, 40), Vector3(-3, 2, 0)], [Vector3(0.5, 4, 40), Vector3(3, 2, 0)], [Vector3(6.5, 0.5, 40), Vector3(0, 4.25, 0)]]:
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.mesh.size = part[0]
		m.position = part[1]
		m.material_override = _mat(Color("#ADAFA7"))
		node.add_child(m)
		var cs := CollisionShape3D.new()
		cs.shape = BoxShape3D.new()
		cs.shape.size = part[0]
		cs.position = part[1]
		body.add_child(cs)
	var floor := MeshInstance3D.new()
	floor.mesh = PlaneMesh.new()
	floor.mesh.size = Vector2(5.5, 40)
	floor.position.y = 0.09
	floor.material_override = _mat(COL.trail)
	node.add_child(floor)
	var coin := MeshInstance3D.new()
	coin.name = "pickup"
	coin.mesh = CylinderMesh.new()
	coin.mesh.top_radius = 0.4
	coin.mesh.bottom_radius = 0.4
	coin.mesh.height = 0.08
	coin.rotation.x = PI / 2
	coin.position.y = 1.0
	coin.material_override = _mat(Color("#DFA63D"))
	node.add_child(coin)
