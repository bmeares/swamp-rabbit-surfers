# Authored Falls Park district around the separately streamed Falls core GLB.
# Coordinates are game world x/z metres; the city.Trails paths are exported in
# data/falls_district.json. All placed walking mesh vertices have matching
# trimesh collision. The old core mesh/bridge are deliberately not duplicated.
extends Node3D
class_name FallsDistrict

const PLAN := "res://data/falls_district.json"
var terrain: Node
var falls: Transform3D
var quality := "Low"
var plan := {}
var walk_meshes := {}
var mats := {}
var collision_count := 0

func configure(t: Node, falls_transform: Transform3D, q: String = "Low") -> void:
	terrain = t
	falls = falls_transform
	quality = q

func _ready() -> void:
	if terrain == null:
		push_error("FallsDistrict.configure must supply the terrain")
		return
	plan = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	if plan == null:
		push_error("Falls district plan missing")
		return
	_make_materials()
	_build_perimeter()
	_build_upstream_join()
	_build_benches()
	_build_bridge_landings()
	for feature in plan.features:
		_build_feature(feature)
	_build_riverplace()
	_build_planting()

func _make_materials() -> void:
	mats.walk = _tex_mat("res://assets/v3/concrete_riverplace.png", Color(0.96, 0.97, 1.0), 0.96, false)  # Bennett: Falls Park walks are light-grey concrete
	mats.stone = _mat(Color("918e80"), 0.98)
	mats.grass = _mat(Color("667c49"), 1.0)
	mats.brick = _mat(Color("9a6351"), 0.97)
	mats.wood = _mat(Color("756650"), 0.95)
	mats.roof = _mat(Color("484b4d"), 0.99)
	mats.glass = _mat(Color("638596"), 0.48)
	mats.rail = _mat(Color("202c2c"), 0.78)
	mats.white = _mat(Color("e2e1d9"), 0.9)
	mats.flower = _mat(Color("d75d86"), 1.0)
	mats.shrub = _mat(Color("506842"), 1.0)
	mats.water = _mat(Color("70a8aa"), 0.35)
	mats.concrete = _tex_mat("res://assets/v3/concrete_riverplace.png", Color(1, 1, 1), 0.96, false)
	mats.wallstone = _tex_mat("res://assets/v3/falls_stone_course.png", Color(1, 1, 1), 0.98, true)
	mats.cascade = ShaderMaterial.new()
	mats.cascade.shader = load("res://world/falls_cascade.gdshader")
	mats.cascade.render_priority = 2
	mats.timber = _mat(Color("5a4630"), 0.95)
	mats.bank = ShaderMaterial.new()
	mats.bank.shader = load("res://world/falls_bank.gdshader")
	mats.snow = ShaderMaterial.new()
	mats.snow.shader = load("res://world/falls_snow.gdshader")

func _tex_mat(path: String, tint: Color, roughness: float, two_sided: bool) -> StandardMaterial3D:
	var m := _mat(tint, roughness)
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

