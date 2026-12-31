extends Node3D
# b36 DISTRICT view: the site's 3D presentation for one saved state (district.gd refresh_world; b93: the finale's jobs
# animate its pieces, district/jobs/).
#   "before"  the real lot (the World's own cars, lamps and buildings stay) + pay kiosks + the "Future home" sign
#   "site"    construction: the lot closed and empty (the World's cars hidden: drivers use the nearby garages),
#             hoarding round two blocks until Webster St closes and a "Lot closed for construction" sign, what is
#             left of the lot (poles, kiosks, old buildings, asphalt),
#             torn-up dirt, the garage bays, whatever is built, cranes
#   "built"   the finished district: buildings, skybridge, garage ramp, plaza, lawns, trees, paths, lamps, benches, the
#             Reedy overlook. Colliders for the buildings, skybridge, overlook and hoarding.
# items[id] -> Node3D for every task-bearing piece, so the jobs can animate it.
const KIT = preload("res://district/district_kit.gd")
const ASPHALT := Color("4b4d50")
const STRIPE := Color("d9d6cc")
const PAVING := Color("b9876d")  # warm brick pavers (FPCC concept drawings)
const LAWN := Color("5b8a3a")  # b36 resume: deeper, to sit with the terrain grass (the pale lawns read as flat mats)
const PATH := Color("d3c4a6")
const DECK := Color("9d9a94")
# December round: the city's own trees and shrubs (world/canopy.gd), as in Falls Park next door, instead of the kit's
# faceted ones. main.world's apply_season repaints them with every other tree.
const Canopy = preload("res://world/canopy.gd")
const SHAPES = preload("res://content/trail_network/shapes.gd")
# The finished park has the city's own lamps, benches and planters (the greenway's and Main Street's).
const LAMP = preload("res://world/market/greenway_lamp.res")
const BENCH = preload("res://world/market/reading_bench.res")
const TOWN = preload("res://world/town_flowers.gd")
const BISTRO = preload("res://world/market/bistro.res")
# She has just planted them, and rides right past: the trimmed ("limbed") ones, whose lowest branch hangs over her head.
const PARK_TREES := ["willow_oak_limbed_young", "red_maple_limbed_young", "willow_oak_limbed_young", "dogwood_limbed_medium", "red_maple_limbed_young"]
const LAWN_TREES := ["red_maple_limbed_young", "willow_oak_limbed_young", "willow_oak_limbed_young", "dogwood_limbed_medium"]
const TREE_END := 700.0    # the far tree's last metre
const SHRUB_NEAR := 70.0   # the full shrub to here, its light twin beyond

var district: Node
var items := {}
var pres := ""
var in_mode := false
var body: StaticBody3D
var _ground_lift := 0.07
# b95 (Bennett: "turf for Knox White mission clips through ground"): while the site is torn-up dirt (a drape over the
# terrain, tyre tracks over that) the park's lawns, plaza and paths, and the finale's turf cells, were draped over the
# terrain only, under the dirt: hidden, or cutting through it where the coarse dirt drape chords over a dip. They now
# follow park_ground(): their usual lift over the terrain, but never less than OVER_SITE over the site's dirt and tracks
# as actually drawn (site_top, from the dirt and track meshes themselves). Lawns drape finely (LAWN_SEG) so they follow
# the terrain's 4 m quads. On the finished district (no dirt) they sit on the terrain as before.
const OVER_SITE := 0.06
const LAWN_SEG := 1.0
const LAWN_LIFT := 0.11                # _ground_lift + 0.04: a lawn over the terrain
var _site_tris := {}                   # Vector2i(4 m cell) -> [[a, b, c], ...] of the site's dirt and tyre-track drapes

func _ready():
	name = "DistrictView"

func gy(xz: Vector2) -> float:
	return district.gy(xz)

func clear_all():
	for c in get_children():
		c.free()
	items.clear()
	body = null

func build(p: String, d: Dictionary, mode_on := false):
	clear_all()
	pres = p
	_site_tris.clear()
	in_mode = mode_on
	body = StaticBody3D.new()
	body.name = "colliders"
	add_child(body)
	_gate_pick()
	if p == "before":
		_kiosks(d)
		_sign()
		_islands()
		return
	if p == "site":
		_hoarding(str(d.stage) == "park", district.STAGES.find(str(d.stage)) >= district.STAGES.find("conference"))
		_sign()
		_closed_sign()
		_lot_remains(d)
		_dig(d)
	_buildings(d)
	_park(d, p == "built")
	if p == "built":
		_ramp()
		_finished_extras(d)
	elif str(d.stage) == "dig":
		_cranes(d)

func _add(n: Node3D, id := "", vis_end := 0.0) -> Node3D:
	add_child(n)
	if id != "": items[id] = n
	if vis_end > 0.0:
		for c in n.find_children("*", "GeometryInstance3D", true, false):
			(c as GeometryInstance3D).visibility_range_end = vis_end
	return n

func _box_collider(xf: Transform3D, size: Vector3, label := "box"):
	var cs := CollisionShape3D.new()
	cs.name = label
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.transform = xf
	body.add_child(cs)

# --- before -----------------------------------------------------------------------------------------------------------
func _kiosks(d: Dictionary):
	for k in district.kiosks:
		if d.done.has(k.id): continue
		var n := KIT.pay_kiosk()
		n.position = Vector3(k.xz.x, gy(k.xz), k.xz.y)
		n.rotation.y = atan2(district.U.x, district.U.y)
		_add(n, k.id, 300.0)
		_box_collider(Transform3D(Basis(), n.position + Vector3(0, 1.0, 0)), Vector3(0.9, 2.0, 0.7), "kiosk")

func _sign():
	var s: Dictionary = district.data.before.sign
	var q: Vector2 = district.sign_xz()
	var n := KIT.sign_board(s.lines)
	n.position = Vector3(q.x, gy(q), q.y)
	var f := Vector2(float(s.face[0]), float(s.face[1])).normalized()
	n.rotation.y = atan2(f.x, f.y)
	_add(n, "sign", 400.0)
	_box_collider(Transform3D(n.basis, n.position + Vector3(0, 1.6, 0)), Vector3(5.6, 3.2, 0.3), "sign")

# "Lot closed for construction" beside the Future home sign (the lot is closed and empty from the groundbreaking on)
func _closed_sign():
	var s: Dictionary = district.data.before.get("closed_sign", {})
	if s.is_empty(): return
	var q: Vector2 = district.to_world_uv(Vector2(float(s.u), float(s.v)))
	var n := KIT.closed_sign(s.lines)
	n.position = Vector3(q.x, gy(q), q.y)
	var f: Array = district.data.before.sign.face
	n.rotation.y = atan2(float(f[0]), float(f[1]))
	_add(n, "closed_sign", 400.0)
	_box_collider(Transform3D(n.basis, n.position + Vector3(0, 1.4, 0)), Vector3(4.4, 2.8, 0.4), "closed_sign")

# --- the construction site ---------------------------------------------------------------------------------------------
func blocks_local() -> Array:
	var out := []
	var big := 1000.0
	for half in [[-big, -9.0], [9.0, big]]:
		var rect := PackedVector2Array([Vector2(-big, half[0]), Vector2(big, half[0]), Vector2(big, half[1]), Vector2(-big, half[1])])
		for poly in Geometry2D.intersect_polygons(district.ring_local, rect):
			out.append(poly)
	return out

# b38 (Bennett: "the fence is between Tina Belge and the player during conversation"): the site has a gate. The crew
# scenes play at the "Future home" sign, and the hoarding ran right through the line between the rider and the crew, so
# a stretch of fence beside the sign (GATE_R each way) stands open: no panels, no colliders, a gate post at each end.
const GATE_R := 7.5
const GATE_SHIFT := 11.0       # m along the fence from the sign, so the sign board never stands in the opening
var gate_xz := Vector2.INF        # the middle of the opening, on the fence line
var fence_segs := []              # [[Vector2, Vector2]] standing runs of hoarding (world xz), for the sight-line check
var gate_out := Vector2.ZERO      # unit vector pointing out of the lot at the gate (toward the street)

