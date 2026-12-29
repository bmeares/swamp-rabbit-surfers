extends "res://world/trail_decks.gd"
## Cleveland Park Swamp Rabbit Trail & Richland Creek crossings (Greenville, SC).
## 1) Twin parallel pedestrian/bike bridges over the Reedy River by Greenville Zoo
##    (trail[30] west timber-deck span replacing the mis-seated generic truss, and
##    trail[31] east concrete-deck companion span) plus bank-to-bank landings and
##    riverbank retaining walls on the approaches along trail[29] and trail[32].
## 2) Richland Creek crossing beside Cleveland Park Drive (road[1840] road bridge
##    and trail[33] concrete trail bridge with park railings, preserving the open
##    Richland Creek channel underneath and on both banks).
## References: SC RFA winter orthoimagery (zoom 20), OSM ways 37058205, 1582046381,
## 65698523, 65698531, 1005382838.

const Grounds = preload("res://world/unity_grounds.gd")
const RichlandCreek = preload("res://world/richland_creek.gd")

const REEDY_NORTH := Vector2(1116.1, 126.5)
const REEDY_SOUTH := Vector2(1130.7, 161.1)
const WEST_A := Vector2(1110.9, 135.2)
const WEST_B := Vector2(1130.7, 161.1)
const EAST_A := Vector2(1116.1, 126.5)
const EAST_B := Vector2(1132.7, 149.3)
const EAST_C := Vector2(1137.2, 154.5)

const Y_NORTH_BED := -18.25
const Y_SOUTH_BED := -17.06
const TRAIL_LIFT := 0.20

const CPD_A := Vector2(1272.6, -0.4)
const CPD_B := Vector2(1261.4, -3.0)
const CPD_YA := -19.35
const CPD_YB := -18.87

const RICH_W0 := Vector2(1254.3, 2.1)
const RICH_A := Vector2(1257.6, 2.54)
const RICH_M := Vector2(1265.5, 3.6)
const RICH_B := Vector2(1271.0, 5.1)
const RICH_E0 := Vector2(1280.0, 13.3)

const HW_REEDY := 2.20
const WEST_LANDING := 2.60
const HW_RICH := 2.08
const NO_PROFILE := {}
const BANK_END := Vector2(890.3, 354.45)
const NORTH_END := Vector2(1226.3, 55.9)
const RAMP_ENDS := [BANK_END, NORTH_END, RICH_W0, RICH_E0]
const PARK := Rect2(880., -10., 410., 375.)
const APRON := 1.4
const WEAR := .05
# The rendered approach and rider meet the physical deck together.
# Between junctions the regular trail sits 20 cm above the collision bed.
static func end_lift(p: Vector2) -> float:
	for end: Vector2 in RAMP_ENDS:
		var ds := p.distance_squared_to(end)
		if ds < 6. * 6.:
			return lerpf(WEAR, TRAIL_LIFT, smoothstep(2.25, 6., sqrt(ds)))
	return -1.

# Carry the road across the last raster cell of Richland Creek. The
# mapped bridge ends above the sloping bank. Use the same grade as
# the short support slab and blend into the next section of roadway.
static func road_bed(p: Vector2, ground: float) -> float:
	var dir := CPD_A.direction_to(CPD_B)
	var offset := p - CPD_B
	var s := offset.dot(dir)
	var d := absf(offset.cross(dir))
	if s < -.1 or s > 3. or d > 4.: return ground
	var cover := (1. - smoothstep(APRON, 3., s)) * (1. - smoothstep(3., 4., d))
	return lerpf(ground, CPD_YB, cover)


static func is_reedy_west(hit: Vector2) -> bool:
	return hit.distance_to(Geometry2D.get_closest_point_to_segment(hit, WEST_A, WEST_B)) < 6.0


static func near_street(p: Vector2) -> bool:
	return p.distance_squared_to(CPD_B) < 22.0 * 22.0


static func road_profile(street: String, pts: PackedVector2Array) -> Dictionary:
	if street != "Cleveland Park Drive" or pts.size() < 2:
		return NO_PROFILE
	if (pts[0].is_equal_approx(CPD_A) and pts[-1].is_equal_approx(CPD_B)) \
			or (pts[0].is_equal_approx(CPD_B) and pts[-1].is_equal_approx(CPD_A)):
		var forward := pts[0].is_equal_approx(CPD_A)
		return {"hw": 3.0, "y": [CPD_YA, CPD_YB] if forward else [CPD_YB, CPD_YA], "walk_m": 0.0, "thick": 0.50}
	return NO_PROFILE