func _mat(color: Color, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m

func _ground(p: Vector2, up := 0.0) -> Vector3:
	return Vector3(p.x, _height(p) + up, p.y)

func _height(p: Vector2) -> float:
	if terrain.has_method("surface_y"):
		return terrain.surface_y(p)
	return terrain.height(p.x, p.y)

func _build_perimeter() -> void:
	if not terrain.has_method("falls_y"):
		return
	# Terrain3D cuts its control map in coarse pixel increments. A fitted 10 m
	# annulus covers those serrated hole cells and joins the exact GLB surface
	# at its inner edge to the real terrain height beyond the outer edge.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side in 4:
		var along_x := side >= 2
		var sign := -1.0 if side % 2 == 0 else 1.0
		var half: float = 62.0 if along_x else 40.0
		var edge: float = 40.0 if along_x else 62.0
		for i in int(half*2):
			var a: float = -half+float(i)
			var b: float = a+1.0
			if along_x and sign > 0.0 and a >= -23.0 and b <= -3.0:
				continue  # the upstream Reedy channel occupies this north-edge band
			# The core GLB already has an exact visual/collider across its north
			# interior. Do not lay a second steep green face over those rocks.
			for j in range(4 if along_x and sign > 0.0 else 0,10):
				var v0 := _perimeter_point(along_x,sign,edge,a,float(j)/10.0)
				var v1 := _perimeter_point(along_x,sign,edge,b,float(j)/10.0)
				var v2 := _perimeter_point(along_x,sign,edge,a,float(j+1)/10.0)
				var v3 := _perimeter_point(along_x,sign,edge,b,float(j+1)/10.0)
				var normal := (v1-v0).cross(v2-v0)
				var verts := [v0,v1,v2,v1,v3,v2] if normal.y>0 else [v0,v2,v1,v1,v2,v3]
				for p in verts:
					st.set_uv(Vector2(p.x*.06,p.z*.06))
					st.add_vertex(p)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "planted_bank_perimeter"
	mi.mesh = mesh
	mi.material_override = mats.bank
	add_child(mi)
	var body := StaticBody3D.new()
	body.name = "planted_bank_collision"
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	cs.shape.backface_collision = true
	body.add_child(cs)
	add_child(body)
	collision_count += 1

func _perimeter_point(along_x: bool, sign: float, edge: float, along: float, t: float) -> Vector3:
	var inner: float = edge-4.0
	# The Reedy approach cuts across the north edge near the west shore. Here
	# the DEM climbs several metres just outside the core; a 6 m transition
	# makes a near-vertical, straight-sided bank in the lawn view. Spread only
	# this shore's outer grade over the existing hillside while preserving the
	# exact inner/core seam at t = .4.
	var shore: float = 0.0
	if along_x and sign > 0.0:
		shore = smoothstep(-40.0,-27.0,along) * (1.0-smoothstep(-2.0,11.0,along))
	var outer: float = edge+6.0+12.0*shore
	var l0 := Vector3(along,0,sign*inner) if along_x else Vector3(sign*inner,0,along)
	var l1 := Vector3(along,0,sign*outer) if along_x else Vector3(sign*outer,0,along)
	var w0: Vector3 = falls*l0
	var w1: Vector3 = falls*l1
	var le := Vector3(along,0,sign*edge) if along_x else Vector3(sign*edge,0,along)
	var we: Vector3 = falls*le
	var p: Vector3 = w0.lerp(we,t/.4) if t <= .4 else we.lerp(w1,(t-.4)/.6)
	var he: float = terrain.falls_y(Vector2(we.x,we.z))
	if is_nan(he):he = terrain.terrain.height(we.x,we.z)
	if t <= 0.4:  # 4 m inside: match the core, including its riverbank slope
		var hi: float = terrain.falls_y(Vector2(p.x,p.z))
		p.y = (he if is_nan(hi) else hi) + .025
	else:  # outside: ease from the exact shared edge to the DEM
		var u := (t-.4)/.6
		if along_x and sign > 0.0:
			# The 4 m DEM cells form jagged one-metre teeth along this bank. A
			# small five-point filter follows their measured grade but removes
			# the sawtooth; return to the raw DEM at the outer seam.
			var dem_here: float = terrain.terrain.height(p.x,p.z)
			var filtered: float = (dem_here*4.0
				+terrain.terrain.height(p.x-2.0,p.z)
				+terrain.terrain.height(p.x+2.0,p.z)
				+terrain.terrain.height(p.x,p.z-2.0)
				+terrain.terrain.height(p.x,p.z+2.0))/8.0
			var distance := u*(outer-edge)
			var grade := lerpf(filtered,dem_here,smoothstep(outer-edge-3.0,outer-edge,distance))
			p.y = lerpf(he,grade,smoothstep(0.0,2.5,distance))+.025
		else:
			var h1: float = terrain.terrain.height(w1.x,w1.z)
			p.y = lerpf(he,h1,u*u*(3.0-2.0*u))+.025
	return p

func _upstream_join_point(t: float, u: float, start_a: Vector2, start_b: Vector2,
		end_a: Vector3, end_b: Vector3) -> Vector3:
	var a := start_a.lerp(Vector2(end_a.x,end_a.z),t)
	var b := start_b.lerp(Vector2(end_b.x,end_b.z),t)
	var xz := a.lerp(b,u)
	var mid := a.lerp(b,.5)
	var outside_y: float = terrain.terrain.height(mid.x,mid.y)+.04
	var f := clampf((t-.75)/.25,0.0,1.0)
	f = f*f*(3.0-2.0*f)
	return Vector3(xz.x,lerpf(outside_y,end_a.y,f),xz.y)

func _upstream_bed_point(t: float, u: float, start_a: Vector2, start_b: Vector2,
		end_a: Vector3, end_b: Vector3) -> Vector3:
	var water := _upstream_join_point(t,u,start_a,start_b,end_a,end_b)
	return Vector3(water.x,minf(water.y-.25,terrain.terrain.height(water.x,water.z)),water.z)

func _upstream_shore_point(t: float, u: float, side: float, start_a: Vector2,
		start_b: Vector2, end_a: Vector3, end_b: Vector3) -> Vector3:
	var edge := _upstream_join_point(t,0.0 if side < 0.0 else 1.0,start_a,start_b,end_a,end_b)
	var mid := _upstream_join_point(t,.5,start_a,start_b,end_a,end_b)
	var outward := Vector2(edge.x-mid.x,edge.z-mid.z).normalized()
	var xz := Vector2(edge.x,edge.z)+outward*(2.7*u)
	var dem_y: float = terrain.terrain.height(xz.x,xz.y)
	var bank_y := minf(maxf(dem_y+.04,edge.y-.035+.12*u),edge.y+.12)
	return Vector3(xz.x,lerpf(edge.y-.035,bank_y,u),xz.y)

func _build_upstream_join() -> void:
	# The GIS river segment ends 6 m before the sculpted Reedy sheet and its
	# 14 m draped ribbon rises into steep DEM banks. A narrower, level-across
	# connector follows the surveyed centreline and meets the core water edge.
	var source := terrain.find_child("water",true,false) as MeshInstance3D
	if source == null:
		return
	var end_a: Vector3 = falls*Vector3(-20.2307,-4.90,40.0)
	var end_b: Vector3 = falls*Vector3(-5.7693,-4.90,40.0)
	var start := Vector2(22.1,39.6)
	var side := Vector2(.94,.34).normalized()*5.0
	var start_a := start+side
	var start_b := start-side
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for j in 32:
		var t0 := float(j)/32.0
		var t1 := float(j+1)/32.0
		for i in 16:
			var u0 := float(i)/16.0
			var u1 := float(i+1)/16.0
			var a := _upstream_join_point(t0,u0,start_a,start_b,end_a,end_b)
			var b := _upstream_join_point(t0,u1,start_a,start_b,end_a,end_b)
			var c := _upstream_join_point(t1,u0,start_a,start_b,end_a,end_b)
			var d := _upstream_join_point(t1,u1,start_a,start_b,end_a,end_b)
			for v in [a,b,d,a,d,c]:
				st.set_uv(Vector2(.5,.5))
				st.add_vertex(v)
	var mi := MeshInstance3D.new()
	mi.name = "Reedy_upstream_join"
	mi.mesh = st.commit()
	mi.material_override = source.material_override if source.material_override else mats.water
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# Terrain3D has an intentionally cut-out core footprint. The river
	# connector crosses that hole, so give its shallow bed an exact visible
	# collider below the non-solid water; otherwise the removed perimeter
	# leaves a fall-through gap at the north edge.
	var bed := SurfaceTool.new()
	bed.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in 32:
		var t0 := float(j)/32.0
		var t1 := float(j+1)/32.0
		for i in 16:
			var u0 := float(i)/16.0
			var u1 := float(i+1)/16.0
			var a := _upstream_bed_point(t0,u0,start_a,start_b,end_a,end_b)
			var b := _upstream_bed_point(t0,u1,start_a,start_b,end_a,end_b)
			var c := _upstream_bed_point(t1,u0,start_a,start_b,end_a,end_b)
			var d := _upstream_bed_point(t1,u1,start_a,start_b,end_a,end_b)
			var vertices := [a,b,d,a,d,c] if (b-a).cross(c-a).y > 0.0 else [a,d,b,a,c,d]
			for v in vertices:
				bed.set_uv(Vector2(v.x*.06,v.z*.06))
				bed.add_vertex(v)
	bed.generate_normals()
	var bed_mesh := bed.commit()
	var bed_inst := MeshInstance3D.new()
	bed_inst.name = "Reedy_upstream_bed"
	bed_inst.mesh = bed_mesh
	bed_inst.material_override = mats.stone
	add_child(bed_inst)
	var bed_body := StaticBody3D.new()
	bed_body.name = "Reedy_upstream_bed_collision"
	var bed_shape := CollisionShape3D.new()
	bed_shape.shape = bed_mesh.create_trimesh_shape()
	bed_shape.shape.backface_collision = true
	bed_body.add_child(bed_shape)
	add_child(bed_body)
	collision_count += 1
	# Thin earth shoulders replace the square exposed water-strip edges. They
	# follow the same centreline, descend to the water at their inner vertices,
	# and meet the surveyed hill at the outer vertices.
	var shore := SurfaceTool.new()
	shore.begin(Mesh.PRIMITIVE_TRIANGLES)
	for shore_side in [-1.0,1.0]:
		for j in 32:
			var t0 := float(j)/32.0
			var t1 := float(j+1)/32.0
			for i in 4:
				var u0 := float(i)/4.0
				var u1 := float(i+1)/4.0
				var a := _upstream_shore_point(t0,u0,shore_side,start_a,start_b,end_a,end_b)
				var b := _upstream_shore_point(t0,u1,shore_side,start_a,start_b,end_a,end_b)
				var c := _upstream_shore_point(t1,u0,shore_side,start_a,start_b,end_a,end_b)
				var d := _upstream_shore_point(t1,u1,shore_side,start_a,start_b,end_a,end_b)
				var vertices := [a,b,d,a,d,c] if (b-a).cross(c-a).y > 0.0 else [a,d,b,a,c,d]
				for v in vertices:
					shore.set_uv(Vector2(v.x*.06,v.z*.06))
					shore.add_vertex(v)
	shore.generate_normals()
	var shore_mesh := shore.commit()
	var shore_inst := MeshInstance3D.new()
	shore_inst.name = "Reedy_upstream_shores"
	shore_inst.mesh = shore_mesh
	shore_inst.material_override = mats.bank
	add_child(shore_inst)
	var shore_body := StaticBody3D.new()
	shore_body.name = "Reedy_upstream_shore_collision"
	var shore_shape := CollisionShape3D.new()
	shore_shape.shape = shore_mesh.create_trimesh_shape()
	shore_shape.shape.backface_collision = true
	shore_body.add_child(shore_shape)
	add_child(shore_body)
	collision_count += 1

# ---- Falls Park tiers (build 3) ----------------------------------------------------------------------------------------
# Bennett: the Falls Park trail must be light-grey concrete and FLAT beside the wall incline, and the Liberty Bridge must land
# on real walking paths. Design (data/falls_district.json "tiers", tools/build_falls_district.py) is in the core's local
# frame; assets-src/landmarks/v3_falls_core.py cuts the terrain to it. Here: the SRT as a level-across concrete slab with
# retaining walls (west of it the bank is cut, east of it the river drop is filled), the west stairs from the SRT up to the
# west shelf, the shelf/plateau paths, and the two flush landings of the RAISED Liberty Bridge (its deck plane is tilted
# DECK_Y_E -> DECK_Y_W, see deck_local_xf()), with stone footings under its two masts. Every tread, riser, slab and wall is
# collidable; risers are <= 0.165 m.
# The Liberty Bridge deck plane (falls-local y at the two deck ends, x = -/+ DECK_HALF_X; +x is west). Mirrors
# tools/build_falls_district.py DECK_Y_E/W; tiers.deck in the json carries the same numbers (check_falls_district compares).
const DECK_Y_E := 3.6
const DECK_Y_W := 7.8
const DECK_HALF_X := 51.017
static func deck_local_xf() -> Transform3D:  # the liberty_bridge glb's transform relative to falls_park's (same origin)
	var th := atan2(DECK_Y_W - DECK_Y_E, 2.0 * DECK_HALF_X)
	return Transform3D(Basis(Vector3(0, 0, 1), th), Vector3(0.0, (DECK_Y_E + DECK_Y_W) * 0.5, 0.0))
static func deck_y_at(x: float) -> float:  # falls-local y of the deck top at local x
	return DECK_Y_E + (x + DECK_HALF_X) / (2.0 * DECK_HALF_X) * (DECK_Y_W - DECK_Y_E)
const TIER_UV := 0.25        # concrete joints every 4 m
const TIER_PARAPET := 0.5    # stair cheek walls stand this far over the treads
var tier_report := {}
var tier_segs := []          # bench segments registered with the terrain for falls_y (SRT slabs + authored paths)

func _lw(x: float, z: float) -> Vector2:  # core-local -> world xz
	var w: Vector3 = falls * Vector3(x, 0.0, z)
	return Vector2(w.x, w.z)

func _build_bridge_landings() -> void:
	var T: Dictionary = plan.get("tiers", {})
	if T.is_empty() or not terrain.has_method("bridge_deck_top"):
		return  # check stubs: only the real world builder has the glb ground the design was cut into
	if absf(falls.origin.y - float(T.origin_y)) > 0.1:
		push_warning("Falls tiers were designed for falls.origin.y=%.3f, runtime has %.3f: rerun tools/build_falls_district.py and the core builder" % [float(T.origin_y), falls.origin.y])
	var walk := MB.new()
	var walls := MB.new()
	var rails := MB.new()
	var stairs_top := {}
	_bridge_footings()
	_tier_srt(T.srt, walk, walls, rails)
	for st: Dictionary in T.stairs:
		stairs_top[st.id] = _tier_stairs(st, walk, walls, rails)
	for p: Dictionary in T.paths:
		_tier_path(p, stairs_top, walk, walls, rails)
	_emit(walk, "falls_tier_concrete", mats.concrete, true, false)
	_emit(walls, "falls_tier_walls", mats.wallstone, true, true)
	_emit(rails, "falls_tier_rails", mats.rail, false, false)
	if terrain.has_method("falls_bench_register"):
		terrain.falls_bench_register(bench_segs)
	print("FALLS_TIERS srt_core_pts=", (T.srt.core_pts as Array).size(), " segs=", tier_segs.size(), " report=", tier_report)

# The two masts' plinths (glb x +-30.5, z 0.56, base y -8.3, 1.5 m square) stood on the gorge ledges; with the deck raised
# they would hang in the air. A stone footing shaft from each plinth down to the ground under it (the glb has no mast collider).
const MAST_BASE_LOCAL := [Vector3(-30.5, -8.3, 0.56), Vector3(30.5, -8.3, 0.56)]
func _bridge_footings() -> void:
	var bx: Transform3D = falls * deck_local_xf()
	for i in 2:
		var top: Vector3 = bx * MAST_BASE_LOCAL[i]
		var g := _height(Vector2(top.x, top.z))
		for off: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			g = minf(g, _height(Vector2(top.x, top.z) + off * 1.0))
		var bottom := g - 1.2
		var h := top.y + 0.3 - bottom
		if h < 0.4:
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Liberty_mast_footing_" + ("east" if i == 0 else "west")
		var cm := CylinderMesh.new()
		cm.top_radius = 1.0
		cm.bottom_radius = 1.25
		cm.height = h
		cm.radial_segments = 8
		cm.rings = 1
		mi.mesh = cm
		mi.material_override = mats.wallstone
		mi.position = Vector3(top.x, bottom + h * 0.5, top.z)
		add_child(mi)
		var body := StaticBody3D.new()
		body.name = mi.name + "_collision"
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 1.1
		sh.height = h
		cs.shape = sh
		body.position = mi.position
		body.add_child(cs)
		add_child(body)
		collision_count += 1
		tier_report["mast_footing_" + ("east" if i == 0 else "west")] = {"base_y": snappedf(top.y, 0.01), "ground": snappedf(g, 0.01), "h": snappedf(h, 0.01)}

# One strip of level-across surface with edge walls. P/N: centre line + unit left normals (xz); ys: surface y per sample.
func _tier_strip(P: PackedVector2Array, N: PackedVector2Array, ys: PackedFloat32Array, hw: float, walk: MB, walls: MB, rails: MB,
		parapet := 0.0, uphill_cap := 3.8, stairs := false) -> void:
	var n := P.size()
	var arc := 0.0
	var gin := PackedFloat32Array()
	var gfar := PackedFloat32Array()
	gin.resize(n * 2)
	gfar.resize(n * 2)
	for k in n:
		for si in 2:
			var s := -1.0 if si == 0 else 1.0
			gin[k * 2 + si] = _height(P[k] + N[k] * s * (hw + 0.5))
			gfar[k * 2 + si] = _height(P[k] + N[k] * s * (hw + 1.5))
	for arr in [gin, gfar]:  # the 1 m ground grid alias would give the wall tops a saw tooth: smooth along the strip
		for _pass in 3:
			var q: PackedFloat32Array = (arr as PackedFloat32Array).duplicate()
			for k in range(1, n - 1):
				for si in 2:
					q[k * 2 + si] = (arr[(k - 1) * 2 + si] + 2.0 * arr[k * 2 + si] + arr[(k + 1) * 2 + si]) * 0.25
			for k in q.size():
				arr[k] = q[k]
	for k in n - 1:
		var a := P[k]
		var b := P[k + 1]
		var seg := a.distance_to(b)
		if seg < 0.01:
			continue
		if not stairs:
			var la := _v(a - N[k] * hw, ys[k])
			var ra := _v(a + N[k] * hw, ys[k])
			var lb := _v(b - N[k + 1] * hw, ys[k + 1])
			var rb := _v(b + N[k + 1] * hw, ys[k + 1])
			walk.quad(la, ra, rb, lb, Vector3.UP, Vector2(la.x, la.z) * TIER_UV, Vector2(ra.x, ra.z) * TIER_UV, Vector2(rb.x, rb.z) * TIER_UV, Vector2(lb.x, lb.z) * TIER_UV)
		for si in 2:
			var s := -1.0 if si == 0 else 1.0
			var e0 := a + N[k] * hw * s
			var e1 := b + N[k + 1] * hw * s
			var top := [0.0, 0.0]
			var bot := [0.0, 0.0]
			var cope := false
			for j in 2:
				var kk := k + j
				var y: float = ys[kk]
				var gf: float = gfar[kk * 2 + si]
				var gi: float = gin[kk * 2 + si]
				if gf > y + 0.2:  # the bank is above the slab: a retaining wall up to it, coping behind
					top[j] = maxf(minf(gf + 0.15, y + uphill_cap), y + parapet)
					bot[j] = y - 0.35
					cope = true
				elif gi < y - 0.25:  # the river side / a fill: a wall down to the lower ground
					top[j] = y + parapet
					bot[j] = minf(gi, gf) - 0.45
				else:
					top[j] = y + parapet
					bot[j] = y - 0.3
			var out := _v(N[k] * s, 0.0)
			walls.quad(_v(e0, bot[0]), _v(e1, bot[1]), _v(e1, top[1]), _v(e0, top[0]), out,
				Vector2(arc / 1.6, bot[0] / 1.6), Vector2((arc + seg) / 1.6, bot[1] / 1.6), Vector2((arc + seg) / 1.6, top[1] / 1.6), Vector2(arc / 1.6, top[0] / 1.6))
			if cope:  # ledge over the hollow between the wall and the untouched bank (1.5 m)
				var f0 := e0 + N[k] * s * 1.55
				var f1 := e1 + N[k + 1] * s * 1.55
				walls.quad(_v(e0, top[0]), _v(e1, top[1]), _v(f1, top[1]), _v(f0, top[0]), Vector3.UP,
					Vector2(arc / 1.6, 0), Vector2((arc + seg) / 1.6, 0), Vector2((arc + seg) / 1.6, 1.0), Vector2(arc / 1.6, 1.0))
			elif parapet > 0.0:  # cap on the cheek wall
				var c0 := e0 + N[k] * s * 0.32
				var c1 := e1 + N[k + 1] * s * 0.32
				walls.quad(_v(e0, top[0]), _v(e1, top[1]), _v(c1, top[1]), _v(c0, top[0]), Vector3.UP,
					Vector2(arc / 1.6, 0), Vector2((arc + seg) / 1.6, 0), Vector2((arc + seg) / 1.6, 0.2), Vector2(arc / 1.6, 0.2))
		arc += seg
	if not stairs:  # guard rail where the fill side drops more than a metre: posts every 2 m, one bar between them (visual only)
		for si in 2:
			var s := -1.0 if si == 0 else 1.0
			var prev := -1
			for k in range(0, n, 2):
				var fill: bool = ys[k] - gin[k * 2 + si] > 1.1 and gfar[k * 2 + si] < ys[k] + 0.2
				if not fill:
					prev = -1
					continue
				var rp := P[k] + N[k] * (hw - 0.12) * s
				rails.box(_v(rp, ys[k] + 0.5), Vector3(0.07, 1.0, 0.07))
				if prev >= 0:
					var rq := P[prev] + N[prev] * (hw - 0.12) * s
					rails.beam(_v(rq, ys[prev] + 0.95), _v(rp, ys[k] + 0.95), 0.05, 0.06)
					rails.beam(_v(rq, ys[prev] + 0.5), _v(rp, ys[k] + 0.5), 0.04, 0.04)
				prev = k

func _tier_profile(pts: Array, hw: float) -> Dictionary:  # densify to ~1 m, ends fixed, open the corners a little
	var raw := PackedVector2Array()
	for q in pts:
		raw.append(Vector2(float(q[0]), float(q[1])))
	var P := PackedVector2Array()
	P.append(raw[0])
	for i in raw.size() - 1:
		var cnt := maxi(1, int(ceil(raw[i].distance_to(raw[i + 1]) / 1.0)))
		for j in range(1, cnt + 1):
			P.append(raw[i].lerp(raw[i + 1], float(j) / float(cnt)))
	for _pass in 2:
		var q := P.duplicate()
		for k in range(1, P.size() - 1):
			q[k] = P[k - 1] * 0.25 + P[k] * 0.5 + P[k + 1] * 0.25
		P = q
	var N := PackedVector2Array()
	for k in P.size():
		var d := P[mini(k + 1, P.size() - 1)] - P[maxi(k - 1, 0)]
		d = d.normalized() if d.length() > 1e-6 else Vector2.RIGHT
		N.append(Vector2(-d.y, d.x))
	return {"P": P, "N": N}

func _tier_register(P: PackedVector2Array, ys_ground: PackedFloat32Array, hw: float, core: bool) -> void:
	for k in P.size() - 1:
		var seg := [P[k], P[k + 1], ys_ground[k], ys_ground[k + 1], hw, core]
		bench_segs.append(seg)
		tier_segs.append(seg)

func _tier_srt(S: Dictionary, walk: MB, walls: MB, rails: MB) -> void:
	var hw := float(S.hw)
	var lift := float(S.lift)
	var oy := falls.origin.y
	# in the core: the design ground line (the terrain was cut to it); slab surface is `lift` over it
	var cp: Array = S.core_pts
	var P := PackedVector2Array()
	var g := PackedFloat32Array()
	for q in cp:
		P.append(_lw(float(q[0]), float(q[1])))
		g.append(oy + float(q[2]))
	var N := PackedVector2Array()
	for k in P.size():
		var d := P[mini(k + 1, P.size() - 1)] - P[maxi(k - 1, 0)]
		N.append(Vector2(-d.y, d.x).normalized())
	var ys := g.duplicate()
	for k in ys.size():
		ys[k] += lift
	_tier_strip(P, N, ys, hw, walk, walls, rails, 0.0, 3.8)
	_tier_register(P, g, hw, true)
	# outside the core: bench over the raster's own (already graded) trail corridor, pinned to the design at the core edge
	for side in ["north_out_world", "south_out_world"]:
		var pts: Array = S[side]
		var pin: float = oy + float(S.north_pin_y if side == "north_out_world" else S.south_pin_y)
		var pr := _tier_profile(pts, hw)
		var PO: PackedVector2Array = pr.P
		var NO: PackedVector2Array = pr.N
		var n := PO.size()
		var env := PackedFloat32Array()
		env.resize(n)
		for k in n:
			var e := _height(PO[k])
			for off: float in [-hw * 0.5, hw * 0.5, -hw, hw]:
				e = maxf(e, _height(PO[k] + NO[k] * off) - 0.06)
			env[k] = e + 0.02
		var pin_k := n - 1 if side == "north_out_world" else 0
		var h := env.duplicate()
		var fl := env.duplicate()
		var pf := {"h": h, "env": env, "fl": fl, "ds": 1.0}
		_bench_regrade(pf)
		h = pf.h
		# pin: blend the last 10 m to the design ground at the core edge
		for j in 11:
			var kk := pin_k - j if side == "north_out_world" else pin_k + j
			if kk < 0 or kk >= n:
				continue
			var w := 1.0 - float(j) / 10.0
			h[kk] = lerpf(h[kk], pin, w * w * (3.0 - 2.0 * w))
		var yo := h.duplicate()
		for k in n:
			yo[k] += lift
		_tier_strip(PO, NO, yo, hw, walk, walls, rails, 0.0, 3.8)
		_tier_register(PO, h, hw, false)
		tier_report[side] = {"pin": snappedf(pin, 0.01), "end_env": snappedf(env[pin_k], 0.01)}

# One stair: flights of treads (n > 0) and landings (n == 0). Returns the world y of the last tread surface.
func _tier_stairs(st: Dictionary, walk: MB, walls: MB, rails: MB) -> float:
	var w := float(st.width)
	var oy := falls.origin.y
	var last_y := 0.0
	var rise_max := 0.0
	var steps_total := 0
	for f: Dictionary in st.flights:
		var a := _lw(float(f.a[0]), float(f.a[1]))
		var b := _lw(float(f.b[0]), float(f.b[1]))
		var n := int(f.n)
		var y0: float = oy + float(f.y0)
		var y1: float = oy + float(f.y1)
		var d := (b - a).normalized()
		var nrm := Vector2(-d.y, d.x)
		var cnt := maxi(1, n)
		var P := PackedVector2Array()
		var N := PackedVector2Array()
		var ys := PackedFloat32Array()
		for k in cnt + 1:
			var u := float(k) / float(cnt)
			P.append(a.lerp(b, u))
			N.append(nrm)
			ys.append(lerpf(y0, y1, u) + (0.0 if n == 0 else 0.0))
		if n == 0:
			var la := _v(a - nrm * w * 0.5, y0)
			var ra := _v(a + nrm * w * 0.5, y0)
			var lb := _v(b - nrm * w * 0.5, y0)
			var rb := _v(b + nrm * w * 0.5, y0)
			walk.quad(la, ra, rb, lb, Vector3.UP, Vector2(la.x, la.z) * TIER_UV, Vector2(ra.x, ra.z) * TIER_UV, Vector2(rb.x, rb.z) * TIER_UV, Vector2(lb.x, lb.z) * TIER_UV)
			var ysl := PackedFloat32Array([y0, y0])
			_tier_strip(PackedVector2Array([a, b]), PackedVector2Array([nrm, nrm]), ysl, w * 0.5, MB.new(), walls, rails, TIER_PARAPET, 3.0, true)
		else:
			var riser := (y1 - y0) / float(n)
			rise_max = maxf(rise_max, riser)
			steps_total += n
			for k in n:
				var p0 := P[k]
				var p1 := P[k + 1]
				var yt := y0 + riser * float(k + 1)
				var yp := y0 + riser * float(k)
				var l0 := _v(p0 - nrm * w * 0.5, yt)
				var r0 := _v(p0 + nrm * w * 0.5, yt)
				var l1 := _v(p1 - nrm * w * 0.5, yt)
				var r1 := _v(p1 + nrm * w * 0.5, yt)
				walk.quad(l0, r0, r1, l1, Vector3.UP, Vector2(l0.x, l0.z) * TIER_UV, Vector2(r0.x, r0.z) * TIER_UV, Vector2(r1.x, r1.z) * TIER_UV, Vector2(l1.x, l1.z) * TIER_UV)
				var lo_l := _v(p0 - nrm * w * 0.5, yp)
				var lo_r := _v(p0 + nrm * w * 0.5, yp)
				walk.quad(lo_l, lo_r, r0, l0, _v(-d, 0.0), Vector2(0, 0), Vector2(w * 0.5, 0), Vector2(w * 0.5, 0.3), Vector2(0, 0.3))
			var ysw := PackedFloat32Array()
			for k in cnt + 1:
				ysw.append(y0 + riser * float(k))
			_tier_strip(P, N, ysw, w * 0.5, MB.new(), walls, rails, TIER_PARAPET, 3.2, true)
			# handrail posts every 4th step on both sides (top of the cheek wall), one bar between them
			for si in 2:
				var s := -1.0 if si == 0 else 1.0
				var prev := Vector3.ZERO
				for k in range(0, n + 1, 4):
					var pp: Vector2 = P[k] + nrm * s * (w * 0.5 + 0.16)
					var top: float = y0 + riser * float(k) + TIER_PARAPET
					rails.box(_v(pp, top + 0.45), Vector3(0.06, 0.9, 0.06))
					var bar := _v(pp, top + 0.9)
					if k > 0:
						rails.beam(prev, bar, 0.05, 0.05)
					prev = bar
		last_y = y1
	tier_report[st.id] = {"steps": steps_total, "max_riser": snappedf(rise_max, 0.001), "top_y": snappedf(last_y, 0.01)}
	return last_y

# A short authored walk between stairs and a neighbouring path: linear grade, level across.
func _tier_path(p: Dictionary, stairs_top: Dictionary, walk: MB, walls: MB, rails: MB) -> void:
	var hw := float(p.width_m) * 0.5
	var wpts: Array = []
	for q in p.pts:  # authored in the core's local frame
		var wq := _lw(float(q[0]), float(q[1]))
		wpts.append([wq.x, wq.y])
	var pr := _tier_profile(wpts, hw)
	var P: PackedVector2Array = pr.P
	var N: PackedVector2Array = pr.N
	var n := P.size()
	var y_a: float = falls.origin.y + float(p.y_start) if p.has("y_start") else float(stairs_top.get(p.get("from_stairs", ""), falls.origin.y + float(p.y_end_nat)))
	var y_b: float = falls.origin.y + float(p.y_end_nat) + FALLS_WALK_LIFT_T
	if p.has("join_world"):
		var jy := _bench_y_near(Vector2(float(p.join_world[0]), float(p.join_world[1])), 4.0)
		if not is_nan(jy):
			y_b = jy
	var ys := PackedFloat32Array()
	var tot := 0.0
	for k in n - 1:
		tot += P[k].distance_to(P[k + 1])
	var acc := 0.0
	for k in n:
		if k > 0:
			acc += P[k - 1].distance_to(P[k])
		ys.append(lerpf(y_a, y_b, acc / maxf(tot, 0.01)))
	_tier_strip(P, N, ys, hw, walk, walls, rails, 0.0, 3.0)
	_tier_register(P, ys, hw, true)
	tier_report[p.id] = {"y_a": snappedf(y_a, 0.01), "y_b": snappedf(y_b, 0.01), "len": snappedf(tot, 0.1), "grade": snappedf(absf(y_b - y_a) / maxf(tot, 0.01), 0.001)}

const FALLS_WALK_LIFT_T := 0.055

func _build_sidewalk_link(st: SurfaceTool, pts: Array, full_half_width: float) -> void:
	var crossing := Vector2(65.563984,73.976398)
	var parkward := (crossing-Vector2(83.8,75.8)).normalized()
	var sections := []
	for i in pts.size():
		var p := Vector2(float(pts[i][0]),float(pts[i][1]))
		var before := Vector2(float(pts[maxi(i-1,0)][0]),float(pts[maxi(i-1,0)][1]))
		var after := Vector2(float(pts[mini(i+1,pts.size()-1)][0]),float(pts[mini(i+1,pts.size()-1)][1]))
		var incoming := (p-before).normalized() if i > 0 else (after-p).normalized()
		var outgoing := (after-p).normalized() if i+1 < pts.size() else incoming
		var left_in := Vector2(-incoming.y,incoming.x)
		var left_out := Vector2(-outgoing.y,outgoing.x)
		var miter := (left_in+left_out).normalized()
		var scale := minf(1.6,1.0/maxf(0.625,miter.dot(left_out)))
		var half_width := lerpf(0.75,full_half_width,
			clampf(((p-crossing).dot(parkward)-0.75)/2.5,0.0,1.0))
		var offset := miter*half_width*scale
		sections.append([_ground_b(p-offset,0.055),_ground_b(p+offset,0.055)])
	for i in range(sections.size()-1):
		var a: Array = sections[i]
		var b: Array = sections[i+1]
		# Shared mitered cross-sections make one continuous strip. Clipping only
		# the west edge leaves the City ramp's transverse end free of overlap.
		_emit_west_clipped_walk_triangle(st,[a[0],a[1],b[0]])
		_emit_west_clipped_walk_triangle(st,[a[1],b[1],b[0]])

func _add_walk_triangle(st: SurfaceTool, triangle: Array) -> void:
	var a: Vector3 = triangle[0]
	var b: Vector3 = triangle[1]
	var c: Vector3 = triangle[2]
	var normal_y := (b-a).cross(c-a).y
	if absf(normal_y) < 0.00000001:
		return
	# Godot's clockwise front face has negative cross.y in world X/Z.
	# SurfaceTool.generate_normals() then gives the upward shading normal.
	if normal_y > 0.0:
		triangle = [a,c,b]
	for v: Vector3 in triangle:
		st.set_uv(Vector2(v.x,v.z)*TIER_UV)
		st.add_vertex(v)

func _emit_west_clipped_walk_triangle(st: SurfaceTool, vertices: Array) -> void:
	var inverse := falls.affine_inverse()
	var polygon: Array[Vector2] = []
	for v: Vector3 in vertices:
		var local: Vector3 = inverse * v
		polygon.append(Vector2(local.x,local.z))
	# The centreline starts at local x=-62. The west half-width would project
	# over the City approach; retain x>=-62 with an inclusive edge.
	var clipped: Array[Vector2] = []
	for i in polygon.size():
		var a := polygon[i]
		var b := polygon[(i+1)%polygon.size()]
		var da := a.x+62.0
		var db := b.x+62.0
		if da >= 0.0:
			clipped.append(a)
		if (da >= 0.0) != (db >= 0.0):
			clipped.append(a.lerp(b,da/(da-db)))
	polygon = clipped
	if polygon.size() < 3:
		return
	for i in range(1,polygon.size()-1):
		var triangle := []
		for local in [polygon[0],polygon[i],polygon[i+1]]:
			var w: Vector3 = falls*Vector3(local.x,0.0,local.y)
			# The planted bank perimeter crosses the new walk near the north
			# core edge, 1-4 mm above its surface. A local grade swell keeps
			# the authored walk visible and physically topmost at that crossing.
			# It returns to the original grade before the old GIS trail join.
			var north_edge_lift := 0.008*smoothstep(38.0,39.6,local.y)*(1.0-smoothstep(40.7,41.7,local.y))
			triangle.append(_ground_b(Vector2(w.x,w.z),0.055+north_edge_lift))
		_add_walk_triangle(st,triangle)
func _box(label: String, p: Vector3, size: Vector3, material: Material, solid := true) -> Node3D:
	var root := Node3D.new()
	root.name = label
	root.position = p
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = material
	root.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		root.add_child(body)
		collision_count += 1
	add_child(root)
	return root

func _feature_point(f: Dictionary) -> Vector2:
	return Vector2(float(f.xz[0]), float(f.xz[1]))

func _build_feature(f: Dictionary) -> void:
	var p := _feature_point(f)
	match f.kind:
		"cottage": _cottage(p)
		"bridge_arches": _main_arches(p)
		"pavilion": pass  # _build_riverplace(): open Wyche arcade
		"mill": _mill(p)
		"fountain": pass  # _build_riverplace(): fountain sits on the RiverPlace terrace
		"steps": pass  # _build_riverplace(): stepped cascade
		"plaza": if f.id != "riverplace_plaza": _plaza(p, 12.0)
		"garden": _garden(p, f.id == "west_terrace_garden")
		"lawn": _lawn(p)
		"overlook": _overlook(p)
		"boardwalk": _boardwalk(p)
		"grand_bohemian": _grand_bohemian(p, f.get("footprint_xz", []))

func _disc(name: String, p: Vector2, rx: float, rz: float, material: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# A centre-to-rim fan buries most of a terrace in this sloping bank. Sample
	# the actual ground in short radial cells so paving, lawn and collision all
	# follow the same surface across their entire footprint.
	for ring in 6:
		var r0 := float(ring) / 6.0
		var r1 := float(ring + 1) / 6.0
		for i in 48:
			var a0 := TAU * i / 48.0
			var a1 := TAU * (i+1) / 48.0
			var a := _ground(p+Vector2(cos(a0)*rx*r0,sin(a0)*rz*r0), .09)
			var b := _ground(p+Vector2(cos(a0)*rx*r1,sin(a0)*rz*r1), .09)
			var c := _ground(p+Vector2(cos(a1)*rx*r0,sin(a1)*rz*r0), .09)
			var d := _ground(p+Vector2(cos(a1)*rx*r1,sin(a1)*rz*r1), .09)
			for v in [a,b,d,a,d,c]:
				st.set_uv(Vector2(v.x*.04,v.z*.04))
				st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = mesh
	mi.material_override = material
	add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)
	collision_count += 1

func _cottage(p: Vector2) -> void:
	# Three gables, stone lower level, deep slate roof and narrow tall windows
	# match the Falls Cottage silhouette seen beside the bridge in V01/V05/V06.
	var base: float = _height(p)
	_box("Falls_Cottage_stone",Vector3(p.x,base+2.2,p.y),Vector3(25,4.4,15),mats.stone)
	_box("Falls_Cottage_clapboard",Vector3(p.x,base+8.0,p.y),Vector3(25,7.2,15),mats.wood)
	for wing in [-1,0,1]:
		var x: float = p.x+float(wing)*8.0
		var roof := _box("cottage_slate_gable",Vector3(x,base+12.4,p.y),Vector3(8.7,1.0,17),mats.roof)
		roof.rotation.z = .38 if wing != 0 else -.38
		for front in [-1,1]:
			for floor_i in [0,1]:
				_box("cottage_window",Vector3(x,base+5.8+floor_i*3.8,p.y+front*7.57),Vector3(2.2,2.7,.13),mats.glass,false)
	for xoff in [-9,8]:
		_box("cottage_chimney",Vector3(p.x+xoff,base+14.9,p.y-3.5),Vector3(1.5,5.6,1.6),mats.stone)

func _grand_bohemian(p: Vector2, footprint: Array) -> void:
	# The OSM way 41373265 footprint sits above the east bridge landing. Its
	# reference silhouette is a broad lodge: dark gabled wings over a pale stone
	# arcade that steps down the steep Reedy bank. The top floor and roofs stay
	# level while each pier follows the local 4 m DEM.
	var floor_y := 4.5
	var wings := [
		[64.0, 120.0, 38.0, 27.0, 17.0, 28.0],
		[103.0, 121.0, 48.0, 31.0, 18.0, 32.0],
		[140.0, 120.0, 35.0, 24.0, 16.5, 27.5],
	]
	# Bennett: the hotel is not on stilts, it stands on a tall solid foundation. One solid stone podium fills the
	# whole OSM footprint from the lodge floor down to the bank on every side (stepped where the bank falls away).
	_bohemian_podium(footprint, floor_y)
	var windows := SurfaceTool.new()
	windows.begin(Mesh.PRIMITIVE_TRIANGLES)
	for wing in wings:
		var cx: float = wing[0]
		var cz: float = wing[1]
		var width: float = wing[2]
		var depth: float = wing[3]
		var wall_top: float = wing[4]
		var roof_top: float = wing[5]
		# Stone base, dark horizontal timber floors, and tall gabled roof.
		_box("bohemian_stone_base", Vector3(cx, floor_y + 1.5, cz), Vector3(width, 3.0, depth), mats.stone)
		_box("bohemian_lodge_wing", Vector3(cx, floor_y + (wall_top - floor_y) * 0.5, cz),
			Vector3(width, wall_top - floor_y, depth), mats.wood)
		_gable_roof(cx, cz, width + 1.2, depth + 1.2, wall_top, roof_top)
		# The authored gable mesh is visual-only. Give riders a single coarse
		# roof envelope so they cannot fly through the roof above the wall box.
		_roof_collision("bohemian_roof_collision", Vector3(cx, (wall_top + roof_top) * 0.5, cz),
			Vector3(width + 1.2, roof_top - wall_top, depth + 1.2))
		# Repeated inset windows retain the real lodge's strong vertical bays.
		var count := maxi(3, floori(width / 4.5))
		for side in [-1.0, 1.0]:
			var z: float = cz + side * (depth * 0.5 + 0.045)
			for floor_i in 3:
				var wy := floor_y + 4.8 + floor_i * 3.35
				for wi in count:
					var wx := cx - width * 0.5 + (float(wi) + 0.5) * width / count
					_add_window_quad(windows, wx, wy, z, 1.55, 2.25, side)
	var glazing := windows.commit()
	var glass := MeshInstance3D.new()
	glass.name = "bohemian_lodge_windows"
	glass.mesh = glazing
	glass.material_override = mats.glass
	add_child(glass)
	# Hotel entrance faces the bridge landing. The canopy and pale parapet make
	# the approach legible from the east arm of Liberty Bridge.
	_box("bohemian_entry_canopy", Vector3(63.0, floor_y + 7.4, 104.4),
		Vector3(16.0, 0.55, 7.0), mats.stone, false)
	_box("bohemian_entry_portal", Vector3(63.0, floor_y + 2.8, 108.0),
		Vector3(7.0, 5.6, 0.35), mats.glass, false)

func _roof_collision(label: String, p: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = label
	body.position = p
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collision.shape = shape
	body.add_child(collision)
	add_child(body)
	collision_count += 1

func _add_window_quad(st: SurfaceTool, x: float, y: float, z: float, w: float, h: float, side: float) -> void:
	var n := Vector3(0, 0, side)
	var a := Vector3(x - w * 0.5, y - h * 0.5, z)
	var b := Vector3(x + w * 0.5, y - h * 0.5, z)
	var c := Vector3(x - w * 0.5, y + h * 0.5, z)
	var d := Vector3(x + w * 0.5, y + h * 0.5, z)
	var tri := [a, c, b, b, c, d] if side > 0 else [a, b, c, b, d, c]
	for v in tri:
		st.set_normal(n)
		st.add_vertex(v)

func _gable_roof(cx: float, cz: float, width: float, depth: float, eave_y: float, peak_y: float) -> void:
	var x0 := cx - width * 0.5
	var x1 := cx + width * 0.5
	var z0 := cz - depth * 0.5
	var zm := cz
	var z1 := cz + depth * 0.5
	var a := Vector3(x0, eave_y, z0)
	var b := Vector3(x1, eave_y, z0)
	var c := Vector3(x0, peak_y, zm)
	var d := Vector3(x1, peak_y, zm)
	var e := Vector3(x0, eave_y, z1)
	var f := Vector3(x1, eave_y, z1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [a,c,b,b,c,d,c,e,d,d,e,f,a,b,e,b,f,e,a,c,e,c,f,e]:
		st.add_vertex(v)
	st.generate_normals()
	var roof := MeshInstance3D.new()
	roof.name = "bohemian_steep_roof"
	roof.mesh = st.commit()
	roof.material_override = mats.roof
	add_child(roof)

func _main_arches(p: Vector2) -> void:
	# Two open white concrete arches at the source OSM street/river crossing.
	# Local X follows South Main Street; local Z spans the roadway. The old
	# downtown bridge massing is skipped while its surveyed deck height remains.
	var deck_y := _height(p)
	var tangent := Vector2(-4.8,6.8).normalized()
	var root3 := Node3D.new()
	root3.name = "South_Main_white_two_arch_bridge"
	root3.position = Vector3(p.x,deck_y,p.y)
	root3.rotation.y = -atan2(tangent.y,tangent.x)
	add_child(root3)
	_bridge_piece(root3,"road_deck",Vector3(0,-.43,0),Vector3(28,.9,17.5),mats.stone)
	for side in [-1,1]:
		_bridge_piece(root3,"white_balustrade",Vector3(0,.66,side*8.55),Vector3(28,1.05,.5),mats.white)
		for x in range(-13,14,2):
			_bridge_piece(root3,"balustrade_post",Vector3(x,1.35,side*8.55),Vector3(.28,.55,.68),mats.white,false)
	for face in [-1,1]:
		for x in [-12.0,0.0,12.0]:
			_bridge_piece(root3,"arch_pier",Vector3(x,-3.2,face*8.75),Vector3(1.6,5.6,1.4),mats.white)
		for center in [-6.0,6.0]:
			_arch_spandrel(root3, center, float(face)*8.75)

func _arch_spandrel(parent: Node3D, center: float, z: float) -> void:
	# A smooth masonry spandrel follows the open semicircular soffit. Individual
	# box voussoirs made both openings read as a row of white teeth from W01.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 32:
		var a0 := PI*float(i)/32.0
		var a1 := PI*float(i+1)/32.0
		var x0 := center-5.25*cos(a0)
		var x1 := center-5.25*cos(a1)
		var y0 := -6.0+4.75*sin(a0)
		var y1 := -6.0+4.75*sin(a1)
		for side in [-.7,.7]:
			var v0 := Vector3(x0,y0,z+side)
			var v1 := Vector3(x1,y1,z+side)
			var v2 := Vector3(x0,-.88,z+side)
			var v3 := Vector3(x1,-.88,z+side)
			var tri := [v0,v1,v2,v1,v3,v2] if side < 0 else [v0,v2,v1,v1,v2,v3]
			for v in tri:
				st.add_vertex(v)
		for v in [Vector3(x0,y0,z-.7),Vector3(x1,y1,z-.7),Vector3(x0,y0,z+.7),
			Vector3(x1,y1,z-.7),Vector3(x1,y1,z+.7),Vector3(x0,y0,z+.7)]:
			st.add_vertex(v)
	st.generate_normals()
	var mesh := st.commit()
	var mi := MeshInstance3D.new()
	mi.name = "white_arch_spandrel"
	mi.mesh = mesh
	mi.material_override = mats.white
	parent.add_child(mi)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = mesh.create_trimesh_shape()
	body.add_child(cs)
	parent.add_child(body)
	collision_count += 1

func _bridge_piece(parent: Node3D, label: String, p: Vector3, size: Vector3, material: Material, solid := true) -> void:
	var node := Node3D.new()
	node.name = label
	node.position = p
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = material
	node.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		body.add_child(cs)
		node.add_child(body)
		collision_count += 1
	parent.add_child(node)

func _mill(p: Vector2) -> void:
	var y: float = _height(p)
	_box("Huguenot_Mill_brick",Vector3(p.x,y+5.5,p.y),Vector3(26,11,14),mats.brick)
	_box("Huguenot_Mill_roof",Vector3(p.x,y+11.4,p.y),Vector3(28,1.1,16),mats.roof)
	for i in 6:
		_box("mill_riverside_window",Vector3(p.x-10+i*4,y+6.7,p.y+7.1),Vector3(2.1,3.3,.13),mats.glass,false)

func _plaza(p: Vector2, radius: float) -> void:
	_disc("riverfront_plaza",p,radius,radius*.72,mats.walk)
	for i in 12:
		var angle := TAU*i/12.0
		var q := p+Vector2(cos(angle)*radius,sin(angle)*radius*.72)
		_box("plaza_stone_coping",_ground(q,.18),Vector3(1.5,.3,.65),mats.stone)

func _garden(p: Vector2, terrace_rail := false) -> void:
	_disc("west_stone_garden_terrace" if terrace_rail else "stone_garden_terrace",p,9.0,6.3,mats.stone)
	for i in 20:
		var angle := TAU*i/20.0
		var q := p+Vector2(cos(angle)*8.5,sin(angle)*5.9)
		_box("garden_stone_edge",_ground(q,.19),Vector3(1.15,.35,.52),mats.stone)
	if terrace_rail:
		for i in 11:
			var q := p+Vector2(-7.5+i*1.5,5.1)
			_box("west_terrace_black_post",_ground(q,.72),Vector3(.08,1.44,.08),mats.rail)
			if i < 10:
				var mid := q+Vector2(.75,0)
				_box("west_terrace_black_rail",_ground(mid,1.27),Vector3(1.55,.12,.1),mats.rail)
				_box("west_terrace_black_midrail",_ground(mid,.74),Vector3(1.55,.09,.09),mats.rail)

func _lawn(p: Vector2) -> void:
	_disc("amphitheatre_lawn",p,24,16,mats.grass)
	for ring in [13.0,18.0,23.0]:
		for i in 20:
			var angle := PI*.15+PI*1.7*i/20.0
			var q := p+Vector2(cos(angle)*ring,sin(angle)*ring*.67)
			_box("low_lawn_riser",_ground(q,.08),Vector3(1.5,.16,.35),mats.stone)

func _overlook(p: Vector2) -> void:
	_disc("falls_overlook",p,5.2,4.0,mats.stone)
	for i in 10:
		var q := p+Vector2(-5+i*1.1,3.2)
		_box("overlook_black_rail",_ground(q,.75),Vector3(.08,1.5,.08),mats.rail,false)

func _boardwalk(p: Vector2) -> void:
	# A raised but low boardwalk through the Cancer Survivors planting.
	for i in 20:
		var q := p+Vector2(i*1.4-14,2.5*sin(i*.17))
		_box("Cancer_Survivors_boardwalk",_ground(q,.27),Vector3(1.52,.34,3.1),mats.wood)

func _build_planting() -> void:
	# Low garden beds keep a clear stone centre and place small coloured blooms
	# among shrubs, as in the west terrace reference rather than bare pink dots.
	var flower := SphereMesh.new()
	flower.radius = .045
	flower.height = .09
	flower.radial_segments = 6
	flower.rings = 3
	var shrub := SphereMesh.new()
	shrub.radius = .34
	shrub.height = .4
	shrub.radial_segments = 5
	shrub.rings = 2
	var anchors: Array = plan.seasonal_flower_anchors
	var blooms := MultiMesh.new()
	blooms.transform_format = MultiMesh.TRANSFORM_3D
	blooms.mesh = flower
	blooms.instance_count = anchors.size()*128
	var bushes := MultiMesh.new()
	bushes.transform_format = MultiMesh.TRANSFORM_3D
	bushes.mesh = shrub
	bushes.instance_count = anchors.size()*64
	var rng := RandomNumberGenerator.new()
	rng.seed = 512006
	var flower_index := 0
	var shrub_index := 0
	for raw in anchors:
		var c := Vector2(float(raw[0]),float(raw[1]))
		for j in 64:
			var r := 4.0+rng.randf()*3.1
			var a := rng.randf()*TAU
			var p := c+Vector2(cos(a)*r,sin(a)*r*.68)
			var scale := .8+rng.randf()*.55
			bushes.set_instance_transform(shrub_index,Transform3D(Basis.IDENTITY.scaled(Vector3(scale,scale,scale)),_ground(p,.20)))
			shrub_index += 1
			for k in 2:
				var q := p+Vector2(rng.randf_range(-.2,.2),rng.randf_range(-.2,.2))
				blooms.set_instance_transform(flower_index,Transform3D(Basis(),_ground(q,.42+rng.randf()*.08)))
				flower_index += 1
	var shrub_inst := MultiMeshInstance3D.new()
	shrub_inst.name = "garden_shrub_beds"
	shrub_inst.multimesh = bushes
	shrub_inst.material_override = mats.shrub
	add_child(shrub_inst)
	var bloom_inst := MultiMeshInstance3D.new()
	bloom_inst.name = "seasonal_flower_beds"
	bloom_inst.multimesh = blooms
	bloom_inst.material_override = mats.flower
	add_child(bloom_inst)

# =====================================================================================================================
# Build 3 (Falls district): flat path benches, RiverPlace concrete promenade + stepped cascade, open Wyche arcade,
# River St bridge substructure, Grand Bohemian podium.  All colliders are trimesh/box; nothing here runs per frame.
# =====================================================================================================================

# Flat-ish triangle/quad accumulator. Vertex order is fixed up from an outward-normal hint (Godot's front face is
# clockwise, i.e. the front normal is -(b-a)x(c-a)), so callers only say which way a face should look.
class MB:
	var st := SurfaceTool.new()
	var count := 0
	func _init() -> void:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_smooth_group(-1)
	func tri(a: Vector3, b: Vector3, c: Vector3, hint: Vector3, ua := Vector2.ZERO, ub := Vector2.ZERO, uc := Vector2.ZERO) -> void:
		var n := (b - a).cross(c - a)
		if n.length_squared() < 1e-10:
			return
		if -n.dot(hint) < 0.0:
			var t := b
			b = c
			c = t
			var tu := ub
			ub = uc
			uc = tu
		st.set_uv(ua)
		st.add_vertex(a)
		st.set_uv(ub)
		st.add_vertex(b)
		st.set_uv(uc)
		st.add_vertex(c)
		count += 1
	func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, ua := Vector2(0, 0), ub := Vector2(1, 0), uc := Vector2(1, 1), ud := Vector2(0, 1)) -> void:
		tri(a, b, c, hint, ua, ub, uc)
		tri(a, c, d, hint, ua, uc, ud)
	# Axis-aligned-in-local-frame box: `ax` is the local +X direction (unit, horizontal), `up` is world Y.
	func box(center: Vector3, size: Vector3, ax := Vector3.RIGHT, uvs := 0.5) -> void:
		var x := ax.normalized() * size.x * 0.5
		var z := Vector3.UP.cross(ax.normalized()) * size.z * 0.5
		var y := Vector3.UP * size.y * 0.5
		var p := func(sx: float, sy: float, sz: float) -> Vector3: return center + x * sx + y * sy + z * sz
		_face(p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), -z.normalized(), size.x, size.y, uvs)
		_face(p.call(1, -1, 1), p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(1, 1, 1), z.normalized(), size.x, size.y, uvs)
		_face(p.call(-1, -1, 1), p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), -x.normalized(), size.z, size.y, uvs)
		_face(p.call(1, -1, -1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(1, 1, -1), x.normalized(), size.z, size.y, uvs)
		_face(p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), Vector3.UP, size.x, size.z, uvs)
		_face(p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, -1, -1), p.call(-1, -1, -1), Vector3.DOWN, size.x, size.z, uvs)
	func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, hint: Vector3, w: float, h: float, uvs: float) -> void:
		quad(a, b, c, d, hint, Vector2(0, 0), Vector2(w * uvs, 0), Vector2(w * uvs, h * uvs), Vector2(0, h * uvs))
	# Square-section beam between two points.
	func beam(a: Vector3, b: Vector3, thick_w: float, thick_h: float) -> void:
		var d := b - a
		if d.length() < 0.01:
			return
		var dn := d.normalized()
		var side := dn.cross(Vector3.UP)
		if side.length() < 0.05:
			side = Vector3.RIGHT
		side = side.normalized()
		var up := side.cross(dn).normalized()
		var hw := side * thick_w * 0.5
		var hh := up * thick_h * 0.5
		var c := [a - hw - hh, a + hw - hh, a + hw + hh, a - hw + hh]
		var e := [b - hw - hh, b + hw - hh, b + hw + hh, b - hw + hh]
		var outs := [-up, side, up, -side]
		for i in 4:
			var j := (i + 1) % 4
			quad(c[i], c[j], e[j], e[i], outs[i])
		quad(c[0], c[1], c[2], c[3], -dn)
		quad(e[0], e[1], e[2], e[3], dn)
	func commit() -> ArrayMesh:
		if count == 0:
			return null
		st.generate_normals()
		return st.commit()