func _gate_pick() -> void:
	gate_xz = Vector2.INF
	var want: Vector2 = district.sign_xz() + Vector2(district.U.x, district.U.y).normalized() * GATE_SHIFT
	var best := 1e9
	for poly: PackedVector2Array in blocks_local():
		var n := poly.size()
		for i in n:
			var a: Vector2 = district.to_world_uv(poly[i])
			var b: Vector2 = district.to_world_uv(poly[(i + 1) % n])
			var c := Geometry2D.get_closest_point_to_segment(want, a, b)
			if c.distance_to(want) < best:
				best = c.distance_to(want)
				gate_xz = c
				var nrm := Vector2(-(b - a).y, (b - a).x).normalized()
				var wpoly := PackedVector2Array()
				for q in poly: wpoly.append(district.to_world_uv(q))
				gate_out = -nrm if Geometry2D.is_point_in_polygon(c + nrm * 2.0, wpoly) else nrm  # out = away from the block
	if best > 30.0: gate_xz = Vector2.INF

# True when the hoarding stands between a and b (world positions): the segment crosses a standing run of fence below its
# top (2.45 m over the ground there). content/framing.gd asks this as well as the physics ray, so a fence is never missed.
func fence_between(a: Vector3, b: Vector3) -> bool:
	if pres != "site": return false
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	for sg in fence_segs:
		var hit = Geometry2D.segment_intersects_segment(a2, b2, sg[0], sg[1])
		if hit == null: continue
		var t := a2.distance_to(hit) / maxf(a2.distance_to(b2), 0.001)
		if lerpf(a.y, b.y, t) < gy(hit) + 2.45: return true
	return false

# The last job sows the park and rides its paths out to Falls Park and the river: by then the fence on the park's side is
# down. It stood between the plaza and the flag at the overlook, with one opening off to the side.
const PARK_SIDE_V := 96.0      # m from Webster St toward the river: the lawns begin here
var _fence := []               # the panels and their colliders

func open_park_side():
	if pres == "site": _hoarding(true)

func _hoarding(park := false, street_closed := false):
	for part in _fence:
		if is_instance_valid(part): part.queue_free()
	_fence.clear()
	var down := (func(xz: Vector2) -> bool: return district.to_local_uv(xz).y > PARK_SIDE_V) if park else Callable()
	fence_segs.clear()
	# Once Webster closes, take its two inner fences down before raising the halls.
	var blocks := [district.ring_local] if park or street_closed else blocks_local()
	for poly: PackedVector2Array in blocks:
		var pts := []
		for q in poly: pts.append(district.to_world_uv(q))
		var h := KIT.hoarding(pts, Callable(self, "gy"), gate_xz, GATE_R, down)
		_fence.append(_add(h, "", 900.0))
		for i in pts.size():
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[(i + 1) % pts.size()]
			var info := KIT.hoarding_runs(a, b, gate_xz, GATE_R, down)
			for run in info.runs:  # one collider per standing run of panels
				var r0: Vector2 = a.lerp(b, float(run[0]) / info.n)
				var r1: Vector2 = a.lerp(b, float(run[1]) / info.n)
				fence_segs.append([r0, r1])
				var m := (r0 + r1) * 0.5
				var dd := r1 - r0
				var y := (gy(r0) + gy(r1)) * 0.5
				_box_collider(Transform3D(Basis(Vector3.UP, atan2(-dd.y, dd.x)), Vector3(m.x, y + 1.2, m.y)), Vector3(dd.length(), 3.4 + absf(gy(r0) - gy(r1)), 0.3), "hoarding")
				_fence.append(body.get_child(-1))

# The lot's landscaped islands (FPCD 3 drone photo): planted bulbs at the lot corners, a shrub or a small tree on each,
# kept clear of every parked car (the World's own: the same islands stand once the lot is closed and empty).
func _islands():
	if not bool(district.data.before.get("islands", false)): return
	var w: Node = district.host()
	var cars: Array = w.district_cars_in(district.ring) if w and w.has_method("district_cars_in") else []
	var st := KIT.begin()
	var bushes := []
	var n := 0
	for r: PackedVector2Array in district.lots:
		var c := Vector2.ZERO
		for q in r: c += q
		c /= maxf(1.0, r.size())
		for i in r.size():
			var q: Vector2 = r[i]
			if q.distance_to(r[(i + 1) % r.size()]) < 6.0 and q.distance_to(r[i - 1]) < 6.0: continue
			var at := q + (c - q).normalized() * 3.0
			var clear := true
			for xf in cars:
				if Vector2(xf.origin.x, xf.origin.z).distance_to(at) < 3.6: clear = false; break
			if not clear or not Geometry2D.is_point_in_polygon(at, r): continue
			var y := gy(at)
			KIT.prism(st, Vector3(at.x, y, at.y), 2.0, 0.22, Color("a8a49c"), 8)  # the kerb
			KIT.prism(st, Vector3(at.x, y + 0.2, at.y), 1.8, 0.05, Color("6b5a44"), 8)  # mulch
			if n % 2 == 0:
				var tree := city_tree("willow_oak_young", 4.6 + float(n % 3) * 0.35)
				tree.position = Vector3(at.x, y + 0.2, at.y)
				tree.rotation.y = n * 1.3
				_add(tree)
			else:
				bushes.append(Transform3D(Basis(Vector3.UP, n * 1.3).scaled(Vector3.ONE * 1.15), Vector3(at.x, y + 0.2, at.y)))
			n += 1
	if n > 0: _add(KIT.mesh_node(st, KIT.vc_mat(), "lot_islands", false), "islands", 500.0)
	_shrubs("shrub_round", bushes, "lot_shrubs")

func _lot_remains(d: Dictionary):
	var stage_i: int = district.STAGES.find(str(d.stage))
	# the whole site turns to dirt once the lot is cleared; before that, asphalt patches show what is left
	if stage_i >= 1:
		var st := KIT.begin()
		var blocks := [district.ring_local] if stage_i >= 2 else blocks_local()
		for poly: PackedVector2Array in blocks:
			var w := PackedVector2Array()
			for q in poly: w.append(district.to_world_uv(q))
			KIT.drape_poly(st, w, Callable(self, "gy"), _ground_lift + 0.1, Color.WHITE, 3.0)  # finer and a little higher: no grass through it
		var dirt := KIT.mesh_node(st, earth_mat(), "site_dirt", false)
		dirt.mesh = _patchy(dirt.mesh)
		_index_site(_add(dirt, "", 1200.0))
		_site_dressing()
	else:
		# A continuous base inside the fence instead of isolated square tiles
		# sticking out over the curb. Each removable patch sits just above it.
		var base := KIT.begin()
		for poly in blocks_local():
			var ring := PackedVector2Array()
			for q in poly: ring.append(district.to_world_uv(q))
			KIT.drape_poly(base, ring, park_drape(.09), 0.0, ASPHALT.darkened(.09), 2.2)
		_add(KIT.mesh_node(base, KIT.vc_mat(.95), "lot_base", false))
		for pa in district.patches:
			_add(_patch(pa, d.done.has(pa.id)), pa.id, 900.0)
		for p in district.poles:
			if not d.done.has(p.id):
				var n := KIT.light_pole()
				n.position = Vector3(p.xz.x, gy(p.xz), p.xz.y)
				n.rotation.y = atan2(district.U.x, district.U.y)
				_add(n, p.id, 600.0)
		_kiosks(d)
		_islands()
		for o in district.olds:
			if not d.done.has(o.id): _add(_old_building(o), o.id, 1500.0)