static func support_approaches(world, pts: PackedVector2Array, profile: Dictionary) -> void:
	var heading := pts[0].direction_to(pts[-1])
	var basis := Basis.looking_at(Vector3(heading.x, 0.0, heading.y), Vector3.UP)
	for i in 2:
		var end_pt: Vector2 = pts[0] if i == 0 else pts[-1]
		var apron := APRON
		var center := end_pt + heading * apron * (-0.5 if i == 0 else 0.5)
		var slab := BoxShape3D.new()
		slab.size = Vector3(float(profile.hw) * 2.0, 0.22, apron + 0.06)
		var top: float = float(profile.y[i]) + float(world.Y.roads) - 0.015
		world._collide(slab, Transform3D(basis, Vector3(center.x, top - 0.11, center.y)))


## Localized terrain preparation: keep Reedy River and Richland Creek channels
## open underneath the bridge decks without flattening real banks.
static func grade(terrain: Node) -> void:
	var img: Image = terrain.get("img")
	if img == null:
		return
	var px: float = float(terrain.get("px"))
	var origin: Vector2 = terrain.get("origin")
	# 1) Reedy River double bridges: ensure dry bank pixels right at the
	# abutments stay clean and nothing pokes into the open channel spans.
	var reedy_box := Rect2(Vector2(1104.0, 120.0), Vector2(40.0, 52.0))
	var lo := Vector2i(((reedy_box.position - origin) / px).floor())
	var hi := Vector2i(((reedy_box.end - origin) / px).ceil())
	for j in range(maxi(0, lo.y), mini(hi.y + 1, img.get_height())):
		for i in range(maxi(0, lo.x), mini(hi.x + 1, img.get_width())):
			var p := origin + Vector2(i, j) * px
			var cur := img.get_pixel(i, j).r
			var y := cur
			# Keep any stray ridge pixel under the open West or East bridge spans below deck soffit.
			var dw := _seg_proj(p, WEST_A, WEST_B)
			if dw.x > 4.0 and dw.x < WEST_A.distance_to(WEST_B) - 4.0 and dw.y < 3.6:
				var deck_y := lerpf(Y_NORTH_BED + 0.03, Y_SOUTH_BED, dw.x / WEST_A.distance_to(WEST_B))
				y = minf(y, deck_y - 0.85)
			var de := _seg_proj(p, EAST_A, EAST_B)
			if de.x > 4.0 and de.x < EAST_A.distance_to(EAST_B) - 3.5 and de.y < 3.6:
				var deck_y := lerpf(Y_NORTH_BED, Y_SOUTH_BED - 0.10, de.x / EAST_A.distance_to(EAST_B))
				y = minf(y, deck_y - 0.85)
			if y != cur:
				img.set_pixel(i, j, Color(y, 0.0, 0.0))

	# 2) Richland Creek crossing: keep the creek channel cleanly below both the
	# Cleveland Park Drive slab and the trail[33] bridge deck, while keeping the
	# dry west/east approach cells seated cleanly at bank height.
	var rich_box := Rect2(Vector2(1254.0, -8.0), Vector2(48.0, 36.0))
	lo = Vector2i(((rich_box.position - origin) / px).floor())
	hi = Vector2i(((rich_box.end - origin) / px).ceil())
	for j in range(maxi(0, lo.y), mini(hi.y + 1, img.get_height())):
		for i in range(maxi(0, lo.x), mini(hi.x + 1, img.get_width())):
			var p := origin + Vector2(i, j) * px
			var cur := img.get_pixel(i, j).r
			var y := cur
			# Open creek channel under the road + trail decks (x in [1262, 1269], z in [-5, 6])
			if p.x >= 1262.0 and p.x <= 1269.0 and p.y >= -5.0 and p.y <= 6.0:
				var t_x := clampf((p.x - 1258.0) / 14.0, 0.0, 1.0)
				var deck_y := lerpf(-18.85, -19.36, t_x)
				y = minf(y, deck_y - 0.85)
			# Seat the west abutment corner (1260, -4) cleanly at road west-bank height.
			elif absf(p.x - 1260.0) < 0.5 and absf(p.y + 4.0) < 0.5:
				y = lerpf(cur, CPD_YB, 0.6)
			elif p.x > 1271.0:
				# The two arms of Lakehurst share a single ramp off the east
				# abutment. The diagonal feather leaves the lower trail in its bend.
				var weight := smoothstep(1271.0, 1276.0, p.x) * smoothstep(-8.0, -4.0, p.y)
				weight *= 1.0 - smoothstep(5.0, 11.0, p.y - (p.x - 1280.0) * 0.76)
				weight *= 1.0 - smoothstep(1296.0, 1302.0, p.x)
				var along := p.x - 0.25 * maxf(p.y - 1.0, 0.0)
				var road := lerpf(CPD_YA, -18.25, smoothstep(1275.0, 1296.0, along))
				y = lerpf(cur, road, weight)
			if y != cur:
				img.set_pixel(i, j, Color(y, 0.0, 0.0))
	RichlandCreek.grade(terrain)