func _emit(mb: MB, label: String, material: Material, collide := true, backface := false, shadow := true) -> MeshInstance3D:
	var mesh := mb.commit()
	if mesh == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	mi.material_override = material
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	if collide:
		var body := StaticBody3D.new()
		body.name = label + "_collision"
		var cs := CollisionShape3D.new()
		cs.shape = mesh.create_trimesh_shape()
		cs.shape.backface_collision = backface
		body.add_child(cs)
		add_child(body)
		collision_count += 1
	return mi

func _v(p: Vector2, y: float) -> Vector3:
	return Vector3(p.x, y, p.y)

# ---- flat path benches (Bennett: "make the trails in Falls Park flat") ----------------------------------------------
const BENCH_DS := 1.0        # centre-line spacing (m)
const BENCH_G := 0.05        # along-path grade limit the profile is raised to (fill-only, never below the DEM)
const BENCH_MAX_ABOVE := 1.6 # never raise a bench more than this over its own DEM (steeper stretches become stairs)
const BENCH_STAIR_SLOPE := 0.06
const BENCH_RISER := 0.16
const BENCH_MARGIN := 0.25   # surface is this much wider than the GIS width each side
var bench_segs := []
var bench_profiles := []
var bench_report := []       # per path: [id, start_y, end_y, max_grade, max_cross, stairs, len]