# A working site, not an empty tray: soil mounds, tyre-track bands, stacked rebar and formwork, a site office, all
# inside the hoarding and off the planned pads (deterministic, one mesh).
func _site_dressing():
	var set_down := {"heap": [], "stack": [], "office": []}   # kind -> where each one stands
	var pads := []
	for b in district.data.buildings:
		var pad := Vector2(float(b.pad.u), float(b.pad.v))
		for poly in KIT.footprints(b):
			var pp := PackedVector2Array()
			for q in poly: pp.append(pad + q.rotated(deg_to_rad(float(b.pad.rot))))
			pads.append(pp)
	for l in district.data.park.lawns:  # b95: no trailer or soil mound where the park's lawns will be rolled out
		var lp := PackedVector2Array()
		for q in l.pts: lp.append(KIT_v2(q))
		pads.append_array(Geometry2D.offset_polygon(lp, 4.0))  # clear of its edge too (a trailer is 7.5 m long)
	var ring: PackedVector2Array = district.ring_local
	var placed := 0
	var k := 0
	while placed < 26 and k < 400:
		k += 1
		var h := absi(hash(Vector2i(k * 37, k * 91)))
		var i := h % ring.size()
		var a: Vector2 = ring[i]
		var b: Vector2 = ring[(i + 1) % ring.size()]
		var q: Vector2 = a.lerp(b, float((h / 13) % 100) / 100.0)
		var c := Vector2.ZERO
		for r in ring: c += r
		c /= ring.size()
		q += (c - q).normalized() * (6.0 + float((h / 7) % 9))
		if absf(q.y) < 10.0 or not Geometry2D.is_point_in_polygon(q, ring): continue
		var on_pad := false
		for pp in pads:
			if Geometry2D.is_point_in_polygon(q, pp): on_pad = true
		if on_pad: continue
		var w: Vector2 = district.to_world_uv(q)
		var y := gy(w) + _ground_lift + 0.1
		match placed % 4:
			0, 1:
				set_down.heap.append(Transform3D(Basis(Vector3.UP, h * 0.1).scaled(Vector3(3.4, 1.7, 2.9)), Vector3(w.x, y - 0.12, w.y)))
				set_down.heap.append(Transform3D(Basis(Vector3.UP, h * 0.2).scaled(Vector3(2.1, 1.0, 1.9)), Vector3(w.x + 2.6, y - 0.12, w.y + 1.6)))
			2: set_down.stack.append(Transform3D(Basis(Vector3.UP, float(h % 314) * 0.01), Vector3(w.x, y, w.y)))
			3: set_down.office.append(Transform3D(district.frame.basis, Vector3(w.x, y, w.y)))
		placed += 1
	# tyre-track bands across the dirt
	var tr := KIT.begin()
	for v0 in [-30.0, 40.0, 90.0]:
		var runs := [[]]
		var u0 := -10.0
		while u0 < 170.0:
			var lq := Vector2(u0, v0 + sin(u0 * 0.05) * 6.0)
			if Geometry2D.is_point_in_polygon(lq, ring) and absf(lq.y) > 10.0: runs[-1].append(district.to_world_uv(lq))
			elif not runs[-1].is_empty(): runs.append([])
			u0 += 6.0
		for part in runs:
			if part.size() >= 2: KIT.ribbon(tr, part, 2.6, Callable(self, "gy"), _ground_lift + 0.13, Color.WHITE.darkened(0.2), 3.0)
	for kind: String in set_down:
		_set_out(_site_thing(kind), set_down[kind], "site_" + kind, 700.0, earth_mat() if kind == "heap" else KIT.vc_mat(0.9))
	var trm := KIT.mesh_node(tr, earth_mat(), "site_tracks", false)
	_add(trm, "", 700.0)
	_index_site(trm)

# The same thing set down in many places: one draw call.
func _set_out(mesh: Mesh, spots: Array, label: String, end: float, mat: Material = null):
	if spots.is_empty(): return
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = mesh
	many.instance_count = spots.size()
	for i in spots.size(): many.set_instance_transform(i, spots[i])
	var things := MultiMeshInstance3D.new()
	things.name = label
	things.multimesh = many
	things.material_override = mat
	things.visibility_range_end = end
	_add(things)

# Damp and dry places, some 20 m across: the same grain everywhere showed its rows from the crane.
static func _patchy(mesh: Mesh) -> Mesh:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var shades := PackedColorArray()
	shades.resize(points.size())
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.045
	for i in points.size():
		shades[i] = Color.WHITE.darkened(clampf(0.13 - 0.3 * noise.get_noise_2d(points[i].x, points[i].z), 0.0, 0.3))
	arrays[Mesh.ARRAY_COLOR] = shades
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out

# The bare earth of the site: the ground's own dirt, so it has a grain; the vertex colors only shade it.
static var _earth: StandardMaterial3D
func earth_mat() -> Material:
	var world: Node = district.main.get_node_or_null("World") if district.main else null
	if _earth == null and world and world.terrain:
		_earth = world._berm_grass_mat().duplicate()
		var tex: Array = world.terrain._noise_tex(world.terrain.MATS[2][0], world.terrain.MATS[2][1], world.terrain.MATS[2][2], 2)
		_earth.albedo_texture = tex[0]
		_earth.normal_texture = tex[1]
		_earth.albedo_color = Color(1.12, 1.1, 1.06)
		_earth.vertex_color_use_as_albedo = true
		_earth.uv1_scale = Vector3.ONE * 0.11   # wide: from the crane and the digger a small grain repeats in rows
	return _earth if _earth else KIT.vc_mat(0.95)

# What stands about on the site, each modeled once: a heap of soil (1 m each way, scaled), lumber and rebar on skids, an
# office trailer.
static var _site_things := {}
static func _site_thing(kind: String) -> Mesh:
	if _site_things.has(kind): return _site_things[kind]
	var st := KIT.begin()
	match kind:
		"boulder":
			var lump := func(around: float, up: float) -> Vector3:
				var out := Vector3(cos(around) * cos(up), sin(up), sin(around) * cos(up))
				return out * (1.0 + 0.13 * sin(out.x * 3.1 + 1.0) * cos(out.z * 2.7) + 0.08 * sin(out.y * 5.0 + out.x * 4.0) + 0.05 * cos(out.z * 7.0 + out.y * 3.0))
			for i in 9:
				for k in 18:
					var points := []
					var normals := []
					for c in [[0, 0], [0, 1], [1, 1], [1, 0]]:
						var around: float = TAU * (k + c[1]) / 18.0
						var up: float = lerpf(-0.6, PI * 0.5, (i + c[0]) / 9.0)
						points.append(lump.call(around, up))
						var low: float = minf(up, PI * 0.5 - 0.05)
						normals.append((lump.call(around, low + 0.05) - lump.call(around, low - 0.05)).cross(lump.call(around + 0.05, low) - lump.call(around - 0.05, low)).normalized())
					SHAPES._quad(st, points, normals, Color("8f8677").lerp(Color("bdb3a0"), i / 9.0))
		"heap": heap(st, Vector3.ZERO, Vector3.ONE, 3, Color.WHITE.darkened(0.1))
		"stack":
			for x in [-2.2, 0.0, 2.2]: KIT.box(st, Vector3(x, 0.09, 0), Vector3(0.2, 0.18, 2.1), Color("5f4630"))
			for layer in 3:
				for k in 6 - layer:
					var board: Color = [Color("c99f63"), Color("d8b377"), Color("bb8d52")][(k * 2 + layer) % 3]
					KIT.box(st, Vector3(0.06 * ((k + layer) % 3 - 1), 0.29 + layer * 0.21, -0.85 + k * 0.23), Vector3(5.6, 0.19, 0.21), board)
			for k in 7: SHAPES.bar(st, Vector3(-2.9, 0.25 + (k % 3) * 0.075, 0.62 + k * 0.05), Vector3(2.9, 0.25 + (k % 3) * 0.075, 0.62 + k * 0.05), 0.035, Color("8a4b32"), 6)
		"office":
			var wall := Color("ece6d8")
			var trim := Color("3e5a50")
			SHAPES.brick(st, Vector3(7.5, 2.5, 2.6), Vector3(0, 1.75, 0), wall, Vector3.ZERO, 0.08)
			SHAPES.brick(st, Vector3(7.8, 0.2, 2.9), Vector3(0, 3.06, 0), trim, Vector3.ZERO, 0.09)
			for x in [-3.0, 0.0, 3.0]:
				for z in [-0.9, 0.9]: KIT.box(st, Vector3(x, 0.26, z), Vector3(0.4, 0.52, 0.4), Color("8f8a80"))  # on blocks
			for z in [-1.0, 1.0]:
				KIT.box(st, Vector3(0, 0.62, z * 1.31), Vector3(7.4, 0.16, 0.04), trim)
				for x in [-2.6, 0.4, 2.7]:
					KIT.box(st, Vector3(x, 1.95, z * 1.31), Vector3(1.25, 0.95, 0.05), Color("fbf8ee"))
					KIT.box(st, Vector3(x, 1.95, z * 1.335), Vector3(1.09, 0.79, 0.03), Color("48606c"))
					KIT.box(st, Vector3(x, 1.95, z * 1.35), Vector3(0.05, 0.79, 0.03), Color("fbf8ee"))
				KIT.box(st, Vector3(-1.1, 1.6, z * 1.32), Vector3(0.95, 2.05, 0.06), trim)
				SHAPES.ball(st, 0.05, Vector3(-0.75, 1.55, z * 1.38), Color("d9b64a"))
				for step in 3: KIT.box(st, Vector3(-1.1, 0.10 + step * 0.17, z * (2.15 - step * 0.28)), Vector3(1.2, 0.2, 0.3 + step * 0.02), Color("9a7a52"))
	_site_things[kind] = st.commit()
	return _site_things[kind]