static func _seg_proj(p: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var d := b - a
	var L := d.length()
	if L < 0.001:
		return Vector2(0.0, p.distance_to(a))
	var s := clampf((p - a).dot(d / L), 0.0, L)
	var q := a + (d / L) * s
	return Vector2(s, p.distance_to(q))


static func recipes(terrain: Node, trails: Array) -> Array[Dictionary]:
	return [_reedy_west_recipe(terrain, trails[29]), _reedy_east_recipe(terrain, trails[32]), _richland_recipe(terrain)]


static func _reedy_west_recipe(terrain: Node, approach: Array) -> Dictionary:
	var ya := Y_NORTH_BED + 0.03 + TRAIL_LIFT
	var yb := Y_SOUTH_BED + TRAIL_LIFT
	var rec := {
		"id": "cleveland_reedy_west",
		"kind": "reedy_west",
		"a": WEST_A,
		"b": WEST_B,
		"ya": ya,
		"yb": yb,
		"hw": HW_REEDY,
		"quads": [],
		"bounds": Rect2(WEST_A, WEST_B - WEST_A).abs(),
	}
	# Both paved branches overlap the open end of the timber bridge. Finish
	# the climb at the last railing post so the asphalt doesn't leave a
	# 7 cm drop across the riding line. Keep a slight fall for drainage.
	var joint := WEST_B.move_toward(WEST_A, WEST_LANDING)
	rec.joint = Vector3(joint.x, yb - .014, joint.y)
	_add_strip(rec, [Vector3(WEST_A.x, ya, WEST_A.y), rec.joint,
			Vector3(WEST_B.x, yb, WEST_B.y)], HW_REEDY, "timber")
	# North curved paved approach along trail[30]: REEDY_NORTH -> (1111.2,131.3) -> (1110.7,132.7) -> WEST_A
	var yn := Y_NORTH_BED + TRAIL_LIFT
	_add_strip(rec, [
		Vector3(REEDY_NORTH.x, yn, REEDY_NORTH.y),
		Vector3(1111.2, lerpf(yn, ya, 0.55), 131.3),
		Vector3(1110.7, lerpf(yn, ya, 0.75), 132.7),
		Vector3(WEST_A.x, ya, WEST_A.y),
	], HW_REEDY, "asphalt", true, false)
	var bank := approach.slice(10, -1)
	bank.reverse()
	bank.push_front([WEST_B.x, WEST_B.y])
	bank.append([BANK_END.x, BANK_END.y])
	_bank_path(terrain, rec, bank, yb)
	return rec


static func _reedy_east_recipe(terrain: Node, approach: Array) -> Dictionary:
	var ya := Y_NORTH_BED + TRAIL_LIFT
	var ym := Y_SOUTH_BED - 0.10 + TRAIL_LIFT
	var yc := Y_SOUTH_BED - 0.04 + TRAIL_LIFT
	var ys := Y_SOUTH_BED + TRAIL_LIFT
	var rec := {
		"id": "cleveland_reedy_east",
		"kind": "reedy_east",
		"a": EAST_A,
		"b": EAST_C,
		"mid": EAST_B,
		"ya": ya,
		"ym": ym,
		"yb": yc,
		"hw": HW_REEDY,
		"quads": [],
		"bounds": Rect2(EAST_A, EAST_C - EAST_A).abs(),
	}
	# Concrete companion bridge deck: EAST_A -> EAST_B -> EAST_C
	_add_strip(rec, [
		Vector3(EAST_A.x, ya, EAST_A.y),
		Vector3(EAST_B.x, ym, EAST_B.y),
		Vector3(EAST_C.x, yc, EAST_C.y),
	], HW_REEDY, "concrete")
	_bank_path(terrain, rec, approach.slice(0, 9), ya)
	# South return landing along trail[31]: EAST_C -> REEDY_SOUTH
	_add_strip(rec, [
		Vector3(EAST_C.x, yc, EAST_C.y),
		Vector3(REEDY_SOUTH.x, ys, REEDY_SOUTH.y),
	], HW_REEDY, "asphalt", true, true)
	return rec


static func _richland_recipe(terrain: Node) -> Dictionary:
	var yw0 := float(terrain.height(RICH_W0.x, RICH_W0.y)) + WEAR
	var ya := -18.65
	var ym := -18.96
	var yb := -19.17
	var ye0 := float(terrain.height(RICH_E0.x, RICH_E0.y)) + WEAR
	var rec := {
		"id": "cleveland_richland_srt",
		"kind": "richland",
		"a": RICH_A,
		"mid": RICH_M,
		"b": RICH_B,
		"ya": ya,
		"ym": ym,
		"yb": yb,
		"hw": HW_RICH,
		"quads": [],
		"bounds": Rect2(RICH_W0, RICH_E0 - RICH_W0).abs(),
		"creek": RichlandCreek.survey(terrain),
	}
	# Concrete bridge deck over Richland Creek (RICH_A -> RICH_M -> RICH_B)
	_add_strip(rec, [
		Vector3(RICH_A.x, ya, RICH_A.y),
		Vector3(RICH_M.x, ym, RICH_M.y),
		Vector3(RICH_B.x, yb, RICH_B.y),
	], HW_RICH, "concrete")
	# West & east paved aprons flush to trail[32]/trail[34] and trail[33]
	_add_strip(rec, [
		Vector3(RICH_W0.x, yw0, RICH_W0.y),
		Vector3(RICH_A.x, ya, RICH_A.y),
	], HW_RICH, "asphalt", true, false)
	_add_strip(rec, [
		Vector3(RICH_B.x, yb, RICH_B.y),
		Vector3(1277.8, -19.25, 7.9),
		Vector3(1279.9, -19.30, 10.2),
		Vector3(RICH_E0.x, ye0, RICH_E0.y),
	], HW_RICH, "asphalt", false, true)
	return rec


# A single 4 m terrain cell can reach both the trail edge and the river.
# Sample along the surveyed centre and carry that grade across the pavement.
# This leaves the bank and water intact, even where the path hugs the river.
static func _bank_path(terrain: Node, rec: Dictionary, line: Array, start: float) -> void:
	var pts := [Vector3(line[0][0], start, line[0][1])]
	for i in range(1, line.size()):
		var a := Vector2(line[i - 1][0], line[i - 1][1])
		var b := Vector2(line[i][0], line[i][1])
		var count := ceili(a.distance_to(b) / 3.)
		for j in range(1, count + 1):
			var q := a.lerp(b, float(j) / count)
			var wear := end_lift(q)
			var y: float = terrain.height(q.x, q.y) + (TRAIL_LIFT if wear < 0. else wear)
			pts.append(Vector3(q.x, y, q.y))
	_add_strip(rec, pts, 2.04, "bank", true, true)


static func _edges(path: Array, hw: float) -> Array[Vector3]:
	var axis: Vector3 = ((path[1] - path[0]) * Vector3(1, 0, 1)).normalized()
	var first := Vector3(axis.z, 0.0, -axis.x) * hw
	var edges: Array[Vector3] = [first]
	for i in range(1, path.size()):
		var last := i == path.size() - 1
		var after: Vector3 = axis if last else ((path[i + 1] - path[i]) * Vector3(1, 0, 1)).normalized()
		var middle := (axis + after).normalized()
		var end := Vector3(middle.z, 0.0, -middle.x) * hw / maxf(0.55, middle.dot(axis))
		edges.append(end)
		axis = after
	return edges


static func _add_strip(rec: Dictionary, path: Array, hw: float, surface: String, pad_start := false, pad_end := false) -> void:
	var pts: Array[Vector3] = []
	for p: Vector3 in path:
		pts.append(p)
	if pad_start and pts.size() >= 2:
		var d := ((pts[1] - pts[0]) * Vector3(1, 0, 1)).normalized()
		pts[0] -= d * 0.06
	if pad_end and pts.size() >= 2:
		var d := ((pts[-1] - pts[-2]) * Vector3(1, 0, 1)).normalized()
		pts[-1] += d * 0.06
	var edges := _edges(pts, hw)
	var dist := 0.0
	for i in pts.size() - 1:
		var l0 := pts[i] - edges[i]
		var l1 := pts[i + 1] - edges[i + 1]
		var r0 := pts[i] + edges[i]
		var r1 := pts[i + 1] + edges[i + 1]
		var seg_len := pts[i].distance_to(pts[i + 1])
		var v := PackedVector3Array([l0, l1, r0, r1])
		var bounds := Rect2(Vector2(v[0].x, v[0].z), Vector2.ZERO)
		for pt: Vector3 in v:
			bounds = bounds.expand(Vector2(pt.x, pt.z))
		bounds = bounds.grow(0.002)
		rec.quads.append({
			"points": v,
			"bounds": bounds,
			"u": Vector2(dist, dist + seg_len),
			"surface": surface,
			"hw": hw,
		})
		rec.bounds = rec.bounds.merge(bounds)
		dist += seg_len


static func _guard_box(body: StaticBody3D, a: Vector3, b: Vector3, width: float, depth: float) -> void:
	if body == null:
		return
	var length := a.distance_to(b)
	if length < 0.01:
		return
	var direction := (b - a) / length
	var up := Vector3.FORWARD if absf(direction.y) > 0.95 else Vector3.UP
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(width, depth, length)
	shape.transform = Transform3D(Basis.looking_at(direction, up), (a + b) * 0.5)
	body.add_child(shape)


static func _add_abutment(st: SurfaceTool, pos: Vector3, dir_xz: Vector2, width: float, depth: float, thick := 0.85) -> void:
	var d3 := Vector3(dir_xz.x, 0.0, dir_xz.y).normalized()
	var top := pos - Vector3.UP * 0.12
	var bot := pos - Vector3.UP * depth
	var mesh := BoxMesh.new()
	mesh.size = Vector3(width, depth - 0.12, thick)
	var xf := Transform3D(Basis.looking_at(d3, Vector3.UP), (top + bot) * 0.5)
	st.append_from(mesh, 0, xf)


static func _add_railing_run(st: SurfaceTool, guards: StaticBody3D, a: Vector3, b: Vector3, side_vec: Vector3, hw: float,
		side_sign: float, rail_h := 1.18, diagonal := true, bay_len := 2.8) -> void:
	var p0 := a + side_vec * hw * side_sign
	var p1 := b + side_vec * hw * side_sign
	var length := p0.distance_to(p1)
	if length < 0.4:
		return
	var count := maxi(1, roundi(length / bay_len))
	for i in count:
		var q0 := p0.lerp(p1, float(i) / count)
		var q1 := p0.lerp(p1, float(i + 1) / count)
		_beam(st, null, q0 - Vector3.UP * 0.18, q0 + Vector3.UP * rail_h, 0.12, 0.12, false)
		_beam(st, null, q0 + Vector3.UP * (rail_h - 0.04), q1 + Vector3.UP * (rail_h - 0.04), 0.11, 0.10, false)
		_beam(st, null, q0 + Vector3.UP * 0.07, q1 + Vector3.UP * 0.07, 0.12, 0.16, false)
		if diagonal:
			var y_a := 0.16 if i % 2 == 0 else rail_h - 0.08
			var y_b := rail_h - 0.08 if i % 2 == 0 else 0.16
			_beam(st, null, q0 + Vector3.UP * y_a, q1 + Vector3.UP * y_b, 0.075, 0.075, false)
		for h_bar: float in [0.34, 0.54, 0.74, 0.94]:
			_beam(st, null, q0 + Vector3.UP * h_bar, q1 + Vector3.UP * h_bar, 0.045, 0.045, false)
		if i == count - 1:
			_beam(st, null, q1 - Vector3.UP * 0.18, q1 + Vector3.UP * rail_h, 0.12, 0.12, false)
	# Invisible collision guard along the open railing run (never appended to visual mesh)
	_guard_box(guards, p0 + Vector3.UP * (rail_h * 0.5), p1 + Vector3.UP * (rail_h * 0.5), 0.14, rail_h)


static func build(rec: Dictionary, label: String, paving: Material = null) -> Node3D:
	var node := Node3D.new()
	node.name = label
	var timber := ShaderMaterial.new()
	timber.shader = load("res://world/bridge_timber.gdshader")
	var steel := StandardMaterial3D.new()
	var is_rich := str(rec.kind) == "richland"
	steel.albedo_color = Color("262a2e") if is_rich else Color("5c3d28")
	steel.roughness = 0.58 if is_rich else 0.76
	steel.metallic = 0.35 if is_rich else 0.18
	var concrete_mat := StandardMaterial3D.new()
	concrete_mat.albedo_color = Color("c5c0b5")
	concrete_mat.roughness = 0.90

	var a := Vector3(rec.a.x, float(rec.ya), rec.a.y)
	var b := Vector3(rec.b.x, float(rec.yb), rec.b.y)
	var tangent := (b - a).normalized()
	var side := Vector3(tangent.z, 0.0, -tangent.x).normalized()

	var deck_st := SurfaceTool.new()
	deck_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var concrete_st := SurfaceTool.new()
	concrete_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ramp_st := SurfaceTool.new()
	ramp_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_timber := false
	var has_concrete := false
	var has_ramp := false

	for quad: Dictionary in rec.quads:
		var surf := str(quad.surface)
		var st := deck_st if surf == "timber" else (concrete_st if surf == "concrete" else ramp_st)
		if surf == "timber": has_timber = true
		elif surf == "concrete": has_concrete = true
		else: has_ramp = true
		var qhw := float(quad.hw)
		for corner: int in [0, 3, 1, 0, 2, 3]:
			var pt: Vector3 = quad.points[corner]
			var along: float = quad.u[corner & 1]
			if surf == "timber":
				st.set_uv(Vector2((pt - a).dot(side), (pt - a).dot(tangent)))
			elif surf == "concrete":
				st.set_color(Color("cbc6ba"))
				st.set_uv(Vector2(along, -qhw if corner < 2 else qhw))
				st.set_uv2(Vector2(2.0, 0.0))
			else:
				st.set_uv(Vector2(along, 0.0 if corner < 2 else 1.0))
				st.set_uv2(Vector2(1. if surf == "bank" else 0., qhw * 2.0))
			st.add_vertex(pt)

	var mesh := ArrayMesh.new()
	for pair in [[deck_st, timber, has_timber], [concrete_st, Grounds.Plaza.paint(), has_concrete], [ramp_st, paving, has_ramp]]:
		if not pair[2]:
			continue
		var st: SurfaceTool = pair[0]
		var mat: Material = pair[1]
		if mat != null:
			st.set_material(mat)
		st.generate_normals()
		st.commit(mesh)

	var top := MeshInstance3D.new()
	top.name = "CrossingDeckAndLandings"
	top.mesh = mesh
	node.add_child(top)

	var body := StaticBody3D.new()
	body.name = "SupportedTrailDeck"
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_trimesh_shape()
	shape.shape.backface_collision = true
	body.add_child(shape)
	node.add_child(body)

	var slab_st := SurfaceTool.new()
	slab_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rail_st := SurfaceTool.new()
	rail_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var guards := StaticBody3D.new()
	guards.name = "CrossingGuards"
	node.add_child(guards)

	var hw := float(rec.hw)
	if rec.kind == "reedy_west":
		# Fascia soffit slab + deep concrete abutments into both Reedy River banks
		var joint: Vector3 = rec.joint
		tangent = a.direction_to(joint)
		_beam(slab_st, null, a - Vector3.UP * 0.20, joint - Vector3.UP * 0.20, hw * 2.04, 0.36, false)
		_beam(slab_st, null, joint - Vector3.UP * 0.20, b - Vector3.UP * 0.20, hw * 2.04, 0.36, false)
		_add_abutment(slab_st, a + tangent * 0.4, Vector2(tangent.x, tangent.z), hw * 2.25, 5.8, 0.95)
		_add_abutment(slab_st, b - tangent * 0.4, Vector2(tangent.x, tangent.z), hw * 2.25, 5.8, 0.95)
		# Open-top low park truss railings stopping cleanly before fork junctions
		var r_start := a + tangent * 2.4
		var r_end := joint
		for sgn: float in [-1.0, 1.0]:
			_add_railing_run(rail_st, guards, r_start, r_end, side, hw - 0.04, sgn, 1.20, true, 2.8)
	elif rec.kind == "reedy_east":
		var mid := Vector3(rec.mid.x, float(rec.ym), rec.mid.y)
		var t1 := (mid - a).normalized()
		var s1 := Vector3(t1.z, 0.0, -t1.x).normalized()
		var t2 := (b - mid).normalized()
		var s2 := Vector3(t2.z, 0.0, -t2.x).normalized()
		_beam(slab_st, null, a + t1 * 1.4 - Vector3.UP * 0.20, mid - Vector3.UP * 0.20, hw * 2.02, 0.36, false)
		_beam(slab_st, null, mid - Vector3.UP * 0.20, b - Vector3.UP * 0.20, hw * 2.02, 0.36, false)
		_add_abutment(slab_st, a + t1 * 2.4, Vector2(t1.x, t1.z), hw * 2.18, 5.8, 0.95)
		_add_abutment(slab_st, mid, Vector2(t1.x, t1.z), hw * 2.18, 5.8, 0.95)
		_add_abutment(slab_st, b - t2 * 0.4, Vector2(t2.x, t2.z), hw * 2.18, 3.6, 0.85)
		for sgn: float in [-1.0, 1.0]:
			_add_railing_run(rail_st, guards, a + t1 * 2.6, mid, s1, hw - 0.04, sgn, 1.18, false, 2.6)
			# On the short south bank segment, keep outer (east) rail to the curve and open the west/return side
			if sgn > 0.0:
				_add_railing_run(rail_st, guards, mid, b - t2 * 1.2, s2, hw - 0.04, sgn, 1.18, false, 2.5)
	elif rec.kind == "richland":
		var mid := Vector3(rec.mid.x, float(rec.ym), rec.mid.y)
		var t1 := (mid - a).normalized()
		var s1 := Vector3(t1.z, 0.0, -t1.x).normalized()
		var t2 := (b - mid).normalized()
		var s2 := Vector3(t2.z, 0.0, -t2.x).normalized()
		# Concrete fascia slab + deep creek-bank abutment walls
		_beam(slab_st, null, a - Vector3.UP * 0.21, mid - Vector3.UP * 0.21, hw * 2.04, 0.40, false)
		_beam(slab_st, null, mid - Vector3.UP * 0.21, b - Vector3.UP * 0.21, hw * 2.04, 0.40, false)
		_add_abutment(slab_st, a + t1 * 0.3, Vector2(t1.x, t1.z), hw * 2.20, 3.4, 0.80)
		_add_abutment(slab_st, b - t2 * 0.3, Vector2(t2.x, t2.z), hw * 2.20, 3.4, 0.80)
		# Slim black steel park railings along both creek (south) and road (north) edges
		for sgn: float in [-1.0, 1.0]:
			_add_railing_run(rail_st, guards, a, mid, s1, hw - 0.05, sgn, 1.12, false, 2.4)
			_add_railing_run(rail_st, guards, mid, b, s2, hw - 0.05, sgn, 1.12, false, 2.4)

	slab_st.generate_normals()
	var slab_mesh := MeshInstance3D.new()
	slab_mesh.name = "ConcreteStructure"
	slab_mesh.mesh = slab_st.commit()
	slab_mesh.material_override = concrete_mat
	node.add_child(slab_mesh)

	rail_st.generate_normals()
	var rail_mesh := MeshInstance3D.new()
	rail_mesh.name = "ParkBridgeRails"
	rail_mesh.mesh = rail_st.commit()
	rail_mesh.material_override = steel
	node.add_child(rail_mesh)

	if not is_rich:
		node.add_child(_bank_retaining_wall(concrete_mat, rec.quads))

	var origin: Vector3 = (a + b) * 0.5
	node.position = origin
	for child: Node3D in node.get_children():
		child.position -= origin
	return node


# Both faces share their upper vertices with the riding surface. Mitered
# turns and the wall on the river side used to open up at the joints.
static func _bank_retaining_wall(mat: Material, quads: Array) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for quad: Dictionary in quads:
		if quad.surface != "bank": continue
		var v: PackedVector3Array = quad.points
		for corner in [0, 3]:
			var a := v[corner]
			var b := v[corner ^ 1]
			var c := a - Vector3.UP * 2.5
			var d := b - Vector3.UP * 2.5
			for p in [a, b, c, b, d, c]:
				st.add_vertex(p)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = "BankRetainingWall"
	mi.mesh = st.commit()
	mi.material_override = mat
	return mi