func _bench_profile(line: Dictionary) -> Dictionary:
	var raw: Array = line.pts
	var pts := PackedVector2Array()
	for q in raw:
		pts.append(Vector2(float(q[0]), float(q[1])))
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	if total < 0.5:
		return {}
	var n := maxi(2, int(ceil(total / BENCH_DS)) + 1)
	var P := PackedVector2Array()
	var seg := 0
	var acc := 0.0
	for k in n:
		var target := total * float(k) / float(n - 1)
		while seg < pts.size() - 2 and acc + pts[seg].distance_to(pts[seg + 1]) < target:
			acc += pts[seg].distance_to(pts[seg + 1])
			seg += 1
		var l := pts[seg].distance_to(pts[seg + 1])
		var t := 0.0 if l < 1e-6 else clampf((target - acc) / l, 0.0, 1.0)
		P.append(pts[seg].lerp(pts[seg + 1], t))
	var hw: float = float(line.width_m) * 0.5 + BENCH_MARGIN
	# The simplified GIS lines have sharp corners; their offset edges would fold over on the inside of a bend
	# (curvature radius < half width). A few binomial passes (ends fixed, so junction nodes stay put) open the corners up.
	for _pass in 8:
		var q := P.duplicate()
		for k in range(1, n - 1):
			q[k] = P[k - 1] * 0.25 + P[k] * 0.5 + P[k + 1] * 0.25
		P = q
	var N := PackedVector2Array()
	for k in n:
		var d := P[mini(k + 1, n - 1)] - P[maxi(k - 1, 0)]
		d = d.normalized() if d.length() > 1e-6 else Vector2.RIGHT
		N.append(Vector2(-d.y, d.x))
	var env := PackedFloat32Array()
	var gd := PackedFloat32Array()  # ground just outside each edge (for the skirt walls): [k*4+0..3] = left down, left up, right down, right up
	gd.resize(n * 4)
	for k in n:
		var e := _height(P[k])
		for off: float in [-(hw + 0.45), -hw * 0.5, hw * 0.5, hw + 0.45]:
			e = maxf(e, _height(P[k] + N[k] * float(off)))
		var near_core := 0.0
		if terrain.has_method("falls_y"):
			var lc: Vector3 = falls.affine_inverse() * Vector3(P[k].x, 0.0, P[k].y)
			if absf(lc.x) < 76.0 and absf(lc.z) < 54.0:
				near_core = 0.45  # the planted bank annulus round the core sits up to ~0.4 m over the DEM
		env.append(e + 0.03 + near_core)
		gd[k * 4] = _height(P[k] - N[k] * (hw + 0.3))
		gd[k * 4 + 1] = _height(P[k] - N[k] * (hw + 0.9))
		gd[k * 4 + 2] = _height(P[k] + N[k] * (hw + 0.3))
		gd[k * 4 + 3] = _height(P[k] + N[k] * (hw + 0.9))
	var h := env.duplicate()
	# a short moving average keeps the bench from tracking DEM noise, never dipping under the envelope
	var sm := h.duplicate()
	for k in n:
		var s := 0.0
		var c := 0
		for j in range(maxi(0, k - 3), mini(n, k + 4)):
			s += h[j]
			c += 1
		sm[k] = maxf(env[k], s / float(c))
	h = sm
	var pf := {"id": line.id, "kind": line.kind, "P": P, "N": N, "env": env, "h": h, "fl": env.duplicate(), "gd": gd, "hw": hw, "ds": total / float(n - 1), "len": total}
	_bench_regrade(pf)
	return pf