# Soil as it lies when a loader tips it: a round top, a flat skirt, a little uneven.
static func heap(st: SurfaceTool, at: Vector3, size: Vector3, seed: int, shade: Color):
	const RINGS := 8
	const SIDES := 22
	var spot := func(ring: float, side: float) -> Vector3:
		var t: float = ring / RINGS
		var a: float = TAU * side / SIDES
		var wide: float = t * (1.0 + 0.10 * sin(a * 2.0 + seed) + 0.06 * sin(a * 5.0 + seed * 2.0))
		var high: float = pow(0.5 + 0.5 * cos(PI * t), 0.85) * (1.0 + 0.10 * sin(a * 3.0 + seed + t * 4.0) * t)
		return at + Vector3(cos(a) * wide, high, sin(a) * wide) * size
	for ring in RINGS:
		for side in SIDES:
			var points := []
			var normals := []
			for c in [[0, 0], [0, 1], [1, 1], [1, 0]]:
				var rr: float = ring + c[0]
				var ss: float = side + c[1]
				points.append(spot.call(rr, ss))
				var out: Vector3 = spot.call(minf(rr + 0.5, RINGS), ss) - spot.call(maxf(rr - 0.5, 0.0), ss)
				var around: Vector3 = spot.call(maxf(rr, 0.3), ss + 0.5) - spot.call(maxf(rr, 0.3), ss - 0.5)
				normals.append(around.cross(out).normalized() if rr > 0.0 else Vector3.UP)
			SHAPES._quad(st, points, normals, shade.darkened(0.10 * ring / RINGS))

func _patch(pa: Dictionary, torn: bool) -> Node3D:
	var st := KIT.begin()
	var r: Array = pa.rect.duplicate()
	if r[1] >= 0: r[1] = maxf(r[1],9.0)
	else: r[3] = minf(r[3],-9.0)
	var parts := _inside_fence(r)
	var surface := park_drape(.21 if torn else .15)
	for part in parts:
		var ring := PackedVector2Array()
		for q in part: ring.append(district.to_world_uv(q))
		KIT.drape_poly(st, ring, surface, 0.0, Color.WHITE if torn else ASPHALT, 1.5)
	var mi := KIT.mesh_node(st, earth_mat() if torn else KIT.vc_mat(0.95), "patch", false)
	var n := Node3D.new()
	n.name = pa.id
	n.add_child(mi)
	if not torn:
		var s2 := KIT.begin()  # stall stripes every 2.7 m along u, two rows per patch
		var u: float = r[0] + 1.0
		while u < r[2] - 0.5:
			for v0 in [r[1] + 2.0, r[1] + 13.0]:
				if v0 + 4.6 > r[3]: continue
				var stripe := PackedVector2Array([Vector2(u, v0), Vector2(u, v0 + 4.6)])
				for part in parts:
					for line in Geometry2D.intersect_polyline_with_polygon(stripe, part):
						if line.size() < 2: continue
						KIT.ribbon(s2, [district.to_world_uv(line[0]), district.to_world_uv(line[-1])], .12, surface, .035, STRIPE, 1.2)
			u += 2.7
		n.add_child(KIT.mesh_node(s2, KIT.vc_mat(0.9), "stripes", false))
	else:
		var s3 := KIT.begin()  # a few chunks of broken asphalt
		for k in 3:
			var c: Vector2 = district.to_world_uv(Vector2(lerpf(r[0], r[2], 0.25 + 0.25 * k), lerpf(r[1], r[3], 0.3 + 0.2 * k)))
			if not Geometry2D.is_point_in_polygon(c, district.ring): continue
			SHAPES.brick(s3, Vector3(1.5 - k * 0.3, 0.26, 1.1), Vector3(c.x, gy(c) + 0.12, c.y), ASPHALT.darkened(0.1), Vector3(0.12 * (k - 1), k * 0.9, 0.1), 0.05)
		n.add_child(KIT.mesh_node(s3, KIT.vc_mat(), "chunks", false))
	return n

func _old_building(o: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.name = o.id
	var pts: PackedVector2Array = o.pts
	var lo := INF
	for q in pts: lo = minf(lo, gy(q))
	var st := KIT.begin()
	var col := Color("b9a58c")
	var seed := fposmod(float(str(o.id).hash() % 101) / 101.0, 1.0)
	var y0 := lo - 1.5
	var y1: float = lo + float(o.h)
	var H := y1 - y0
	for i in pts.size():
		var a := pts[i]
		var b := pts[(i + 1) % pts.size()]
		var dd := b - a
		var nn := Vector3(dd.y, 0, -dd.x).normalized()
		var mid: Vector2 = (a + b) * 0.5 - o.xz
		if nn.dot(Vector3(mid.x, 0, mid.y)) < 0.0: nn = -nn
		var L := dd.length()
		var q := [Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y)]
		var uv := [Vector2(0, -1.5), Vector2(L, -1.5), Vector2(L, H - 1.5), Vector2(0, H - 1.5)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.set_normal(nn)
			st.set_color(col)
			st.set_uv(uv[k])
			st.set_uv2(Vector2(seed, H - 1.5))
			st.add_vertex(q[k])
	var tri := Geometry2D.triangulate_polygon(pts)
	for k in tri:
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.set_uv(pts[k])
		st.set_uv2(Vector2(seed, H))
		st.add_vertex(Vector3(pts[k].x, y1, pts[k].y))
	var spec := {"id": "old", "win": [3.0, 3.2], "lit": 0.35, "glass": "2b3640", "accent": "d8cfbf", "kind": "old"}
	n.add_child(KIT.mesh_node(st, KIT.facade_mat(spec), "walls"))
	# collider: the footprint's bounding box in its own long-edge frame is close enough for these three boxes
	var c: Vector2 = o.xz
	var best := 0.0
	var ax := Vector2.RIGHT
	for i in pts.size():
		var e := pts[(i + 1) % pts.size()] - pts[i]
		if e.length() > best:
			best = e.length()
			ax = e.normalized()
	var pr := Vector2(-ax.y, ax.x)
	var lo2 := Vector2(INF, INF)
	var hi2 := Vector2(-INF, -INF)
	for q in pts:
		var l := Vector2((q - c).dot(ax), (q - c).dot(pr))
		lo2 = Vector2(minf(lo2.x, l.x), minf(lo2.y, l.y))
		hi2 = Vector2(maxf(hi2.x, l.x), maxf(hi2.y, l.y))
	var mid2 := c + ax * (lo2.x + hi2.x) * 0.5 + pr * (lo2.y + hi2.y) * 0.5
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(hi2.x - lo2.x, float(o.h) + 1.5, hi2.y - lo2.y)
	cs.shape = sh
	cs.transform = Transform3D(Basis(Vector3.UP, atan2(-ax.y, ax.x)), Vector3(mid2.x, (y0 + y1) * 0.5 + 0.75, mid2.y))
	cs.name = "old_" + str(o.id)
	body.add_child(cs)
	n.set_meta("collider", cs)
	n.set_meta("base", lo)
	return n

func _dig(d: Dictionary):
	var stage_i: int = district.STAGES.find(str(d.stage))
	if stage_i < 1: return
	for g in district.data.garage.sections:
		var f := clampf(float(d.dig.get(g.id, 0.0)), 0.0, 1.0)
		_add(dig_node(g, f), str(g.id), 1200.0)
	_ramp()  # the garage starts from its ramp on Calvin St

# A garage bay: dark excavation that deepens in tone as it is dug, with stepped benches; once dug, a concrete deck.
func dig_node(g: Dictionary, f: float) -> Node3D:
	var n := Node3D.new()
	n.name = str(g.id)
	var r: Array = g.rect
	var st := KIT.begin()
	if f >= 1.0:
		var s2 := KIT.begin()
		for part in _bay_parts(r):
			var w := PackedVector2Array()
			for q in part: w.append(district.to_world_uv(q))
			KIT.drape_poly(st, w, park_drape(.08), 0.0, DECK, 1.5)
			var u: float = r[0] + 4.0
			while u < r[2] - 2.0:  # the deck's expansion joints
				for line in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([Vector2(u, r[1] + 0.5), Vector2(u, r[3] - 0.5)]), part):
					if line.size() > 1: KIT.ribbon(s2, [district.to_world_uv(line[0]), district.to_world_uv(line[-1])], 0.15, park_drape(.12), 0.0, DECK.darkened(0.25), 1.5)
				u += 8.0
		n.add_child(KIT.mesh_node(s2, KIT.vc_mat(), "joints", false))
	else:
		var rings := 1 + int(f * 4.0)
		for k in rings:  # concentric benches, darker toward the bottom
			var ins: float = 2.0 + k * 3.5
			var rr := [r[0] + ins, r[1] + ins, r[2] - ins, r[3] - ins]
			if rr[2] - rr[0] < 3.0 or rr[3] - rr[1] < 3.0: break
			for part in _inside_fence(rr if k > 0 else r):  # over the site's dirt (_lot_remains), or nobody sees the digging
				var w := PackedVector2Array()
				for q in part: w.append(district.to_world_uv(q))
				KIT.drape_poly(st, w, Callable(self, "gy"), _ground_lift + 0.14 + 0.02 * k, Color.WHITE.darkened(0.12 + 0.12 * k), 3.0)
		# the spoil heap beside the bay grows as it is dug
		if f > 0.0:
			var c: Vector2 = district.to_world_uv(Vector2(r[2] - 4.0, r[1] + 3.0))
			heap(st, Vector3(c.x, gy(c) + 0.05, c.y), Vector3(4.4, 2.6 * f + 0.4, 3.6), 5, Color.WHITE)
	n.add_child(KIT.mesh_node(st, earth_mat() if f < 1.0 else KIT.vc_mat(0.95), "bay", false))
	n.set_meta("f", f)
	return n