func _bench_regrade(pf: Dictionary) -> void:
	var h: PackedFloat32Array = pf.h
	var env: PackedFloat32Array = pf.env
	var fl: PackedFloat32Array = pf.fl  # levels demanded by junctions/overlaps: exempt from the fill cap
	var n := h.size()
	var drop: float = BENCH_G * float(pf.ds)
	for k in range(1, n):
		h[k] = maxf(fl[k], minf(maxf(h[k], h[k - 1] - drop), env[k] + BENCH_MAX_ABOVE))
	for k in range(n - 2, -1, -1):
		h[k] = maxf(fl[k], minf(maxf(h[k], h[k + 1] - drop), env[k] + BENCH_MAX_ABOVE))
	# junction levels are exempt from the cap: carry them outward as a stair-steep ramp (<= 0.5 m per metre) so
	# no sample ever jumps more than a flight of stairs can cover
	var steep: float = 0.5 * float(pf.ds)
	for k in range(1, n):
		h[k] = maxf(h[k], h[k - 1] - steep)
	for k in range(n - 2, -1, -1):
		h[k] = maxf(h[k], h[k + 1] - steep)
	pf.h = h

func _bench_sync(profs: Array) -> void:
	# Paths meet at GIS nodes, cross, and are sometimes double-mapped side by side. Wherever two path surfaces overlap
	# (centre lines closer than the two half widths) they are raised to the higher one, so no path joins another with a
	# step or lays a second surface a few cm off the first. Only ever raises: benches stay fill-only.
	var grid := {}
	for pi in profs.size():
		var P: PackedVector2Array = profs[pi].P
		for k in P.size():
			grid.get_or_add(Vector2i(floori(P[k].x / 3.0), floori(P[k].y / 3.0)), []).append(Vector2i(pi, k))
	for _round in 12:
		var changed := false
		for pi in profs.size():
			var pf: Dictionary = profs[pi]
			var P: PackedVector2Array = pf.P
			var h: PackedFloat32Array = pf.h
			var fl: PackedFloat32Array = pf.fl
			for k in P.size():
				var target: float = h[k]
				var hits := []
				var c := Vector2i(floori(P[k].x / 3.0), floori(P[k].y / 3.0))
				for dx in range(-2, 3):
					for dz in range(-2, 3):
						for ref in grid.get(c + Vector2i(dx, dz), []):
							if ref.x == pi:
								continue
							var other: Dictionary = profs[ref.x]
							# surfaces overlap when the centre lines are closer than the two half widths
							if (other.P as PackedVector2Array)[ref.y].distance_to(P[k]) <= float(pf.hw) + float(other.hw) + 0.5:
								hits.append(ref)
								target = maxf(target, (other.h as PackedFloat32Array)[ref.y])
				if target > h[k] + 0.001:
					h[k] = target
					fl[k] = maxf(fl[k], target)
					changed = true
				for ref in hits:
					var oh: PackedFloat32Array = profs[ref.x].h
					var ofl: PackedFloat32Array = profs[ref.x].fl
					if target > oh[ref.y] + 0.001:
						oh[ref.y] = target
						ofl[ref.y] = maxf(ofl[ref.y], target)
						changed = true
			pf.h = h
			pf.fl = fl
		for pf in profs:
			_bench_regrade(pf)
		if not changed:
			break

func _build_benches() -> void:
	var t0 := Time.get_ticks_msec()
	var profs: Array = []
	for line in plan.paths:
		if line.id == "sidewalk_4090_falls_link" or line.pts.size() < 2:
			continue
		var pf := _bench_profile(line)
		if not pf.is_empty():
			profs.append(pf)
	_bench_sync(profs)
	bench_profiles = profs
	var walk := {"walk": MB.new(), "stone": MB.new()}
	var walls := MB.new()
	for pf in profs:
		_bench_emit(pf, walk[pf.kind], walls)
	for kind in walk:
		var mi := _emit(walk[kind], "gis_%s_walks" % kind, mats.stone if kind == "stone" else mats.walk, true, false)
		if mi != null:
			walk_meshes[kind] = mi
	_emit(walls, "gis_bench_retaining_walls", mats.wallstone, true, true)
	if terrain.has_method("falls_bench_register"):
		terrain.falls_bench_register(bench_segs)
	print("FALLS_BENCHES paths=", profs.size(), " segments=", bench_segs.size(), " build_ms=", Time.get_ticks_msec() - t0)

func _bench_emit(pf: Dictionary, walk: MB, walls: MB) -> void:
	var P: PackedVector2Array = pf.P
	var N: PackedVector2Array = pf.N
	var h: PackedFloat32Array = pf.h
	var gd: PackedFloat32Array = pf.gd
	var hw: float = pf.hw
	var n := P.size()
	var arc := 0.0
	var max_grade := 0.0
	var stairs := 0
	for k in n - 1:
		var a := P[k]
		var b := P[k + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 0.01:
			continue
		var ya := h[k]
		var yb := h[k + 1]
		bench_segs.append([a, b, ya, yb, hw])
		var la := _v(a - N[k] * hw, ya)
		var ra := _v(a + N[k] * hw, ya)
		var lb := _v(b - N[k + 1] * hw, yb)
		var rb := _v(b + N[k + 1] * hw, yb)
		var slope := absf(yb - ya) / seg_len
		if slope > BENCH_STAIR_SLOPE:
			var cnt := maxi(1, int(ceil(absf(yb - ya) / BENCH_RISER)))
			stairs += cnt
			var prev_y := ya
			for i in cnt:
				var t0 := float(i) / float(cnt)
				var t1 := float(i + 1) / float(cnt)
				var yy := ya + (yb - ya) * t1
				var l0 := la.lerp(lb, t0)
				var r0 := ra.lerp(rb, t0)
				var l1 := la.lerp(lb, t1)
				var r1 := ra.lerp(rb, t1)
				l0.y = yy
				r0.y = yy
				l1.y = yy
				r1.y = yy
				walk.quad(l0, r0, r1, l1, Vector3.UP, Vector2(l0.x, l0.z) * TIER_UV, Vector2(r0.x, r0.z) * TIER_UV, Vector2(r1.x, r1.z) * TIER_UV, Vector2(l1.x, l1.z) * TIER_UV)
				var lo_l := l0
				var lo_r := r0
				lo_l.y = prev_y
				lo_r.y = prev_y
				var face := (b - a).normalized()
				var facing := _v(-face if yb > ya else face, 0.0)  # the riser looks toward the lower tread
				walk.quad(lo_l, lo_r, r0, l0, facing, Vector2.ZERO, Vector2(1, 0), Vector2(1, 1), Vector2(0, 1))
				prev_y = yy
		else:
			walk.quad(la, ra, rb, lb, Vector3.UP, Vector2(la.x, la.z) * TIER_UV, Vector2(ra.x, ra.z) * TIER_UV, Vector2(rb.x, rb.z) * TIER_UV, Vector2(lb.x, lb.z) * TIER_UV)
			max_grade = maxf(max_grade, slope)
		# edge walls: down to the bank below, or up to the bank above (double-sided, stone courses)
		for side: float in [0, 1]:
			var s := -1.0 if side == 0 else 1.0
			var e0 := a + N[k] * hw * s
			var e1 := b + N[k + 1] * hw * s
			var down0: float = gd[k * 4 + side * 2]
			var down1: float = gd[(k + 1) * 4 + side * 2]
			var up0: float = gd[k * 4 + side * 2 + 1]
			var up1: float = gd[(k + 1) * 4 + side * 2 + 1]
			var bot0 := minf(down0, ya) - 0.4
			var bot1 := minf(down1, yb) - 0.4
			var top0 := maxf(ya, minf(up0 + 0.2, ya + 2.2))
			var top1 := maxf(yb, minf(up1 + 0.2, yb + 2.2))
			var out := _v(N[k] * s, 0.0)
			walls.quad(_v(e0, bot0), _v(e1, bot1), _v(e1, top1), _v(e0, top0), out,
				Vector2((arc) / 1.6, bot0 / 1.6), Vector2((arc + seg_len) / 1.6, bot1 / 1.6),
				Vector2((arc + seg_len) / 1.6, top1 / 1.6), Vector2(arc / 1.6, top0 / 1.6))
		arc += seg_len
	# report: heights at ends, grade along (non-stair stretches), cross-slope is 0 by construction
	bench_report.append([pf.id, snappedf(h[0], 0.01), snappedf(h[n - 1], 0.01), snappedf(max_grade, 0.001), 0.0, stairs, snappedf(float(pf.len), 0.1)])

func _bench_y_near(p: Vector2, radius: float) -> float:
	var best := NAN
	var best_d := INF
	for e in bench_segs:
		var a: Vector2 = e[0]
		var ab: Vector2 = (e[1] as Vector2) - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d <= radius and d < best_d:
			best_d = d
			best = lerpf(float(e[2]), float(e[3]), t)
	return best

# Ground for the connector strips that must meet a bench without a step: bench height inside/near a corridor,
# blending to the DEM over the next 3 m.
func _ground_b(p: Vector2, up := 0.0) -> Vector3:
	var best := INF
	var by := NAN
	if not bench_segs.is_empty():
		for e in bench_segs:
			var a: Vector2 = e[0]
			var ab: Vector2 = (e[1] as Vector2) - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
			var d := p.distance_to(a + ab * t) - float(e[4])
			if d < best:
				best = d
				by = lerpf(float(e[2]), float(e[3]), t)
	var ground := _height(p)
	if is_nan(by) or best > 3.0:
		return Vector3(p.x, ground + up, p.y)
	var w := 1.0 - smoothstep(0.0, 3.0, best)
	return Vector3(p.x, lerpf(ground + 0.055, by, w) + up - 0.055, p.y)

# ---- RiverPlace ------------------------------------------------------------------------------------------------------
var riverplace_report := {}

func _build_riverplace() -> void:
	var rp: Dictionary = plan.get("riverplace", {})
	if rp.is_empty():
		return
	_promenade(rp.promenade)
	_riverplace_terrace(rp)
	_wyche_pavilion(rp.pavilion)
	_river_st_bridge(rp.river_st_bridge)
	_s_main_underpass()

func _promenade(cfg: Dictionary) -> void:
	# Light concrete over the SRT through RiverPlace (Bennett: the trail there is concrete, not asphalt). Visual only,
	# like the trail ribbon it covers: the terrain collider is the ground, the ribbon sits on it by the trail lift.
	var pts: Array = cfg.pts
	var hw: float = float(cfg.width_m) * 0.5
	var lift: float = float(cfg.trail_lift_m) + 0.035
	var mb := MB.new()
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	var arc := 0.0
	for i in pts.size():
		var p := Vector2(float(pts[i][0]), float(pts[i][1]))
		var before := Vector2(float(pts[maxi(i - 1, 0)][0]), float(pts[maxi(i - 1, 0)][1]))
		var after := Vector2(float(pts[mini(i + 1, pts.size() - 1)][0]), float(pts[mini(i + 1, pts.size() - 1)][1]))
		var d := (after - before).normalized()
		var nrm := Vector2(-d.y, d.x)
		var l := _ground(p - nrm * hw, lift)
		var r := _ground(p + nrm * hw, lift)
		if i > 0:
			var seg := Vector2(prev_l.x, prev_l.z).distance_to(Vector2(l.x, l.z))
			mb.quad(prev_l, prev_r, r, l, Vector3.UP, Vector2(arc / 3.0, 0), Vector2(arc / 3.0, 1), Vector2((arc + seg) / 3.0, 1), Vector2((arc + seg) / 3.0, 0))
			arc += seg
		prev_l = l
		prev_r = r
	_emit(mb, "RiverPlace_concrete_promenade", mats.concrete, false, false, false)

func _closest_on_polyline(pts: Array, p: Vector2) -> Vector2:
	var best := Vector2(float(pts[0][0]), float(pts[0][1]))
	var best_d := INF
	for i in pts.size() - 1:
		var a := Vector2(float(pts[i][0]), float(pts[i][1]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][1]))
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		if q.distance_to(p) < best_d:
			best_d = q.distance_to(p)
			best = q
	return best

func _riverplace_terrace(rp: Dictionary) -> void:
	# Terraced plaza + a real stepped flight down to the riverwalk, with a water sheet on the middle of the steps.
	var cfg: Dictionary = rp.steps
	var d := Vector2(float(cfg.dir[0]), float(cfg.dir[1])).normalized()  # toward the river = down the flight
	var e := Vector2(-d.y, d.x)
	var width: float = float(cfg.width_m)
	var tread := 0.34
	var promenade_hw: float = float(rp.promenade.width_m) * 0.5
	var start := Vector2(float(cfg.xz[0]), float(cfg.xz[1]))
	var walk := _closest_on_polyline(rp.promenade.pts, start)
	# bottom edge of the flight: just short of the promenade's edge
	var bottom := walk - d * (promenade_hw + 0.2)
	var y_bot := _height(bottom) + float(rp.promenade.trail_lift_m) + 0.035
	var level := y_bot + 8.0 * BENCH_RISER
	var n_steps := 8
	var center := bottom
	for _iter in 3:
		var len_try := float(n_steps) * tread
		center = bottom - d * (len_try + 9.0)
		level = y_bot + 3.0 * BENCH_RISER
		for si in 12:
			var ang := TAU * float(si) / 12.0
			level = maxf(level, _height(center + d * cos(ang) * 10.0 + e * sin(ang) * 12.0) + 0.06)
		level = maxf(level, _height(center) + 0.06)
		level = minf(level, y_bot + 26.0 * BENCH_RISER)
		n_steps = clampi(int(round((level - y_bot) / BENCH_RISER)), 3, 26)
	var riser := (level - y_bot) / float(n_steps)
	var length := float(n_steps) * tread
	var top := bottom - d * length
	center = top - d * 9.0
	# --- plaza pad (concrete top, stone skirt to the bank)
	var pad := MB.new()
	var pad_walls := MB.new()
	var rx := 8.5
	var rz := 12.0
	var seg_n := 40
	for i in seg_n:
		var a0 := TAU * float(i) / float(seg_n)
		var a1 := TAU * float(i + 1) / float(seg_n)
		var p0 := center + d * cos(a0) * rx + e * sin(a0) * rz
		var p1 := center + d * cos(a1) * rx + e * sin(a1) * rz
		pad.tri(_v(center, level), _v(p0, level), _v(p1, level), Vector3.UP, center / 3.0, p0 / 3.0, p1 / 3.0)
		var g0 := minf(_height(p0 + (p0 - center).normalized() * 0.5), level) - 0.5
		var g1 := minf(_height(p1 + (p1 - center).normalized() * 0.5), level) - 0.5
		pad_walls.quad(_v(p0, g0), _v(p1, g1), _v(p1, level), _v(p0, level), _v(p0 - center, 0.0),
			Vector2(float(i) * 1.6, g0 / 1.6), Vector2(float(i + 1) * 1.6, g1 / 1.6), Vector2(float(i + 1) * 1.6, level / 1.6), Vector2(float(i) * 1.6, level / 1.6))
	# strip joining the ellipse to the flight's top edge across its whole width (no gap, no overlap with the treads)
	var strip_a := top - d * 0.7
	pad.quad(_v(strip_a - e * width * 0.5, level), _v(strip_a + e * width * 0.5, level), _v(top + e * width * 0.5, level), _v(top - e * width * 0.5, level), Vector3.UP,
		Vector2(0, 0), Vector2(width / 3.0, 0), Vector2(width / 3.0, 0.23), Vector2(0, 0.23))
	_emit(pad, "RiverPlace_terrace_floor", mats.concrete, true)
	_emit(pad_walls, "RiverPlace_terrace_wall", mats.wallstone, true, true)
	# --- the flight
	var steps := MB.new()
	var cheeks := MB.new()
	var water := MB.new()
	var wc: float = float(cfg.water_width_m) * 0.5
	for k in n_steps:
		var s0 := float(k) * tread
		var s1 := s0 + tread
		var yk := level - float(k + 1) * riser
		var ytop := level - float(k) * riser
		var a := top + d * s0
		var b := top + d * s1
		steps.quad(_v(a - e * width * 0.5, yk), _v(a + e * width * 0.5, yk), _v(b + e * width * 0.5, yk), _v(b - e * width * 0.5, yk), Vector3.UP,
			Vector2(0, s0), Vector2(width / 3.0, s0), Vector2(width / 3.0, s1), Vector2(0, s1))
		steps.quad(_v(a - e * width * 0.5, yk), _v(a + e * width * 0.5, yk), _v(a + e * width * 0.5, ytop), _v(a - e * width * 0.5, ytop), _v(d, 0.0),
			Vector2(0, 0), Vector2(width / 3.0, 0), Vector2(width / 3.0, riser), Vector2(0, riser))
		# water: the fall down riser k (lip at ytop) and the tread it lands on, offset 3 cm clear of the stone
		var wa := a + d * 0.03
		var wb := b + d * 0.03
		var uv0 := float(k)
		water.quad(_v(wa - e * wc, ytop + 0.03), _v(wa + e * wc, ytop + 0.03), _v(wa + e * wc, yk + 0.03), _v(wa - e * wc, yk + 0.03), _v(d, 0.0),
			Vector2(0, uv0), Vector2(1, uv0), Vector2(1, uv0 + 0.35), Vector2(0, uv0 + 0.35))
		water.quad(_v(wa - e * wc, yk + 0.03), _v(wa + e * wc, yk + 0.03), _v(wb + e * wc, yk + 0.03), _v(wb - e * wc, yk + 0.03), Vector3.UP,
			Vector2(0, uv0 + 0.35), Vector2(1, uv0 + 0.35), Vector2(1, uv0 + 1.0), Vector2(0, uv0 + 1.0))
		# low cheek walls either side, following the flight
		for sgn: float in [-1.0, 1.0]:
			var pa := a + e * width * 0.5 * sgn
			var pb := b + e * width * 0.5 * sgn
			var ga := minf(_height(pa + e * sgn * 0.6), yk) - 0.5
			cheeks.quad(_v(pa, ga), _v(pb, ga), _v(pb, yk + 0.75), _v(pa, yk + 0.75), _v(e * sgn, 0.0),
				Vector2(s0 / 1.6, ga / 1.6), Vector2(s1 / 1.6, ga / 1.6), Vector2(s1 / 1.6, (yk + 0.75) / 1.6), Vector2(s0 / 1.6, (yk + 0.75) / 1.6))
			cheeks.quad(_v(pa, yk + 0.75), _v(pb, yk + 0.75), _v(pb - e * sgn * 0.35, yk + 0.75), _v(pa - e * sgn * 0.35, yk + 0.75), Vector3.UP)
	_emit(steps, "RiverPlace_stepped_flight", mats.concrete, true)
	_emit(cheeks, "RiverPlace_step_cheek_walls", mats.wallstone, true, true)
	_emit(water, "RiverPlace_cascade_sheet", mats.cascade, false, false, false)
	# --- fountain basin on the terrace + one small jet (cheap particles)
	_riverplace_fountain(center - d * 1.5, level)
	riverplace_report = {"terrace_center": center, "flight_top": top, "flight_bottom": bottom, "steps": n_steps,
		"riser_m": riser, "tread_m": tread, "level_y": level, "bottom_y": y_bot}
	print("RIVERPLACE_STEPS center=", center, " top=", top, " bottom=", bottom, " n=", n_steps, " riser=", snappedf(riser, 0.001), " level=", snappedf(level, 0.01))