# The part of a bay's deck that is laid: all of it, but under the park only what the plaza and the lawns will cover. (The
# park bay's rectangle reaches over East Camperdown Way: its pale deck used to lie across the open street.)
func _bay_parts(r: Array) -> Array:
	var whole := PackedVector2Array([Vector2(r[0], r[1]), Vector2(r[2], r[1]), Vector2(r[2], r[3]), Vector2(r[0], r[3])])
	var parts := []
	var beds := [district.data.park.plaza]
	for l in district.data.park.lawns: beds.append(l.pts)
	for bed in beds:
		var ring := PackedVector2Array()
		for q in bed: ring.append(KIT_v2(q))
		for part in Geometry2D.intersect_polygons(whole, ring):
			if part.size() > 2 and absf(_ring_area(part)) > 4.0: parts.append(part)
	return parts if not parts.is_empty() else [whole]

# The part of a bay that lies inside the hoarding: the park bay's rectangle reaches over East Camperdown Way, and while it
# was being dug the cars there drove on soil.
func _inside_fence(r: Array) -> Array:
	var whole := PackedVector2Array([Vector2(r[0], r[1]), Vector2(r[2], r[1]), Vector2(r[2], r[3]), Vector2(r[0], r[3])])
	var parts := []
	for yard in Geometry2D.offset_polygon(district.ring_local, -1.2): parts.append_array(Geometry2D.intersect_polygons(whole, yard))
	return parts

static func _ring_area(ring: PackedVector2Array) -> float:
	var a := 0.0
	for i in ring.size(): a += ring[i].cross(ring[(i + 1) % ring.size()])
	return a * 0.5

func _ramp():
	var rp: Dictionary = district.data.garage.ramp
	var q: Vector2 = district.to_world_uv(Vector2(float(rp.u), float(rp.v)))
	var w := float(rp.size[0])
	var b: Basis = district.frame.basis.rotated(Vector3.UP, deg_to_rad(float(rp.rot)))
	var xf := Transform3D(b, Vector3(q.x, gy(q) + .55, q.y))
	var driveway_height := func(local: Vector2) -> float:
		var pt := xf * Vector3(local.x, 0, local.y)
		var ground := park_ground(Vector2(pt.x, pt.z), .055) - xf.origin.y
		var deck := -.54 * (local.x / w + .5)
		return lerpf(maxf(deck, ground), ground, smoothstep(-w*.2, w*.5, local.x))
	var n := KIT.ramp(w, float(rp.size[1]), int(district.data.garage.spaces), driveway_height)
	n.transform = xf
	_add(n, "ramp", 700.0)
	add_colliders(n)

# --- buildings ---------------------------------------------------------------------------------------------------------
func building_xf(sp: Dictionary, u: float, v: float, rot: float) -> Transform3D:
	var q: Vector2 = district.to_world_uv(Vector2(u, v))
	var b: Basis = district.frame.basis.rotated(Vector3.UP, deg_to_rad(-rot))
	var lo := INF
	var hi := -INF
	var probes := [Vector2.ZERO]
	for poly in KIT.footprints(sp):
		for c in poly: probes.append(c)
	for c in probes:
		var l: Vector3 = b * Vector3(c.x, 0, c.y)
		var y := gy(q + Vector2(l.x, l.z))
		lo = minf(lo, y)
		hi = maxf(hi, y)
	return Transform3D(b, Vector3(q.x, lo + 0.35 * (hi - lo), q.y))

func building_node(id: String, pl: Dictionary) -> Node3D:
	var sp: Dictionary = district.spec(id)
	var n := KIT.building(sp)
	n.transform = building_xf(sp, float(pl.u), float(pl.v), float(pl.get("rot", 0.0)))
	return n

func _buildings(d: Dictionary):
	for id in d.placed:
		var n := building_node(str(id), d.placed[id])
		_add(n, "bld_" + str(id), 4000.0)
		add_colliders(n)
		skybridge_for(str(id), d)

# Static trimesh colliders from the building's solid meshes (walls, slabs, stairs; not glow or rails).
func add_colliders(n: Node3D):
	for c in n.get_children():
		if c is MeshInstance3D and c.name in ["facade", "curtain", "stone", "detail", "ramp"] and c.mesh:
			var cs := CollisionShape3D.new()
			cs.name = "%s_%s" % [n.name, c.name]
			cs.shape = c.mesh.create_trimesh_shape()
			cs.transform = n.transform * c.transform
			body.add_child(cs)

# A building with "skybridge" {to [u, v], y, width}: a glass bridge from its nearest face to that fixed point
# (the Hotel Annex to the Bowater Building hotel across Falls St). Skipped if the building was put somewhere far.
func skybridge_for(id: String, d: Dictionary):
	var sp: Dictionary = district.spec(id)
	if not sp.has("skybridge") or not d.placed.has(id): return
	var n: Node3D = items.get("bld_" + id)
	if n == null: return
	var sb: Dictionary = sp.skybridge
	var tw: Vector2 = district.to_world_uv(KIT_v2(sb.to))
	var tl := n.transform.affine_inverse() * Vector3(tw.x, n.position.y, tw.y)
	var best := Vector2.ZERO
	var bd := INF
	for poly in KIT.footprints(sp):
		for i in poly.size():
			var q := Geometry2D.get_closest_point_to_segment(Vector2(tl.x, tl.z), poly[i], poly[(i + 1) % poly.size()])
			if q.distance_to(Vector2(tl.x, tl.z)) < bd:
				bd = q.distance_to(Vector2(tl.x, tl.z))
				best = q
	if bd > 45.0 or bd < 2.0: return
	var pa := n.transform * Vector3(best.x, 0, best.y)
	var y := n.position.y + float(sb.y)
	pa.y = y
	var pb := Vector3(tw.x, y, tw.y)
	var bn := KIT.skybridge(pa, pb, float(sb.width))
	_add(bn, "skybridge", 2500.0)
	_box_collider(Transform3D(bn.basis, bn.position), Vector3(float(bn.get_meta("len")), 0.6, float(sb.width)), "skybridge")
	_box_collider(Transform3D(bn.basis, bn.position + Vector3(0, 3.6, 0)), Vector3(float(bn.get_meta("len")), 0.5, float(sb.width)), "skybridge_roof")