func _riverplace_fountain(c: Vector2, level: float) -> void:
	var ring := MB.new()
	var floor_mb := MB.new()
	var r_out := 3.1
	var r_in := 2.6
	var n := 28
	for i in n:
		var a0 := TAU * float(i) / float(n)
		var a1 := TAU * float(i + 1) / float(n)
		var o0 := c + Vector2(cos(a0), sin(a0)) * r_out
		var o1 := c + Vector2(cos(a1), sin(a1)) * r_out
		var i0 := c + Vector2(cos(a0), sin(a0)) * r_in
		var i1 := c + Vector2(cos(a1), sin(a1)) * r_in
		ring.quad(_v(o0, level), _v(o1, level), _v(o1, level + 0.55), _v(o0, level + 0.55), _v(o0 - c, 0.0))
		ring.quad(_v(i0, level + 0.55), _v(i1, level + 0.55), _v(o1, level + 0.55), _v(o0, level + 0.55), Vector3.UP)
		ring.quad(_v(i0, level), _v(i1, level), _v(i1, level + 0.55), _v(i0, level + 0.55), _v(c - i0, 0.0))
		floor_mb.tri(_v(c, level + 0.32), _v(i0, level + 0.32), _v(i1, level + 0.32), Vector3.UP)
	_emit(ring, "RiverPlace_fountain_basin", mats.wallstone, true, true)
	_emit(floor_mb, "RiverPlace_fountain_water", mats.water, false, false, false)
	var jet := GPUParticles3D.new()
	jet.name = "RiverPlace_fountain_jet"
	jet.position = _v(c, level + 0.4)
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 8.0
	pm.initial_velocity_min = 3.2
	pm.initial_velocity_max = 4.0
	pm.gravity = Vector3(0, -9.8, 0)
	jet.amount = 24
	jet.lifetime = 1.0
	jet.process_material = pm
	var drop := SphereMesh.new()
	drop.radius = 0.04
	drop.height = 0.08
	drop.radial_segments = 5
	drop.rings = 2
	drop.material = mats.white
	jet.draw_pass_1 = drop
	jet.visibility_range_end = 120.0
	jet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(jet)

# ---- Wyche Pavilion: open brick arcade, timber trusses, walkable floor, colliders on piers only ----------------------
var pavilion_report := {}

func _wyche_pavilion(cfg: Dictionary) -> void:
	var c := Vector2(float(cfg.xz[0]), float(cfg.xz[1]))
	var ax2 := Vector2(float(cfg.axis[0]), float(cfg.axis[1])).normalized()
	var perp2 := Vector2(-ax2.y, ax2.x)
	var ax := Vector3(ax2.x, 0, ax2.y)
	var length: float = float(cfg.length_m)
	var width: float = float(cfg.width_m)
	var bays: int = int(cfg.bays)
	var bay := length / float(bays)
	# floor level = highest ground under the footprint, plinth below it, walkable ramps around it
	var y0 := -INF
	for i in 5:
		for j in 3:
			var q := c + ax2 * (-length * 0.5 + length * float(i) / 4.0) + perp2 * (-width * 0.5 + width * float(j) / 2.0)
			y0 = maxf(y0, _height(q))
	y0 += 0.08
	var floor_mb := MB.new()
	floor_mb.box(_v(c, y0 - 0.8), Vector3(length + 0.6, 1.6, width + 0.6), ax, 0.35)
	_emit(floor_mb, "Wyche_Pavilion_floor", mats.concrete, true)
	# ramps: fan of quads from the slab edge down to the ground, each sample as long as needed for <= 12% slope
	var ramps := MB.new()
	var ring := []
	var hl := length * 0.5 + 0.3
	var hwid := width * 0.5 + 0.3
	for i in 24:
		var t := float(i) / 24.0 * 4.0
		var edge := Vector2.ZERO
		var outn := Vector2.ZERO
		if t < 1.0:
			edge = Vector2(lerpf(-hl, hl, t), hwid); outn = Vector2(0, 1)
		elif t < 2.0:
			edge = Vector2(hl, lerpf(hwid, -hwid, t - 1.0)); outn = Vector2(1, 0)
		elif t < 3.0:
			edge = Vector2(lerpf(hl, -hl, t - 2.0), -hwid); outn = Vector2(0, -1)
		else:
			edge = Vector2(-hl, lerpf(-hwid, hwid, t - 3.0)); outn = Vector2(-1, 0)
		ring.append([c + ax2 * edge.x + perp2 * edge.y, ax2 * outn.x + perp2 * outn.y])
	var outers := []
	for r in ring:
		var q0: Vector2 = r[0]
		var nn: Vector2 = r[1]
		var gout := _height(q0 + nn * 2.0)
		var diff := y0 - gout
		var w := clampf(absf(diff) / 0.12, 1.5, 9.0)
		var outer: Vector2 = q0 + nn * w
		outers.append([outer, _height(outer) + 0.02])
	for i in ring.size():
		var j := (i + 1) % ring.size()
		var a0: Vector2 = ring[i][0]
		var a1: Vector2 = ring[j][0]
		var b0: Vector2 = outers[i][0]
		var b1: Vector2 = outers[j][0]
		ramps.quad(_v(a0, y0), _v(a1, y0), _v(b1, outers[j][1]), _v(b0, outers[i][1]), Vector3.UP,
			a0 / 3.0, a1 / 3.0, b1 / 3.0, b0 / 3.0)
	_emit(ramps, "Wyche_Pavilion_ramps", mats.walk, true)
	# brick piers + arches on both long sides, open ends
	var brick := MB.new()
	var wood := MB.new()
	var roofm := MB.new()
	var pier_h := 4.4
	var spring := 2.85
	var pier_w := 0.95
	for row: float in [-1.0, 1.0]:
		var z := row * (width * 0.5 - 0.5)
		for i in bays + 1:
			var x := -length * 0.5 + float(i) * bay
			var pos := c + ax2 * x + perp2 * z
			brick.box(_v(pos, y0 + pier_h * 0.5), Vector3(pier_w, pier_h, pier_w), ax, 1.0)
		# arch spandrels between piers
		for i in bays:
			var xc := -length * 0.5 + (float(i) + 0.5) * bay
			var r := (bay - pier_w) * 0.5
			var segs := 10
			for s in segs:
				var t0 := PI * float(s) / float(segs)
				var t1 := PI * float(s + 1) / float(segs)
				var x0 := xc - r * cos(t0)
				var x1 := xc - r * cos(t1)
				var ya := y0 + spring + sin(t0) * r * 0.85
				var yb := y0 + spring + sin(t1) * r * 0.85
				for zz: float in [-0.3, 0.3]:
					var p0 := c + ax2 * x0 + perp2 * (z + zz)
					var p1 := c + ax2 * x1 + perp2 * (z + zz)
					var outn := Vector3(perp2.x, 0, perp2.y) * (1.0 if zz > 0 else -1.0)
					brick.quad(_v(p0, ya), _v(p1, yb), _v(p1, y0 + pier_h), _v(p0, y0 + pier_h), outn)
				# soffit
				var q0 := c + ax2 * x0 + perp2 * z
				var q1 := c + ax2 * x1 + perp2 * z
				brick.quad(_v(q0 + perp2 * -0.3, ya), _v(q1 + perp2 * -0.3, yb), _v(q1 + perp2 * 0.3, yb), _v(q0 + perp2 * 0.3, ya), Vector3.DOWN)
		# cap course above the arches (below spring the bays stay open: piers only)
		brick.box(_v(c + perp2 * z, y0 + pier_h + 0.12), Vector3(length + pier_w, 0.24, 1.0), ax, 1.0)
	# timber: king-post trusses over every pier pair, tie beams, purlins; pitched roof planes on top
	var ridge := y0 + pier_h + 2.1
	var eave := y0 + pier_h + 0.24
	var half := width * 0.5 + 0.55
	for i in bays + 1:
		var x := -length * 0.5 + float(i) * bay
		var m := c + ax2 * x
		var pl := _v(m - perp2 * half, eave)
		var pr := _v(m + perp2 * half, eave)
		var pt := _v(m, ridge)
		wood.beam(pl, pr, 0.22, 0.3)                      # tie beam
		wood.beam(pl + Vector3(0, 0.1, 0), pt, 0.2, 0.26) # rafters
		wood.beam(pr + Vector3(0, 0.1, 0), pt, 0.2, 0.26)
		wood.beam(_v(m, eave), pt, 0.2, 0.2)              # king post
		wood.beam(_v(m - perp2 * half * 0.5, eave), _v(m, ridge - 0.9), 0.14, 0.14)  # struts
		wood.beam(_v(m + perp2 * half * 0.5, eave), _v(m, ridge - 0.9), 0.14, 0.14)
	for f: float in [-0.75, -0.4, 0.0, 0.4, 0.75]:  # purlins + ridge
		var yy := lerpf(eave + 0.15, ridge, 1.0 - absf(f))
		wood.beam(_v(c + ax2 * (-length * 0.5 - 0.6) + perp2 * half * f, yy), _v(c + ax2 * (length * 0.5 + 0.6) + perp2 * half * f, yy), 0.16, 0.18)
	var e0 := c - ax2 * (length * 0.5 + 0.6)
	var e1 := c + ax2 * (length * 0.5 + 0.6)
	for side: float in [-1.0, 1.0]:
		var eaveL0 := _v(e0 + perp2 * half * side, eave + 0.22)
		var eaveL1 := _v(e1 + perp2 * half * side, eave + 0.22)
		var rid0 := _v(e0, ridge + 0.2)
		var rid1 := _v(e1, ridge + 0.2)
		roofm.quad(eaveL0, eaveL1, rid1, rid0, _v(perp2 * side, 1.0))
		roofm.quad(eaveL0, eaveL1, rid1, rid0, _v(-perp2 * side, -1.0))
	_emit(brick, "Wyche_Pavilion_brick_arcade", mats.brick, true)
	_emit(wood, "Wyche_Pavilion_timber_trusses", mats.timber, false)
	_emit(roofm, "Wyche_Pavilion_roof", mats.roof, false)
	pavilion_report = {"floor_y": y0, "center": c, "axis": ax2, "length": length, "width": width}
	print("WYCHE_PAVILION floor_y=", snappedf(y0, 0.01), " at ", c)

# ---- River St bridge substructure (beams, piers, abutments) under the City's deck -------------------------------------
var river_st_report := {}

func _crosses_trail(trail_dense: Array, q: Vector2, dir: Vector2, perp: Vector2, hwd: float, slack: float) -> bool:
	for tp: Vector2 in trail_dense:
		var rel := tp - q
		if absf(rel.dot(dir)) < slack and absf(rel.dot(perp)) < hwd:
			return true
	return false

func _river_st_bridge(cfg: Dictionary) -> void:
	var pts: Array = cfg.pts
	if pts.size() < 2:
		return
	var A := Vector2(float(pts[0][0]), float(pts[0][1]))
	var B := Vector2(float(pts[pts.size() - 1][0]), float(pts[pts.size() - 1][1]))
	var L := A.distance_to(B)
	var dir := (B - A) / L
	var perp := Vector2(-dir.y, dir.x)
	var hwd: float = float(cfg.half_width_m)
	# The City draws this OSM bridge way as a deck 4.5 m above the terrain at mid-span (ramping over 25 m from each
	# end): surface_y + Y.roads + 4.5 * clamp(min(u, L - u) / 25). Follow exactly that profile so the substructure
	# sits under the City's deck whatever the build order.
	var ramp_m: float = float(cfg.get("ramp_m", 25.0))
	var samples := int(ceil(L / 3.0))
	var deck_top := PackedFloat32Array()
	var ok := true
	for i in samples + 1:
		var q := A.lerp(B, float(i) / float(samples))
		var u := L * float(i) / float(samples)
		var dt := NAN
		if terrain.has_method("bridge_deck_top"):
			dt = terrain.bridge_deck_top(q)  # the authored deck the city path code baked (ribbon top)
		if is_nan(dt):
			dt = _height(q) + 0.025 + 4.5 * clampf(minf(u, L - u) / ramp_m, 0.0, 1.0)
			ok = false
		deck_top.append(dt)
	# trail clearance points (SRT lines through the span) so piers never stand in the trail
	var trail_pts := []
	var trail_dense := []  # the same lines at ~1 m: girders thin to a shallow web and cross beams stop over the trail
	for line in cfg.get("trail_lines", []):
		for q in line:
			trail_pts.append(Vector2(float(q[0]), float(q[1])))
		for li in line.size() - 1:
			var la := Vector2(float(line[li][0]), float(line[li][1]))
			var lb := Vector2(float(line[li + 1][0]), float(line[li + 1][1]))
			var kk := maxi(1, int(la.distance_to(lb)))
			for m in kk:
				trail_dense.append(la.lerp(lb, float(m) / float(kk)))
	var mb := MB.new()
	var cols := MB.new()
	var girder_depth := 0.8
	var girder_thin := 0.12  # depth over the trail: headroom toward 3 m (the deck slab alone is 0.37 m)
	var deck_thick := 0.37
	var bottom := PackedFloat32Array()
	for y in deck_top:
		bottom.append(y - deck_thick - girder_depth)
	for lat: float in [-12.0, -6.0, 0.0, 6.0, 12.0]:
		if absf(lat) > hwd - 1.0:
			continue
		for i in samples:
			var q0 := A.lerp(B, float(i) / float(samples)) + perp * lat
			var q1 := A.lerp(B, float(i + 1) / float(samples)) + perp * lat
			var mq := (q0 + q1) * 0.5
			var gd := girder_depth
			for tp in trail_dense:
				if tp.distance_to(mq) < 4.0:
					gd = girder_thin
					break
			mb.beam(_v(q0, deck_top[i] - deck_thick - gd * 0.5), _v(q1, deck_top[i + 1] - deck_thick - gd * 0.5), 0.55, gd)
	# diaphragms across the girders every ~9 m
	for i in range(0, samples + 1, 3):
		var q := A.lerp(B, float(i) / float(samples))
		if _crosses_trail(trail_dense, q, dir, perp, hwd, 2.5):
			continue
		mb.beam(_v(q - perp * (hwd - 1.5), deck_top[i] - deck_thick - girder_depth * 0.35), _v(q + perp * (hwd - 1.5), deck_top[i] - deck_thick - girder_depth * 0.35), 0.3, 0.4)
	# bents at 1/3 and 2/3, abutments at both ends
	for frac: float in [0.33, 0.67]:
		var i := int(round(frac * samples))
		var q := A.lerp(B, float(i) / float(samples))
		for lat: float in [-10.0, 10.0]:
			var pos: Vector2 = q + perp * lat
			var blocked := false
			for tp in trail_pts:
				if tp.distance_to(pos) < 3.4:
					blocked = true
					break
			var ground := _height(pos)
			if blocked or bottom[i] - ground < 0.6:
				continue
			cols.box(_v(pos, (bottom[i] + ground - 0.5) * 0.5), Vector3(1.0, bottom[i] - ground + 0.5, 1.0), Vector3(dir.x, 0, dir.y), 1.0)
		if _crosses_trail(trail_dense, q, dir, perp, hwd, 3.0):
			continue  # the bent's cap beam would hang across the trail: it steps aside (the girders carry the deck)
		var cap_a := _v(q - perp * 11.5, bottom[i] - 0.15)
		var cap_b := _v(q + perp * 11.5, bottom[i] - 0.15)
		mb.beam(cap_a, cap_b, 1.2, 0.5)
	for end in [0, 1]:
		var i := 0 if end == 0 else samples
		var q := A if end == 0 else B
		var ground := minf(_height(q - perp * (hwd - 1.0)), _height(q + perp * (hwd - 1.0)))
		var h := bottom[i] + girder_depth - ground + 0.6
		if h > 0.5:
			cols.box(_v(q - dir * (0.9 if end == 0 else -0.9), ground - 0.6 + h * 0.5), Vector3(1.4, h, hwd * 2.0 - 1.0), Vector3(dir.x, 0, dir.y), 0.5)
	_emit(mb, "River_St_bridge_girders", mats.stone, false)
	_emit(cols, "River_St_bridge_piers_abutments", mats.wallstone, true, true)
	# clearance under the deck along every trail point beneath it
	var min_head := INF
	var at := Vector2.ZERO
	for tp in trail_pts:
		var rel: Vector2 = tp - A
		var u := rel.dot(dir)
		var lat := rel.dot(perp)
		if u < 0.0 or u > L or absf(lat) > hwd:
			continue
		var idx := clampi(int(round(u / L * float(samples))), 0, samples)
		var head := deck_top[idx] - deck_thick - girder_thin - (_height(tp) + 0.2)
		if head < min_head:
			min_head = head
			at = tp
	river_st_report = {"city_deck_found": ok, "min_headroom_m": min_head, "at": at, "span_m": L}
	print("RIVER_ST_BRIDGE city_deck=", ok, " span=", snappedf(L, 0.1), " min_headroom=", snappedf(min_head, 0.01), " at=", at)

# ---- S Main St over the SRT at RiverPlace (Bennett: the trail goes under the bridge, not across at grade) -------------
# terrain.gd cuts a slot through the street's dam along the trail; here: a solid deck slab at street level over it (cars, the
# rider on S Main drive over it), abutment walls either side, the trail ribbon passing below (surface_y(p, true)).
var s_main_underpass_report := {}
const UNDER_HALF_LEN := 13.0   # m along the trail either side of the crossing (kerb to kerb + walks)
const UNDER_SLAB_HALF := 8.0   # m across the trail (the slot is 7 m; the slab reaches into the solid dam on both sides)
const UNDER_WALL_HALF := 3.6   # m: abutment walls' distance from the trail centre line
const UNDER_SLAB_THICK := 0.8

# The point `lat` m to the left of a polyline at arc length s (clamped to its ends).
func _ul(line: PackedVector2Array, cum: PackedFloat32Array, sa: float, lat: float) -> Vector2:
	sa = clampf(sa, 0.0, cum[-1] - 0.001)
	var i := 0
	while i < line.size() - 2 and cum[i + 1] < sa:
		i += 1
	var d := (line[i + 1] - line[i]).normalized()
	return line[i] + d * (sa - cum[i]) + d.orthogonal() * lat

func _s_main_underpass() -> void:
	if not terrain.has_method("bridge_deck_top"):
		return  # check stubs: only the real world builder knows the street level and the under-deck trail bed
	var doc = JSON.parse_string(FileAccess.get_file_as_string("res://data/path_grade.json"))
	var u: Dictionary = doc.get("underpasses", {}).get("main_st_srt", {}) if doc is Dictionary else {}
	if u.is_empty():
		return
	var c := Vector2(float(u.crossing[0]), float(u.crossing[1]))
	var poly: Array = u.trail_polyline
	var k := 0
	var best := INF
	for i in poly.size() - 1:
		var m := (Vector2(float(poly[i][0]), float(poly[i][1])) + Vector2(float(poly[i + 1][0]), float(poly[i + 1][1]))) * 0.5
		if m.distance_to(c) < best:
			best = m.distance_to(c)
			k = i
	var line := PackedVector2Array()
	var cum := PackedFloat32Array()
	for q in poly:
		line.append(Vector2(float(q[0]), float(q[1])))
		cum.append(0.0 if cum.is_empty() else cum[-1] + line[-1].distance_to(line[-2]))
	var t := (line[k + 1] - line[k]).normalized()
	var sc: float = cum[k] + (c - line[k]).dot(t)  # arc length of the crossing along the polyline
	var step := 1.0
	var ns := int(ceil(UNDER_HALF_LEN * 2.0 / step))
	var slab := MB.new()
	var walls := MB.new()
	var lat_n := 4
	var min_head := INF
	for i in ns:
		var s0 := -UNDER_HALF_LEN + float(i) * step
		var s1 := s0 + step
		var n := _ul(line, cum, sc + (s0 + s1) * 0.5, 1.0) - _ul(line, cum, sc + (s0 + s1) * 0.5, 0.0)
		for j in lat_n:
			var l0 := -UNDER_SLAB_HALF + UNDER_SLAB_HALF * 2.0 * float(j) / float(lat_n)
			var l1 := -UNDER_SLAB_HALF + UNDER_SLAB_HALF * 2.0 * float(j + 1) / float(lat_n)
			var p00 := _ul(line, cum, sc + s0, l0)
			var p10 := _ul(line, cum, sc + s1, l0)
			var p11 := _ul(line, cum, sc + s1, l1)
			var p01 := _ul(line, cum, sc + s0, l1)
			var y00: float = terrain.surface_y(p00)
			var y10: float = terrain.surface_y(p10)
			var y11: float = terrain.surface_y(p11)
			var y01: float = terrain.surface_y(p01)
			slab.quad(_v(p00, y00), _v(p10, y10), _v(p11, y11), _v(p01, y01), Vector3.UP)
			slab.quad(_v(p00, y00 - UNDER_SLAB_THICK), _v(p10, y10 - UNDER_SLAB_THICK), _v(p11, y11 - UNDER_SLAB_THICK), _v(p01, y01 - UNDER_SLAB_THICK), Vector3.DOWN)
		# slab faces at the ends of the run (the street continues over solid dam beyond, so these are only seen edge-on)
		# abutment walls either side of the slot, from below the trail bed to the slab's underside
		for side: float in [-1.0, 1.0]:
			var q0 := _ul(line, cum, sc + s0, UNDER_WALL_HALF * side)
			var q1 := _ul(line, cum, sc + s1, UNDER_WALL_HALF * side)
			var top0: float = terrain.surface_y(q0) - UNDER_SLAB_THICK
			var top1: float = terrain.surface_y(q1) - UNDER_SLAB_THICK
			var bot0: float = terrain.surface_y(q0, true) - 0.5
			var bot1: float = terrain.surface_y(q1, true) - 0.5
			var inward := _v(-n * side, 0.0)
			walls.quad(_v(q0, bot0), _v(q1, bot1), _v(q1, top1), _v(q0, top0), inward,
				Vector2(s0 / 1.6, bot0 / 1.6), Vector2(s1 / 1.6, bot1 / 1.6), Vector2(s1 / 1.6, top1 / 1.6), Vector2(s0 / 1.6, top0 / 1.6))
			walls.quad(_v(q0, top0), _v(q1, top1), _v(q1 - n * side * 0.6, top1), _v(q0 - n * side * 0.6, top0), Vector3.DOWN)
		var mid := _ul(line, cum, sc + (s0 + s1) * 0.5, 0.0)
		var head: float = terrain.surface_y(mid) - UNDER_SLAB_THICK - (terrain.surface_y(mid, true) + 0.2)
		min_head = minf(min_head, head)
	for side: float in [-1.0, 1.0]:  # slab end faces
		for end_s: float in [-UNDER_HALF_LEN, UNDER_HALF_LEN]:
			var a := _ul(line, cum, sc + end_s, -UNDER_SLAB_HALF)
			var b := _ul(line, cum, sc + end_s, UNDER_SLAB_HALF)
			slab.quad(_v(a, terrain.surface_y(a) - UNDER_SLAB_THICK), _v(b, terrain.surface_y(b) - UNDER_SLAB_THICK), _v(b, terrain.surface_y(b)), _v(a, terrain.surface_y(a)), _v(t * signf(end_s), 0.0))
		break
	_emit(slab, "S_Main_underpass_deck", mats.concrete, true, true)
	_emit(walls, "S_Main_underpass_abutments", mats.wallstone, true, true)
	s_main_underpass_report = {"crossing": c, "axis": t, "min_headroom_m": min_head}
	print("S_MAIN_UNDERPASS at ", c, " min_headroom=", snappedf(min_head, 0.01))

# ---- Grand Bohemian: solid stone podium instead of stilts ---------------------------------------------------------------
func _bohemian_podium(footprint: Array, floor_y: float) -> void:
	if footprint.size() < 3:
		return
	var poly := PackedVector2Array()
	for q in footprint:
		var v := Vector2(float(q[0]), float(q[1]))
		if poly.is_empty() or v.distance_to(poly[poly.size() - 1]) > 0.05:
			poly.append(v)
	if poly.size() > 3 and poly[0].distance_to(poly[poly.size() - 1]) < 0.05:
		poly.remove_at(poly.size() - 1)
	var area := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		area += a.x * b.y - b.x * a.y
	var ccw := area > 0.0  # in x/z with z "down" this is clockwise on screen; only used to orient the outward normal
	var top := MB.new()
	var idx := Geometry2D.triangulate_polygon(poly)
	for t in range(0, idx.size() - 2, 3):
		var a := poly[idx[t]]
		var b := poly[idx[t + 1]]
		var c := poly[idx[t + 2]]
		top.tri(_v(a, floor_y), _v(b, floor_y), _v(c, floor_y), Vector3.UP, a / 3.0, b / 3.0, c / 3.0)
	var walls := MB.new()
	var glass := MB.new()
	var arc := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var edge_len := a.distance_to(b)
		if edge_len < 0.05:
			continue
		var dirv := (b - a) / edge_len
		var out := Vector2(dirv.y, -dirv.x) if ccw else Vector2(-dirv.y, dirv.x)
		var pieces := maxi(1, int(ceil(edge_len / 2.0)))
		for s in pieces:
			var t0 := float(s) / float(pieces)
			var t1 := float(s + 1) / float(pieces)
			var p0 := a.lerp(b, t0)
			var p1 := a.lerp(b, t1)
			var g0 := minf(_height(p0), _height(p0 + out * 1.5)) - 0.7
			var g1 := minf(_height(p1), _height(p1 + out * 1.5)) - 0.7
			var wall_h := floor_y - minf(g0, g1)
			var u0 := arc + edge_len * t0
			var u1 := arc + edge_len * t1
			if wall_h > 3.6:
				# stepped: upper wall to mid height, a 1.3 m ledge, then a lower battered skin down to the bank
				var mid0 := (floor_y + g0) * 0.5
				var mid1 := (floor_y + g1) * 0.5
				var q0 := p0 + out * 1.3
				var q1 := p1 + out * 1.3
				walls.quad(_v(p0, mid0), _v(p1, mid1), _v(p1, floor_y), _v(p0, floor_y), _v(out, 0.0),
					Vector2(u0 / 1.6, mid0 / 1.6), Vector2(u1 / 1.6, mid1 / 1.6), Vector2(u1 / 1.6, floor_y / 1.6), Vector2(u0 / 1.6, floor_y / 1.6))
				walls.quad(_v(p0, mid0), _v(p1, mid1), _v(q1, mid1), _v(q0, mid0), Vector3.UP)
				walls.quad(_v(q0, g0), _v(q1, g1), _v(q1, mid1), _v(q0, mid0), _v(out, 0.0),
					Vector2(u0 / 1.6, g0 / 1.6), Vector2(u1 / 1.6, g1 / 1.6), Vector2(u1 / 1.6, mid1 / 1.6), Vector2(u0 / 1.6, mid0 / 1.6))
				if s % 3 == 1:  # small lower-level windows / doors on the lower skin
					var pm := (q0 + q1) * 0.5
					var wy := mid0 + (mid0 - g0) * 0.0 - 0.9
					var half_w := 0.55
					var wa := pm - dirv * half_w + out * 0.03
					var wb := pm + dirv * half_w + out * 0.03
					glass.quad(_v(wa, wy - 0.8), _v(wb, wy - 0.8), _v(wb, wy + 0.8), _v(wa, wy + 0.8), _v(out, 0.0))
			else:
				walls.quad(_v(p0, g0), _v(p1, g1), _v(p1, floor_y), _v(p0, floor_y), _v(out, 0.0),
					Vector2(u0 / 1.6, g0 / 1.6), Vector2(u1 / 1.6, g1 / 1.6), Vector2(u1 / 1.6, floor_y / 1.6), Vector2(u0 / 1.6, floor_y / 1.6))
				if wall_h > 2.4 and s % 3 == 1:
					var pm2 := (p0 + p1) * 0.5
					var wa2 := pm2 - dirv * 0.55 + out * 0.03
					var wb2 := pm2 + dirv * 0.55 + out * 0.03
					var wy2 := floor_y - 1.3
					glass.quad(_v(wa2, wy2 - 0.7), _v(wb2, wy2 - 0.7), _v(wb2, wy2 + 0.7), _v(wa2, wy2 + 0.7), _v(out, 0.0))
		arc += edge_len
	_emit(top, "Grand_Bohemian_podium_floor", mats.stone, true)
	_emit(walls, "Grand_Bohemian_podium_walls", mats.wallstone, true, true)
	_emit(glass, "Grand_Bohemian_podium_windows", mats.glass, false, false, false)