# --- the park ----------------------------------------------------------------------------------------------------------
func _park(d: Dictionary, finished: bool):
	var data: Dictionary = district.data
	var any_lawn := false
	for l in data.park.lawns:
		if d.done.has(l.id):
			any_lawn = true
			_add(lawn_node(l), str(l.id), 1500.0)
	if any_lawn or finished:
		_plaza()
	for i in data.park.trees.size():
		var id := "tree_%d" % i
		if d.done.has(id): _add(tree_node(i), id)
	for p in data.park.paths:
		var drawn = d.get("drawn", {}).get(p.id) if d.get("drawn") is Dictionary else null
		if drawn is Array and drawn.size() >= 2:  # b93: the path the player rode (district/jobs/paths_job.gd)
			_add(drawn_path_node(p, drawn), str(p.id), 900.0)
			continue
		var n := int(d.paths.get(p.id, 0))
		for k in range(1, n + 1):
			_add(path_node(p, k), "%s:%d" % [p.id, k], 900.0)
	if d.done.has("overlook"): _add(overlook_node(), "overlook", 800.0)

func lawn_world(l: Dictionary) -> PackedVector2Array:
	var w := PackedVector2Array()
	for q in l.pts: w.append(district.to_world_uv(KIT_v2(q)))
	return w

# --- the site's drawn surface (b95) -------------------------------------------------------------------------------------
func _index_site(mi: Node3D):
	var m: MeshInstance3D = mi as MeshInstance3D
	if m == null or m.mesh == null: return
	for si in m.mesh.get_surface_count():
		var arrays: Array = m.mesh.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var idx = arrays[Mesh.ARRAY_INDEX]
		var indexed: bool = idx is PackedInt32Array and idx.size() > 0
		var count: int = idx.size() if indexed else verts.size()
		for t in range(0, count, 3):
			var a: Vector3 = verts[idx[t]] if indexed else verts[t]
			var b: Vector3 = verts[idx[t + 1]] if indexed else verts[t + 1]
			var c: Vector3 = verts[idx[t + 2]] if indexed else verts[t + 2]
			var tri := [a, b, c]
			for i in range(floori(minf(a.x, minf(b.x, c.x)) / 4.0), floori(maxf(a.x, maxf(b.x, c.x)) / 4.0) + 1):
				for j in range(floori(minf(a.z, minf(b.z, c.z)) / 4.0), floori(maxf(a.z, maxf(b.z, c.z)) / 4.0) + 1):
					_site_tris.get_or_add(Vector2i(i, j), []).append(tri)

# The top of what is drawn at xz: the terrain, or the site's dirt and tyre tracks where they are down.
func site_top(xz: Vector2) -> float:
	var y := gy(xz)
	for tri in _site_tris.get(Vector2i(floori(xz.x / 4.0), floori(xz.y / 4.0)), []):
		var a: Vector3 = tri[0]; var b: Vector3 = tri[1]; var c: Vector3 = tri[2]
		var a2 := Vector2(a.x, a.z)
		var area := Vector2(b.x - a.x, b.z - a.z).cross(Vector2(c.x - a.x, c.z - a.z))
		if absf(area) < 1e-6: continue
		var wb := (xz - a2).cross(Vector2(c.x - a.x, c.z - a.z)) / area
		var wc := Vector2(b.x - a.x, b.z - a.z).cross(xz - a2) / area
		if wb >= -1e-4 and wc >= -1e-4 and wb + wc <= 1.0001:
			y = maxf(y, a.y * (1.0 - wb - wc) + b.y * wb + c.y * wc)
	return y

# Where a park surface lies at xz: `lift` over the terrain, and over the site's dirt and tracks while they are down (the
# same order of layers kept: plaza, lawn, border, path).
func park_ground(xz: Vector2, lift: float) -> float:
	var y := gy(xz) + lift
	if _site_tris.is_empty(): return y
	return maxf(y, site_top(xz) + OVER_SITE + lift - _ground_lift)

# park_ground(_, lift) as a drape callable, remembered per point (a drape asks for each shared vertex several times).
func park_drape(lift: float) -> Callable:
	var seen := {}
	return func(xz: Vector2) -> float:
		if not seen.has(xz): seen[xz] = park_ground(xz, lift)
		return seen[xz]

# The lawn grass every other lawn in town has (its colour follows the season); the plain green only where no world is built.
func grass_mat() -> Material:
	var world: Node = district.main.get_node_or_null("World") if district.main else null
	return world._berm_grass_mat() if world and world.terrain else KIT.vc_mat(0.95)

func lawn_node(l: Dictionary) -> Node3D:
	var w := lawn_world(l)
	var st := KIT.begin()
	KIT.drape_poly(st, w, park_drape(LAWN_LIFT), 0.0, LAWN, LAWN_SEG)
	var s2 := KIT.begin()  # a paver border
	var loop := []
	for q in w: loop.append(q)
	loop.append(w[0])
	KIT.ribbon(s2, loop, 0.6, park_drape(_ground_lift + 0.06), 0.0, PAVING.darkened(0.08), LAWN_SEG)
	var n := Node3D.new()
	n.name = str(l.id)
	n.add_child(KIT.mesh_node(st, grass_mat(), "grass", false))
	n.add_child(KIT.mesh_node(s2, KIT.vc_mat(0.9), "border", false))
	var cc := Vector2.ZERO
	for q in w: cc += q
	cc /= maxf(1.0, w.size())
	n.set_meta("centre", Vector3(cc.x, gy(cc), cc.y))
	return n

func _plaza():
	var w := PackedVector2Array()
	for q in district.data.park.plaza: w.append(district.to_world_uv(KIT_v2(q)))
	var st := KIT.begin()
	var surface := park_drape(.13)
	KIT.drape_poly(st, w, surface, 0.0, PAVING, 1.0)
	# The entrance walk joins the terrace to the first point of both rider paths.
	KIT.ribbon(st, [district.to_world_uv(Vector2(100,104)), district.to_world_uv(Vector2(100,118))], 4.8, surface, .035, PAVING, 1.0)
	var patio := PackedVector2Array()
	for q in [Vector2(115,110),Vector2(133,110),Vector2(133,138),Vector2(115,138)]:
		patio.append(district.to_world_uv(q))
	KIT.drape_poly(st, patio, surface, .05, PAVING, 1.0)
	KIT.ribbon(st,[district.to_world_uv(Vector2(112,103)),district.to_world_uv(Vector2(118,111))],3.6,surface,.09,PAVING,1.0)
	var brick := ShaderMaterial.new()
	brick.shader = preload("res://district/terrace.gdshader")
	_add(KIT.mesh_node(st, brick, "plaza", false), "plaza", 1200.0)

static func KIT_v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))

func tree_node(i: int) -> Node3D:
	var q: Vector2 = district.to_world_uv(KIT_v2(district.data.park.trees[i]))
	var n := city_tree(PARK_TREES[i % PARK_TREES.size()], 4.8 + fposmod(i * 0.37, 1.0) * 1.8)
	n.position = Vector3(q.x, gy(q), q.y)
	n.rotation.y = i * 1.3
	n.name = "tree_%d" % i
	return n

# --- the city's trees and shrubs ----------------------------------------------------------------------------------------
static var _green := {}  # foliage file -> [mesh, its place in the file, material]
static func _leafy(id: String) -> Array:
	var path := Canopy.src("res://assets/v2/foliage/%s%s.glb" % ["" if id.begins_with("shrub") else "ps2/", id])
	if not _green.has(path) and ResourceLoader.exists(path):
		var src: Node = load(path).instantiate()
		for m: MeshInstance3D in src.find_children("*", "MeshInstance3D", true, false):
			if m.mesh == null: continue
			var xf := m.transform
			var up := m.get_parent()
			while up is Node3D and up != src:
				xf = (up as Node3D).transform * xf
				up = up.get_parent()
			_green[path] = [m.mesh, xf, Canopy.material(path, Canopy.season) if path.begins_with(Canopy.DIR) else null]
			break
		src.free()
	return _green.get(path, [])

# One city tree, `height` metres tall: the full tree to the distance the city's own change at, then the light one, which
# also casts the full one's shadow.
func city_tree(id: String, height: float) -> Node3D:
	var root := Node3D.new()
	root.name = "tree"
	var world: Node = district.host()
	var near := float(world.tier.full) if world and world.get("tier") is Dictionary and world.tier.has("full") else 60.0
	var k := height / maxf(1.0, Canopy.limbed_height(id))
	for part in [[id, 0.0, near, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF],
			[id + "_lod1", 0.0, near, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY],
			[id + "_lod1", near, TREE_END, GeometryInstance3D.SHADOW_CASTING_SETTING_ON]]:
		var leafy := _leafy(part[0])
		if leafy.is_empty(): continue
		var m := MeshInstance3D.new()
		m.mesh = leafy[0]
		m.transform = Transform3D(Basis.from_scale(Vector3.ONE * k), Vector3.ZERO) * leafy[1]
		if leafy[2]: m.material_override = leafy[2]
		m.visibility_range_begin = part[1]
		m.visibility_range_end = part[2]
		m.cast_shadow = part[3]
		if world and world.has_method("_tree_layers"): m.layers = world._tree_layers("nature_district")
		root.add_child(m)
	return root

# Shrubs of one kind at `spots` (Transform3D, on the ground), in two meshes: near and far.
func _shrubs(id: String, spots: Array, label: String):
	if spots.is_empty(): return
	var mid := Vector3.ZERO
	for xf in spots: mid += xf.origin
	mid /= spots.size()
	var reach := 0.0
	for xf in spots: reach = maxf(reach, mid.distance_to(xf.origin))
	var twin := not _leafy(id + "_lod1").is_empty()  # the hedge has none: it stays to 200 m
	for part in [[id, 0.0, SHRUB_NEAR + reach if twin else 200.0], [id + "_lod1", SHRUB_NEAR + reach, 350.0]]:
		var leafy := _leafy(part[0])
		if leafy.is_empty(): continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = leafy[0]
		mm.instance_count = spots.size()
		for i in spots.size(): mm.set_instance_transform(i, spots[i] * leafy[1])
		var n := MultiMeshInstance3D.new()
		n.name = label if part[1] == 0.0 else label + "_far"
		n.multimesh = mm
		if leafy[2]: n.material_override = leafy[2]
		n.visibility_range_begin = part[1]
		n.visibility_range_end = part[2]
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if part[1] == 0.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add(n)

func path_node(p: Dictionary, k: int) -> Node3D:
	var a: Vector2 = district.to_world_uv(KIT_v2(p.nodes[k - 1]))
	var b: Vector2 = district.to_world_uv(KIT_v2(p.nodes[k]))
	var st := KIT.begin()
	KIT.ribbon(st, [a, b], 3.2, park_drape(_ground_lift + 0.08), 0.0, PATH, 3.0)
	var n := KIT.mesh_node(st, KIT.vc_mat(0.85), "%s_%d" % [p.id, k], false)
	var holder := Node3D.new()
	holder.name = "%s:%d" % [p.id, k]
	holder.add_child(n)
	holder.set_meta("a", a)
	holder.set_meta("b", b)
	return holder

func drawn_path_node(p: Dictionary, pts: Array) -> Node3D:
	var w: Array = []
	for q in pts: w.append(Vector2(float(q[0]), float(q[1])))
	var st := KIT.begin()
	KIT.ribbon(st, w, 3.0, park_drape(_ground_lift + 0.08), 0.0, PATH, 3.0)
	return KIT.mesh_node(st, KIT.vc_mat(0.85), "%s_drawn" % p.id, false)

func overlook_node() -> Node3D:
	var o: Dictionary = district.data.park.overlook
	var q: Vector2 = district.to_world_uv(Vector2(float(o.u), float(o.v)))
	# Run the boardwalk out from the trailhead. Its open side sits level
	# with the path and its piles reach down the sloping riverbank.
	var back: Vector2 = district.to_world_uv(Vector2(float(o.u), float(o.v) - float(o.size[1]) * .5))
	# At the crest the bank also falls across the trail. Fan the deck
	# downhill so neither corner of the opening gets buried.
	var across: Vector2 = (q - back).normalized().orthogonal()
	var forward := (q - back).normalized()
	var grade := Vector2(gy(back-across*2)-gy(back+across*2),gy(back-forward*2)-gy(back+forward*2))
	var dir := (forward + across * clampf(grade.x/maxf(.1,grade.y),-.9,.9)).normalized()
	q = back + dir * float(o.size[1]) * .5
	var n := KIT.overlook(float(o.size[0]), float(o.size[1]), 6.0)
	n.position = Vector3(q.x, park_ground(back, _ground_lift + .08) - .21, q.y)
	n.rotation.y = atan2(-dir.x, -dir.y)
	var lbl := Label3D.new()
	lbl.text = str(o.name)
	lbl.font_size = 48
	lbl.pixel_size = 0.006
	lbl.modulate = Color("f1ead8")
	lbl.outline_modulate = Color("1f3029")
	lbl.outline_size = 8
	lbl.position = Vector3(0, 1.5, float(o.size[1]) * 0.5)
	n.add_child(lbl)
	_box_collider(Transform3D(n.basis, n.position + Vector3(0, -.04, 0)), Vector3(float(o.size[0]), 0.5, float(o.size[1])), "overlook")
	return n

# --- construction and the finished extras ------------------------------------------------------------------------------
func _cranes(d: Dictionary):
	var spots := [Vector2(78, -2), Vector2(96, 30)]
	for i in spots.size():
		var q: Vector2 = district.to_world_uv(spots[i])
		var c := KIT.crane(54.0 + i * 8.0, 34.0)
		c.position = Vector3(q.x, gy(q), q.y)
		c.get_node("slew").rotation.y = 0.8 + i * 2.1
		_add(c, "crane_%d" % i, 2500.0)

func _finished_extras(d: Dictionary):
	var data: Dictionary = district.data
	# Fixtures follow the saved ride, including curves where the rider went
	# around a slope. Space them by distance, never by the number of samples.
	var lamps := []
	var walks := []
	for path in data.park.paths:
		var points := _walk_points(d, path)
		walks.append(points)
		var distance := 8.0
		var index := 0
		for k in range(1, points.size()):
			var a: Vector2 = points[k-1]
			var delta: Vector2 = points[k] - a
			var along := delta.normalized()
			while distance < delta.length():
				var side := along.orthogonal() * (1.0 if index % 2 else -1.0)
				var q := a + along * distance + side * 2.65
				# Leave the street crossing and the far river bank free of furniture.
				if Geometry2D.is_point_in_polygon(q, district.ring) and lamps.size() < 24:
					lamps.append([q, along, index % 2 == 0, -side])
				distance += 15.0
				index += 1
			distance -= delta.length()
	var posts := []
	var benches := []
	for l in lamps:
		var q: Vector2 = l[0]
		if not _beside_walk(q, walks, 2.1): continue
		if posts.any(func(xf): return xf.origin.distance_squared_to(Vector3(q.x,gy(q),q.y)) < 36.0): continue
		posts.append(Transform3D(Basis.IDENTITY, Vector3(q.x, gy(q), q.y)))
		if l[2]:  # a bench beside it, looking at the path, its flower pots at both ends
			var bq: Vector2 = q + l[1] * 3.6 - l[3] * 0.5
			if not Geometry2D.is_point_in_polygon(bq, district.ring): continue
			if not _beside_walk(bq, walks, 2.6) or not _beside_walk(bq + l[1]*1.8, walks, 2.3) or not _beside_walk(bq - l[1]*1.8, walks, 2.3): continue
			var seat := Transform3D(Basis(Vector3.UP, atan2(l[3].x, l[3].y)), Vector3(bq.x, gy(bq), bq.y))
			benches.append(seat)
			_box_collider(seat * Transform3D(Basis.IDENTITY, Vector3(0, 0.45, 0)), Vector3(3.6, 0.9, 0.8), "park_bench")
	_set_out(LAMP, posts, "park_lamps", 500.0)
	_set_out(BENCH, benches, "benches", 250.0)
	# the park pavilion (the plan's park-side Tenant), boulders and cafe tables on the park side (FPCC drawing 3)
	var pv: Dictionary = data.park.get("pavilion", {})
	if not pv.is_empty():
		var pr: Array = pv.rect
		var center := Vector2((pr[0] + pr[2]) * .5, (pr[1] + pr[3]) * .5)
		var pw: Vector2 = district.to_world_uv(center)
		var y0 := gy(pw)
		var sz := Vector3(pr[2]-pr[0], float(pv.height), pr[3]-pr[1])
		var pn := KIT.park_pavilion(sz)
		pn.transform = Transform3D(district.frame.basis, Vector3(pw.x, y0, pw.y))
		_add(pn, "pavilion", 600.0)
		# A shaded walk runs around the kiosk. Only the counter and its posts are solid.
		_box_collider(pn.transform * Transform3D(Basis.IDENTITY,Vector3(0,1,0)), Vector3(sz.x-5.0,7.0,sz.z-6.0), "pavilion")
		for x in [-1,1]:
			for z in [-1,1]:
				var foot := Vector3(x*(sz.x*.5-.45),1,z*(sz.z*.5-.45))
				_box_collider(pn.transform * Transform3D(Basis.IDENTITY,foot),Vector3(.4,7,.4),"pavilion_post")
	var rocks := []
	var tables := []
	for b in data.park.get("boulders", []):
		var q: Vector2 = district.to_world_uv(KIT_v2(b))
		if not _beside_walk(q, walks, 3.2): continue
		var turn: float = q.x * 1.7
		rocks.append(Transform3D(Basis(Vector3.UP, turn).scaled(Vector3(1.5, 1.05, 1.2)), Vector3(q.x, gy(q) + 0.25, q.y)))
		rocks.append(Transform3D(Basis(Vector3.UP, turn + 2.0).scaled(Vector3(0.8, 0.6, 0.7)), Vector3(q.x + 1.7, gy(q + Vector2(1.7, 0.9)) + 0.12, q.y + 0.9)))
	if not pv.is_empty():  # cafe tables before the pavilion
		var pr: Array = pv.rect
		for k in 3:
			var tq: Vector2 = district.to_world_uv(Vector2(lerpf(pr[0], pr[2], 0.2 + 0.3 * k), pr[3] + 3.0))
			tables.append(Transform3D(Basis(Vector3.UP, k * 0.9), Vector3(tq.x, gy(tq) + .18, tq.y)))
	_set_out(_site_thing("boulder"), rocks, "boulders", 400.0, KIT.vc_mat(0.95))
	# a district plaque where the "Future home" sign stood
	var q: Vector2 = district.sign_xz()
	var s: Dictionary = data.before.sign
	var n := KIT.sign_board(["Falls Park", "Conference District"], 4.2)
	n.position = Vector3(q.x, gy(q), q.y)
	var f := Vector2(float(s.face[0]), float(s.face[1])).normalized()
	n.rotation.y = atan2(f.x, f.y)
	_add(n, "plaque", 300.0)
	# Frame the cafe rather than leaving planters inside the ballroom.
	var planters := []
	for pt in [Vector2(56,102), Vector2(62,103), Vector2(89,101), Vector2(96,99), Vector2(106,99), Vector2(112,99)]:
		var c: Vector2 = district.to_world_uv(pt)
		if not _beside_walk(c, walks, 2.5): continue
		planters.append(Transform3D(district.frame.basis, Vector3(c.x, gy(c)+.12, c.y)))
	for pt in [Vector2(66,102), Vector2(72,103), Vector2(79,103), Vector2(85,101)]:
		var tq: Vector2 = district.to_world_uv(pt)
		if _beside_walk(tq, walks, 3.0):
			tables.append(Transform3D(district.frame.basis, Vector3(tq.x, gy(tq)+.13, tq.y)))
	_set_out(BISTRO, tables, "cafe_tables", 160.0)
	_set_out(TOWN.PLANTER, planters, "planters", 350.0)
	_lawn_planting(d, walks)

func _walk_points(d: Dictionary, path: Dictionary) -> PackedVector2Array:
	var points := PackedVector2Array()
	var drawn = d.drawn.get(path.id) if d.get("drawn") is Dictionary else null
	if drawn is Array and drawn.size() >= 2:
		for q in drawn: points.append(KIT_v2(q))
	else:
		for q in path.nodes: points.append(district.to_world_uv(KIT_v2(q)))
	return points

static func _beside_walk(q: Vector2, walks: Array, clearance: float) -> bool:
	for path in walks:
		for i in range(1, path.size()):
			if Geometry2D.get_closest_point_to_segment(q,path[i-1],path[i]).distance_to(q) < clearance: return false
	return true

# b36 resume (Bennett: never sparse): the finished Open Park gets the planting of the FPCC drawings: shade trees through
# the lawns (on a jittered 11 m grid, clear of the paths, the planned trees and the lawn edges), shrub borders and
# flower beds along each lawn's edge.
var lawn_trees := 0  # shade trees planted through the lawns (checks read it)
func _lawn_planting(d: Dictionary, walks: Array):
	var data: Dictionary = district.data
	var beds := KIT.begin()
	var avoid := PackedVector2Array()
	for t in data.park.trees: avoid.append(KIT_v2(t))
	var legs := []
	for path in walks:
		for k in range(1, path.size()): legs.append([district.to_local_uv(path[k-1]), district.to_local_uv(path[k])])
	var pavilion: Array = data.park.pavilion.rect
	var shade := Rect2(pavilion[0], pavilion[1], pavilion[2]-pavilion[0], pavilion[3]-pavilion[1]+4.0).grow(2.5)
	legs.append([Vector2(112,103),Vector2(118,111)])
	legs.append([Vector2(100,104),Vector2(100,118)])
	var ov: Dictionary = data.park.overlook
	avoid.append(Vector2(float(ov.u), float(ov.v)))
	var n_tree := 0
	for l in data.park.lawns:
		if not d.done.has(l.id): continue
		var poly: PackedVector2Array = district.lawn_poly(l)
		var lb := Rect2(poly[0], Vector2.ZERO)
		for q in poly: lb = lb.expand(q)
		# shade trees
		var u := lb.position.x + 5.0
		while u < lb.end.x - 3.0:
			var v := lb.position.y + 5.0
			while v < lb.end.y - 3.0:
				var h := absi(hash(Vector2i(roundi(u), roundi(v))))
				var q := Vector2(u + float(h % 7) - 3.0, v + float((h / 7) % 7) - 3.0)
				v += 11.0
				if shade.has_point(q) or not Geometry2D.is_point_in_polygon(q, poly) or _edge_dist(q, poly) < 3.2: continue
				var ok := true
				for a in avoid:
					if a.distance_to(q) < 6.5: ok = false
				for lg in legs:
					if Geometry2D.get_closest_point_to_segment(q, lg[0], lg[1]).distance_to(q) < 3.8: ok = false
				if not ok: continue
				avoid.append(q)
				var w: Vector2 = district.to_world_uv(q)
				var t := city_tree(LAWN_TREES[(h / 49) % LAWN_TREES.size()], 6.0 + float(h % 5) * 0.6)
				t.transform = Transform3D(Basis(Vector3.UP, float(h % 628) * 0.01), Vector3(w.x, gy(w), w.y))
				_add(t)
				n_tree += 1
			u += 11.0
		# shrub borders and flower beds just inside the paver edge
		var green := []
		var flowering := []
		for i in poly.size():
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[(i + 1) % poly.size()]
			var L := a.distance_to(b)
			var steps := int(L / 5.0)
			var inward := Vector2(-(b - a).y, (b - a).x).normalized()
			var mid := (a + b) * 0.5
			if not Geometry2D.is_point_in_polygon(mid + inward * 2.0, poly): inward = -inward
			for k in range(1, steps):
				var q: Vector2 = a.lerp(b, float(k) / steps) + inward * 1.6
				var near_path := false
				for lg in legs:
					if Geometry2D.get_closest_point_to_segment(q, lg[0], lg[1]).distance_to(q) < 3.5: near_path = true
				if near_path or shade.has_point(q): continue
				var w: Vector2 = district.to_world_uv(q)
				var y := gy(w) + _ground_lift
				var hh := absi(hash(Vector2i(roundi(q.x * 3.0), roundi(q.y * 3.0))))
				var bush := Transform3D(Basis(Vector3.UP, float(hh % 628) * 0.01).scaled(Vector3.ONE * (0.95 + float(hh % 7) * 0.06)), Vector3(w.x, y - _ground_lift, w.y))
				KIT.prism(beds, Vector3(w.x, y, w.y), 1.3, 0.08, Color("5a4434"), 10)  # mulch
				if hh % 3 == 0: flowering.append(bush)
				else: green.append(bush)
		_shrubs("shrub_round", green, "%s_shrubs" % l.id)
		_shrubs("shrub_flowering", flowering, "%s_flowers" % l.id)
	lawn_trees = n_tree
	_add(KIT.mesh_node(beds, KIT.vc_mat(0.9), "lawn_beds", false), "", 450.0)

static func _edge_dist(q: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		best = minf(best, Geometry2D.get_closest_point_to_segment(q, poly[i], poly[(i + 1) % poly.size()]).distance_to(q))
	return best
