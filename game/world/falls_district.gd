# Authored Falls Park district around the separately streamed Falls core GLB.
# Coordinates are game world x/z metres; the city.Trails paths are exported in
# data/falls_district.json. All placed walking mesh vertices have matching
# trimesh collision. The falls, their banks and the terrace at the west end of
# the Liberty Bridge are the falls model's own (assets-src/landmarks/falls_2026.py).
extends Node3D
class_name FallsDistrict
const SURVIVORS = preload("res://world/survivors_park.gd")
const ONE = preload("res://world/one_city_plaza.gd")
const REEDY_STAGE = preload("res://world/reedy_stage.gd")
const Canopy = preload("res://world/canopy.gd")  # b40 HERO: the garden beds' shrubs use the canopy twin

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
	if terrain.has_method("trail_index"):
		terrain.trail_index()  # b39: empty after a launch-cache boot (BC_SKIP): the walk openings onto the SRT need it

func _ready() -> void:
	if terrain == null:
		push_error("FallsDistrict.configure must supply the terrain")
		return
	plan = JSON.parse_string(FileAccess.get_file_as_string(PLAN))
	if plan == null:
		push_error("Falls district plan missing")
		return
	_make_materials()
	_build_benches()
	_build_bridge_landings()
	for feature in plan.features:
		_build_feature(feature)
	_build_riverplace()
	_build_planting()
	_build_b7_landmarks()
	_build_main_bridge_stairs()
	_build_downtown_lights()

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
	mats.parapet = _mat(Color("c9c7bf"), 0.96)  # b37: the S Main arch parapet: plain concrete
	mats.flower = _mat(Color.WHITE, 1.0)
	mats.flower.vertex_color_use_as_albedo = true
	mats.flower.vertex_color_is_srgb = true
	mats.flower.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats.shrub = _mat(Color("506842"), 1.0)
	mats.water = _mat(Color("70a8aa"), 0.35)
	mats.concrete = _tex_mat("res://assets/v3/concrete_riverplace.png", Color(1, 1, 1), 0.96, false)
	mats.wallstone = _tex_mat("res://assets/v3/falls_stone_course.png", Color(1, 1, 1), 0.98, true)
	mats.cascade = ShaderMaterial.new()
	mats.cascade.shader = load("res://world/falls_cascade.gdshader")
	mats.cascade.render_priority = 2
	mats.timber = _mat(Color("5a4630"), 0.95)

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

var _tg: GDScript = null  # terrain.gd (by the builder's instance: a preload here compiled terrain.gd before the autoloads under -s)
func _terrain_gd() -> GDScript:
	if _tg == null and terrain.get("terrain") != null: _tg = terrain.terrain.get_script()
	return _tg
func _height(p: Vector2) -> float:
	# b36: under S Main St's arch the park's paths and planting stand on the valley floor, not on the deck above them
	if terrain.has_method("bridge_deck_top") and _terrain_gd() and _terrain_gd().s_main_in_arch(p):
		return terrain.surface_y(p, true)
	if terrain.has_method("surface_y"):
		return terrain.surface_y(p)
	return terrain.height(p.x, p.y)

# ---- Falls Park tiers (build 3) ----------------------------------------------------------------------------------------
# Bennett: the Falls Park trail must be light-grey concrete and FLAT beside the wall incline, and the Liberty Bridge must land
# on real walking paths. Design (data/falls_district.json "tiers", tools/build_falls_district.py, then
# tools/falls_paths_2026.py) is in the falls' own frame; assets-src/landmarks/falls_2026.py shapes the ground to it. Here: the
# SRT as a level-across concrete slab with retaining walls (west of it the bank is cut, east of it the river drop is filled),
# the west stairs from the SRT up to the west shelf, and the paths at both ends of the Liberty Bridge, flush with its deck
# (world/liberty.gd). Every tread, riser, slab and wall is collidable; risers are <= 0.165 m.
const TIER_UV := 0.25        # concrete joints every 4 m
# b47 (Bennett: "brick in Falls Park at the fork that goes near Passerelle"): the SRT on the west bank from the S Main
# bridge's south face past Larkin's / the game's Passerelle spot to the fork at the Liberty Bridge's west landing is red
# herringbone brick (Bennett's photo PXL_20230627_204315556, SC RFA z20 aerial: build/b47/falls_trail_refs). Slab quads
# whose middle is within SRT_BRICK_HW of this line (world.json trail 28) go to falls_tier_concrete_brick (falls_brick.gdshader);
# trail.gdshader paints the ribbon under it the same way.
const SRT_BRICK := [Vector2(-18.7, -7.4), Vector2(-16.0, -3.8), Vector2(-12.6, 5.5), Vector2(-7.8, 12.1), Vector2(-4.3, 19.4),
	Vector2(-4.1, 27.6), Vector2(-4.7, 31.7), Vector2(-7.0, 39.6), Vector2(-10.7, 46.9), Vector2(-13.2, 50.3), Vector2(-20.9, 58.4), Vector2(-24.0, 64.5)]
const SRT_BRICK_HW := 4.5
var _tier_brick: MB = null  # set only while _tier_srt builds the SRT slab
static func srt_brick_at(p: Vector2) -> bool:
	if p.x < -30.0 or p.x > 2.0 or p.y < -13.0 or p.y > 70.0:
		return false
	for i in SRT_BRICK.size() - 1:
		if Geometry2D.get_closest_point_to_segment(p, SRT_BRICK[i], SRT_BRICK[i + 1]).distance_to(p) < SRT_BRICK_HW:
			return true
	return false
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
	_rail_col = MB.new()
	_rail_pending = []
	var stairs_top := {}
	var brick := MB.new()
	_tier_brick = brick
	_tier_srt(T.srt, walk, walls, rails)
	_tier_brick = null
	for st: Dictionary in T.stairs:
		_tier_stairs(st, walk, walls, rails)
		stairs_top[st.id] = tier_segs.back()
	var shelf := PackedVector3Array()
	var landing := {}
	for p: Dictionary in T.paths:
		if p.id == "falls_west_deck_landing":
			landing = p
		else:
			_tier_path(p, stairs_top, walk, walls, rails, shelf)
	if not landing.is_empty():
		_west_landing(landing, shelf, walk, walls)
	_emit(walk, "falls_tier_concrete", mats.concrete, true, false)
	var brick_mat := ShaderMaterial.new()
	brick_mat.shader = load("res://world/falls_brick.gdshader")
	_emit(brick, "falls_tier_concrete_brick", brick_mat, true, false)
	_emit(walls, "falls_tier_walls", mats.wallstone, true, true)
	_emit(rails, "falls_tier_rails", mats.rail, false, false)
	# a rail stops riders unless another walk / a trail joins the slab right there (then it stays a visual rail)
	var skipped := 0
	for r in _rail_pending:
		var rq: Vector2 = r[0]
		var rp: Vector2 = r[1]
		var probe: Vector2 = (rq + rp) * 0.5 + (r[3] as Vector2) * 0.6
		var joined := false
		for seg in tier_segs:
			if Geometry2D.get_closest_point_to_segment(probe, seg[0], seg[1]).distance_to(probe) < float(seg[4]) + 0.3:
				joined = true; break
		if not joined and terrain.get("_trail_segs") != null:
			for segment in terrain._trail_segs.get(terrain._cell(probe), []):
				if Geometry2D.get_closest_point_to_segment(probe, segment[0], segment[1]).distance_to(probe) < 1.2:
					joined = true; break
		if joined:
			skipped += 1
			continue
		var rd := rp - rq
		if rd.length() > 0.05:
			_rail_col.box(_v((rq + rp) * 0.5, float(r[2]) + 0.6), Vector3(rd.length() + 0.1, 1.2, 0.3), _v(rd.normalized(), 0.0))
	tier_report["rail_open_at_joins"] = skipped
	var rc := _rail_col.commit()
	if rc:
		var rb := StaticBody3D.new()
		rb.name = "falls_tier_rail_collision"
		var rcs := CollisionShape3D.new()
		rcs.shape = rc.create_trimesh_shape()
		rb.add_child(rcs)
		add_child(rb)
		collision_count += 1
		tier_report["rail_collision_tris"] = _rail_col.count
	if terrain.has_method("falls_bench_register"):
		terrain.falls_bench_register(bench_segs)
	print("FALLS_TIERS srt_core_pts=", (T.srt.core_pts as Array).size(), " segs=", tier_segs.size(), " report=", tier_report)

# One strip of level-across surface with edge walls. P/N: centre line + unit left normals (xz); ys: surface y per sample.
func _tier_strip(P: PackedVector2Array, N: PackedVector2Array, ys: PackedFloat32Array, hw: float, walk: MB, walls: MB, rails: MB,
		parapet := 0.0, uphill_cap := 3.8, stairs := false, passage := Vector2.ZERO) -> void:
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
			var dst := _tier_brick if _tier_brick != null and srt_brick_at((a + b) * 0.5) else walk
			dst.quad(la, ra, rb, lb, Vector3.UP, Vector2(la.x, la.z) * TIER_UV, Vector2(ra.x, ra.z) * TIER_UV, Vector2(rb.x, rb.z) * TIER_UV, Vector2(lb.x, lb.z) * TIER_UV)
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
			if k < passage.x:  # lintel above the path, with the cheek and handrail intact above
				bot = [passage.y, passage.y]
			var mid := (e0+e1)*.5
			var crosses_trail := false
			if terrain.get("_trail_segs") != null:
				for segment in terrain._trail_segs.get(terrain._cell(mid), []):
					if Geometry2D.segment_intersects_segment(e0,e1,segment[0],segment[1]) != null or Geometry2D.get_closest_point_to_segment(mid,segment[0],segment[1]).distance_to(mid)<1.0:
						crosses_trail = true
						break
			if crosses_trail: continue  # pedestrian joins need openings through retaining walls
			if cope and not stairs and _bank_ramp_at(mid):
				# b33 follow-up: the guidance's Falls Park link (S Main St down the west bank) steps onto the SRT here; the
				# wall + coping stood 0.4-0.55 m over the slab, more than the 0.35 m climb. A concrete ramp from the slab
				# edge up to the bank 2.5 m out (about 15 %) replaces both, so a walker or a bike goes either way.
				var r0 := e0 + N[k] * s * BANK_RAMP_RUN
				var r1 := e1 + N[k + 1] * s * BANK_RAMP_RUN
				var ry0 := maxf(_height(r0) + 0.03, ys[k])
				var ry1 := maxf(_height(r1) + 0.03, ys[k + 1])
				walk.quad(_v(e0, ys[k]), _v(e1, ys[k + 1]), _v(r1, ry1), _v(r0, ry0), Vector3.UP,
					e0 * TIER_UV, e1 * TIER_UV, r1 * TIER_UV, r0 * TIER_UV)
				tier_report["bank_ramp"] = tier_report.get("bank_ramp", 0) + 1
				continue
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
				var fill: bool = ys[k] - gin[k * 2 + si] > 0.75 and gfar[k * 2 + si] < ys[k] + 0.2  # b36: rails from a 0.75 m drop (was 1.1: open 1-1.6 m edges let riders fall into the basin)
				if not fill:
					prev = -1
					continue
				var rp := P[k] + N[k] * (hw - 0.12) * s
				rails.box(_v(rp, ys[k] + 0.5), Vector3(0.07, 1.0, 0.07))
				if prev >= 0:
					var rq := P[prev] + N[prev] * (hw - 0.12) * s
					rails.beam(_v(rq, ys[prev] + 0.95), _v(rp, ys[k] + 0.95), 0.05, 0.06)
					# b36: the rail stops riders now (it was visual only: a fast bike went through it and dropped 1.6-2.6 m
					# into the falls basin, with the guidance pointing back up the wall)
					_rail_pending.append([rq, rp, (ys[prev] + ys[k]) * 0.5, N[k] * s])
					rails.beam(_v(rq, ys[prev] + 0.5), _v(rp, ys[k] + 0.5), 0.04, 0.04)
				prev = k

# Where a walk comes down the bank onto the SRT slab (world xz, half width along the slab edge): a ramp instead of the
# retaining wall. Keep the original opening and include the turn at (-15, 48.2) in build_story_routes.py FALLS_PARK.
const BANK_RAMPS := [[Vector2(-13.0, 45.9), 2.0], [Vector2(-15.0, 48.2), 2.0]]
const BANK_RAMP_RUN := 2.5
var _rail_col: MB  # b36: invisible boxes along the tier guard rails
var _rail_pending := []  # [from, to, y, outward] per rail bay, filtered once every walk is registered
func _bank_ramp_at(p: Vector2) -> bool:
	for r in BANK_RAMPS:
		if p.distance_to(r[0]) < r[1]:
			return true
	return false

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

func _tier_register(P: PackedVector2Array, ys_ground: PackedFloat32Array, hw: float, core: bool, treads := false, normals := PackedVector2Array(), overhead := 0) -> void:
	for k in P.size() - 1:
		# Each riser is at the start of its tread. A linear ramp puts feet up to a step below the mesh.
		var seg := [P[k], P[k + 1], ys_ground[k + 1 if treads else k], ys_ground[k + 1], hw, core]
		if not normals.is_empty():
			var a := normals[k] * hw
			var b := normals[k + 1] * hw
			seg.append_array([PackedVector2Array([P[k] - a, P[k] + a, P[k + 1] + b, P[k + 1] - b]), 0, true])
			if k < overhead: seg.append(true)  # e[9]: another path passes below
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
		if side == "south_out_world":
			# The spur meets the slab on a bias. Grade the last six metres
			# down to its finished level, keeping the first part of the bend
			# and its river rail. The asphalt still drapes over the bed.
			var bed: float = _height(PO[-1]) - terrain.Y.trail
			var start := maxi(0, n - 8)
			for k in range(start + 1, n):
				h[k] = lerpf(h[start], bed, minf(float(k - start) / 4.0, 1.0))
		var yo := h.duplicate()
		for k in n:
			yo[k] += lift
		_tier_strip(PO, NO, yo, hw, walk, walls, rails, 0.0, 3.8)
		_tier_register(PO, h, hw, false)
		tier_report[side] = {"pin": snappedf(pin, 0.01), "end_env": snappedf(env[pin_k], 0.01)}

# One stair: flights of treads (n > 0) and landings (n == 0). The final registered segment is the top tread.
func _tier_stairs(st: Dictionary, walk: MB, walls: MB, rails: MB) -> void:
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
		var passage: Vector2 = f.get("passage", Vector2.ZERO)
		var cnt := maxi(1, n)
		var P := PackedVector2Array()
		var N := PackedVector2Array()
		var ys := PackedFloat32Array()
		for k in cnt + 1:
			var u := float(k) / float(cnt)
			P.append(a.lerp(b, u))
			N.append(nrm)
			ys.append(lerpf(y0, y1, u))
		if f.has("miter_a"): N[0] = f.miter_a
		if f.has("miter_b"): N[-1] = f.miter_b
		_tier_register(P, ys, w * .5, true, n > 0 and st.id in ["west_srt_to_shelf", "main_bridge_falls_tower_stairs"],
			N if passage.x > 0 or f.has("miter_a") or f.has("miter_b") else PackedVector2Array(), int(passage.x))
		if f.has("front"):
			_tier_foot(f.front, b, d, w, y0, walk, walls)
		elif n == 0:
			var la := _v(a - N[0] * w * 0.5, y0)
			var ra := _v(a + N[0] * w * 0.5, y0)
			var lb := _v(b - N[1] * w * 0.5, y0)
			var rb := _v(b + N[1] * w * 0.5, y0)
			walk.quad(la, ra, rb, lb, Vector3.UP, Vector2(la.x, la.z) * TIER_UV, Vector2(ra.x, ra.z) * TIER_UV, Vector2(rb.x, rb.z) * TIER_UV, Vector2(lb.x, lb.z) * TIER_UV)
			var ysl := PackedFloat32Array([y0, y0])
			_tier_strip(P, N, ysl, w * 0.5, MB.new(), walls, rails, TIER_PARAPET, 3.0, true, passage)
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
			_tier_strip(P, N, ysw, w * 0.5, MB.new(), walls, rails, TIER_PARAPET, 3.2, true, passage)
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

# The lowest step of a stair: a deep one, from the edge of the slab it rises from (front: its two corners there) to b, where the
# flight begins. The two cheek walls end above it, each with a face of its own.
func _tier_foot(front: Array, b: Vector2, d: Vector2, w: float, y: float, walk: MB, walls: MB) -> void:
	var nrm := Vector2(-d.y, d.x)
	var l0 := _lw(float(front[0][0]), float(front[0][1]))
	var r0 := _lw(float(front[1][0]), float(front[1][1]))
	var l1 := b - nrm * w * 0.5
	var r1 := b + nrm * w * 0.5
	walk.quad(_v(l0, y), _v(r0, y), _v(r1, y), _v(l1, y), Vector3.UP, l0 * TIER_UV, r0 * TIER_UV, r1 * TIER_UV, l1 * TIER_UV)
	for e: Array in [[l0, r0, -d], [l1, l0, -nrm], [r0, r1, nrm]]:
		var u := (e[0] as Vector2).distance_to(e[1]) * 0.5
		walk.quad(_v(e[0], y - 0.5), _v(e[1], y - 0.5), _v(e[1], y), _v(e[0], y), _v(e[2], 0.0), Vector2(0, 0), Vector2(u, 0), Vector2(u, 0.5), Vector2(0, 0.5))
	for e: Array in [[l1 - nrm * 0.32, l1], [r1, r1 + nrm * 0.32]]:
		walls.quad(_v(e[0], y - 0.5), _v(e[1], y - 0.5), _v(e[1], y + TIER_PARAPET - 0.16), _v(e[0], y + TIER_PARAPET - 0.16), _v(-d, 0.0), Vector2(0, 0), Vector2(0.2, 0), Vector2(0.2, 0.5), Vector2(0, 0.5))

# A short authored walk between stairs and a neighbouring path, level across.
func _tier_path(p: Dictionary, stairs_top: Dictionary, walk: MB, walls: MB, rails: MB, shelf: PackedVector3Array) -> void:
	var hw := float(p.width_m) * 0.5
	var wpts: Array = []
	for q in p.pts:  # authored in the core's local frame
		var wq := _lw(float(q[0]), float(q[1]))
		wpts.append([wq.x, wq.y])
	var pr := _tier_profile(wpts, hw)
	var P: PackedVector2Array = pr.P
	var N: PackedVector2Array = pr.N
	var n := P.size()
	var west: bool = p.id == "falls_west_shelf_link"
	if west:
		# Start on the back edge of the last tread. The survey line starts a quarter metre inside it.
		var last: Array = stairs_top[p.from_stairs]
		P[0] = last[1]
		N[0] = ((last[0] as Vector2) - P[0]).normalized().orthogonal()
	var y_a: float = falls.origin.y + float(p.y_start) if p.has("y_start") else float(stairs_top[p.from_stairs][3])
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
		if west:
			# Reach the amphitheatre apron before its outer arc crosses the slab. The bank rises
			# to the apron at the park model's rim and used to show through the last two panels.
			ys.append(minf(y_b, maxf(y_a + .08 * acc, y_b - .138 * (tot - acc - 1.25))))
			shelf.append(_v(P[k] - N[k] * hw, ys[k]))
		elif p.id == "falls_east_left_fork":
			# The lodge walk crosses at an angle. Slip under its edge, like the apron at the stage.
			ys.append(lerpf(y_a, y_b - .018, minf(1., acc / (tot - 2.5))))
		else:
			ys.append(lerpf(y_a, y_b, acc / maxf(tot, 0.01)))
	_tier_strip(P, N, ys, hw, walk, walls, rails, 0.0, 3.0)
	_tier_register(P, ys, hw, true, false, N if west else PackedVector2Array())
	tier_report[p.id] = {"y_a": snappedf(y_a, 0.01), "y_b": snappedf(y_b, 0.01), "len": snappedf(tot, 0.1), "grade": snappedf(absf(y_b - y_a) / maxf(tot, 0.01), 0.001)}

# Join the three edges once. A rectangular strip here lay over the shelf at one corner,
# under it at the other, and ended a step above the flagstones along its terrace side.
func _west_landing(p: Dictionary, shelf: PackedVector3Array, walk: MB, walls: MB) -> void:
	var L: GDScript = terrain.LIBERTY
	var hw := float(p.width_m) * .5
	var deck: Vector3 = falls * L.at(L.WEST)
	var edge: Vector3 = falls.basis * L.out(L.WEST) * hw
	# WT_B and the flagstone level at the uphill end of WT_A--WT_B in falls_2026.py.
	var corner := _v(_lw(57.45, 14.85), 4.69)
	var rim := PackedVector3Array([deck - edge, deck + edge, corner])
	var mid := _lw(p.pts[1][0], p.pts[1][1])
	var end := _lw(p.pts[-1][0], p.pts[-1][1])
	var along := (end - mid).normalized()
	# Reuse the shelf's vertices in reverse order so every edge is shared.
	for at in shelf:
		if absf(along.cross(Vector2(at.x, at.z) - mid)) < hw + .1:
			rim.insert(3, at)
	var start := Vector2(deck.x, deck.z)
	var length := start.distance_to(mid) + mid.distance_to(end)
	var top := _bench_y_near(end, hw)
	var center := _v(mid, lerpf(deck.y, top, start.distance_to(mid) / length))
	tier_report[p.id] = {"y_a": deck.y, "y_b": top, "len": length, "grade": (top - deck.y) / length}
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		var u := Vector2(a.x, a.z)
		var v := Vector2(b.x, b.z)
		_landing_face(walk, a, b, center)
		if i == 2 or i == rim.size() - 1:
			walls.quad(a, b, b + Vector3.DOWN, a + Vector3.DOWN, (b - a).cross(Vector3.UP),
				Vector2.ZERO, Vector2(u.distance_to(v), 0), Vector2(u.distance_to(v), 1), Vector2.DOWN)
	_west_garden(shelf, rim[3], corner)

# Each face in this junction lies on its own plane. Keep the floor query,
# collision and surface identical even at the two tight inside corners.
func _landing_face(mesh: MB, a: Vector3, b: Vector3, c: Vector3) -> void:
	var u := Vector2(a.x, a.z)
	var v := Vector2(b.x, b.z)
	var w := Vector2(c.x, c.z)
	mesh.tri(a, b, c, Vector3.UP, u * TIER_UV, v * TIER_UV, w * TIER_UV)
	bench_segs.append([u, v, a.y, b.y, maxf(.1, u.distance_to(w)), true,
		PackedVector2Array([u, v, w]), 0, Plane(a, b, c)])

# The approach passes a planted bank on the uphill side of the flagstone
# terrace. The survey dips by up to a metre between the path and the raised
# bed. Meet the soil edge in falls_2026.west_terrace, then taper into the bank.
func _west_garden(shelf: PackedVector3Array, start: Vector3, corner: Vector3) -> void:
	var soil := MB.new()
	var border := MB.new()
	var tip := Vector3(-54.806, 5.04, 73.205)
	var back := Vector3(-56.208, 5.04, 72.67)
	_landing_face(soil, corner, tip, back)
	_landing_face(soil, corner, back, start)
	_garden_border(border,corner,start)
	for i in range(shelf.find(start) + 1, shelf.size()):
		var a := shelf[i-1]
		var b := shelf[i]
		var q := Vector2(b.x, b.z) + Vector2(-.45, 1.37)
		var bank := _ground(q, -.04)
		_landing_face(soil, a, back, b)
		_landing_face(soil, b, back, bank)
		_garden_border(border,a,b)
		back = bank
	_emit(soil, "west_terrace_planting", _mat(Color("453c2b"),.99), true, false, false)
	_emit(border, "west_terrace_edging", mats.stone, false, false, false)

# A low garden edge on the soil side. Follow each grade break and leave
# the full concrete width and the bridge approach clear.
func _garden_border(border: MB, a: Vector3, b: Vector3) -> void:
	var offset := Vector3.UP.cross(b-a).normalized()*.097 + Vector3.DOWN*.023
	var n := ceili(a.distance_to(b)/.51)
	for i in n:
		var p := a.lerp(b,float(i)/n)+offset
		var q := a.lerp(b,float(i+1)/n)+offset
		var gap := (q-p).normalized()*.009
		border.beam(p+gap,q-gap,.18,.142)

const FALLS_WALK_LIFT_T := 0.055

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
		"bridge_arches": _s_main_arch()  # Three masonry arches over the bank trails and river
		"pavilion": pass  # _build_riverplace(): open Wyche arcade
		"mill": preload("res://world/huguenot.gd").install(self)
		"fountain": pass  # _build_riverplace(): fountain sits on the RiverPlace terrace
		"steps": pass  # _build_riverplace(): stepped cascade
		"plaza": if f.id=="cancer_survivors_plaza": SURVIVORS.install(self)
		"garden":
			if f.id=="rock_quarry_garden": preload("res://world/quarry_garden.gd").install(self)
			elif f.id != "west_terrace_garden": _garden(p)  # the terrace at the bridge's west end is part of the falls model
		"lawn":
			if f.id=="great_lawn": REEDY_STAGE.install(self)
			# TD Stage and the Peace Center already own their river lawn.
		"boardwalk": pass  # Part of the adjoining Survivors Park pavilion.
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

func _grand_bohemian(p: Vector2, footprint: Array) -> void:
	# The OSM way 41373265 footprint sits above the east bridge landing. Its
	# reference silhouette is a broad lodge: dark gabled wings over a pale stone
	# arcade that steps down the steep Reedy bank. The top floor and roofs stay
	# level while each pier follows the local 4 m DEM.
	var floor_y := 4.5
	# Bennett: the hotel is not on stilts, it stands on a tall solid foundation. One solid stone podium fills the
	# whole OSM footprint from the lodge floor down to the bank on every side (stepped where the bank falls away).
	_bohemian_podium(footprint, floor_y)
	# b36 (Bennett: "the texture on the Grand Bohemian keeps glitching (brick and gray flashes) ... gaps in corners / walls"):
	# the lodge walls are the exact OSM footprint extruded from the podium's top (same planes as the podium wall below,
	# watertight with no seam), capped at eave - 0.10 m. The fitted stylized facade, multi-layered pitched roof, gables,
	# dormers and tall stone chimneys live in the single-draw baked river_lodge / river_lodge_far meshes so no two visible
	# faces ever share a plane.
	_bohemian_lodge(footprint, floor_y, BOHEMIAN_EAVE)
	# Lightweight inset shadow-only + collision proxy matching the new fitted roofs and chimneys.
	_bohemian_roof_proxy(BOHEMIAN_EAVE)

const BOHEMIAN_EAVE := 17.0
# z extent [min, max] of a footprint polygon over the x range [x0, x1] (the intersection of its scanlines' spans).
func _poly_z_range(footprint: Array, x0: float, x1: float) -> Vector2:
	var lo := -INF
	var hi := INF
	for i in 7:
		var x := lerpf(x0, x1, float(i) / 6.0)
		var zs := []
		for j in footprint.size():
			var a: Array = footprint[j]
			var b: Array = footprint[(j + 1) % footprint.size()]
			if (float(a[0]) - x) * (float(b[0]) - x) < 0.0:
				var t := (x - float(a[0])) / (float(b[0]) - float(a[0]))
				zs.append(lerpf(float(a[1]), float(b[1]), t))
		if zs.size() >= 2:
			lo = maxf(lo, zs.min())
			hi = minf(hi, zs.max())
	return Vector2(lo, hi)

# The lodge walls: the footprint extruded from the podium's top to the eave (stone course, then timber), windows on
# every face, a flat cap; the walls collide.
func _bohemian_lodge(footprint: Array, floor_y: float, eave: float) -> void:
	var poly := PackedVector2Array()
	for q in footprint:
		var v := Vector2(float(q[0]), float(q[1]))
		if poly.is_empty() or v.distance_to(poly[poly.size() - 1]) > 0.05:
			poly.append(v)
	if poly.size() > 3 and poly[0].distance_to(poly[poly.size() - 1]) < 0.05:
		poly.remove_at(poly.size() - 1)
	if poly.size() < 3: return
	var area := 0.0
	for i in poly.size():
		area += poly[i].x * poly[(i + 1) % poly.size()].y - poly[(i + 1) % poly.size()].x * poly[i].y
	var ccw := area > 0.0
	var stone := MB.new()
	var timber := MB.new()
	var course := floor_y + 3.0
	var arc := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var len := a.distance_to(b)
		if len < 0.05: continue
		var dirv := (b - a) / len
		var out := Vector2(dirv.y, -dirv.x) if ccw else Vector2(-dirv.y, dirv.x)
		var o3 := _v(out, 0.0)
		stone.quad(_v(a, floor_y), _v(b, floor_y), _v(b, course), _v(a, course), o3,
			Vector2(arc / 1.6, floor_y / 1.6), Vector2((arc + len) / 1.6, floor_y / 1.6), Vector2((arc + len) / 1.6, course / 1.6), Vector2(arc / 1.6, course / 1.6))
		timber.quad(_v(a, course), _v(b, course), _v(b, eave), _v(a, eave), o3,
			Vector2(arc / 3.0, course / 3.0), Vector2((arc + len) / 3.0, course / 3.0), Vector2((arc + len) / 3.0, eave / 3.0), Vector2(arc / 3.0, eave / 3.0))
		# a stone string course proud of the wall at the course line (its own planes, 8 cm out)
		var a2 := a + out * 0.08
		var b2 := b + out * 0.08
		stone.quad(_v(a2, course - 0.12), _v(b2, course - 0.12), _v(b2, course + 0.12), _v(a2, course + 0.12), o3)
		stone.quad(_v(a, course + 0.12), _v(a2, course + 0.12), _v(b2, course + 0.12), _v(b, course + 0.12), Vector3.UP)
		stone.quad(_v(a, course - 0.12), _v(b, course - 0.12), _v(b2, course - 0.12), _v(a2, course - 0.12), Vector3.DOWN)
		arc += len
	var cap := MB.new()
	var idx := Geometry2D.triangulate_polygon(poly)
	for t in range(0, idx.size() - 2, 3):
		cap.tri(_v(poly[idx[t]], eave - 0.10), _v(poly[idx[t + 1]], eave - 0.10), _v(poly[idx[t + 2]], eave - 0.10), Vector3.UP)
	_emit(stone, "bohemian_stone_course", mats.stone, true, true)
	_emit(timber, "bohemian_lodge_walls", mats.wood, true, true)
	# The two opaque profiles follow this exact footprint, with the same
	# 4.50 m lobby floor and eave line, plus the fitted skyline roof, gables,
	# dormers and tall stone chimneys. One draw per viewing distance.
	var swap := 118. if quality in ["Basic","Low"] else 208.
	for distant in [false,true]:
		var skin := MeshInstance3D.new()
		skin.name = "bohemian_lodge_far" if distant else "bohemian_lodge_windows"
		skin.mesh = preload("res://world/market/river_lodge_far.res") if distant else preload("res://world/market/river_lodge.res")
		skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if distant:
			skin.visibility_range_begin = swap
		else:
			skin.visibility_range_end = swap
		add_child(skin)
	_emit(cap, "bohemian_lodge_cap", mats.roof, true, true)

# Inset shadow-only + trimesh collision proxy matching the fitted Grand Bohemian
# roofs and four stone chimneys. Draws zero color pixels so it can never z-fight
# with the single-draw baked river_lodge / river_lodge_far meshes.
func _bohemian_roof_proxy(eave: float) -> void:
	var m := MB.new()
	var add_ew := func(x0: float, x1: float, zn: float, zs: float, zr: float, ye: float, yr: float) -> void:
		m.quad(Vector3(x0, ye, zn), Vector3(x1, ye, zn), Vector3(x1, yr, zr), Vector3(x0, yr, zr), Vector3(0.0, 1.0, -0.7))
		m.quad(Vector3(x1, ye, zs), Vector3(x0, ye, zs), Vector3(x0, yr, zr), Vector3(x1, yr, zr), Vector3(0.0, 1.0, 0.7))
		m.tri(Vector3(x0, ye, zs), Vector3(x0, ye, zn), Vector3(x0, yr, zr), Vector3.LEFT)
		m.tri(Vector3(x1, ye, zn), Vector3(x1, ye, zs), Vector3(x1, yr, zr), Vector3.RIGHT)
	var add_ns := func(xw: float, xe: float, xc: float, zn: float, zs: float, ye: float, yr: float) -> void:
		m.quad(Vector3(xw, ye, zn), Vector3(xw, ye, zs), Vector3(xc, yr, zs), Vector3(xc, yr, zn), Vector3(-0.7, 1.0, 0.0))
		m.quad(Vector3(xe, ye, zs), Vector3(xe, ye, zn), Vector3(xc, yr, zn), Vector3(xc, yr, zs), Vector3(0.7, 1.0, 0.0))
		m.tri(Vector3(xw, ye, zn), Vector3(xe, ye, zn), Vector3(xc, yr, zn), Vector3.FORWARD)
		m.tri(Vector3(xe, ye, zs), Vector3(xw, ye, zs), Vector3(xc, yr, zs), Vector3.BACK)
	# Inset 0.22 m below the visible baked roof slopes to avoid self-shadow acne.
	add_ew.call(45.2, 130.8, 100.0, 128.0, 114.0, eave + 0.05, 26.60)
	add_ns.call(115.2, 146.0, 130.6, 101.2, 145.6, eave + 0.05, 29.15)
	add_ew.call(130.6, 158.9, 102.4, 127.8, 115.1, eave + 0.05, 27.05)
	add_ew.call(143.5, 158.3, 127.4, 143.2, 135.3, eave + 0.05, 23.38)
	for ch in [[56.8, 107.6, 1.9, 1.6, 31.0], [53.8, 120.8, 1.6, 1.5, 28.8], [87.5, 114.0, 1.9, 1.7, 29.6], [130.6, 121.0, 2.3, 1.9, 32.8]]:
		var h: float = float(ch[4]) - (eave + 0.5)
		m.box(Vector3(float(ch[0]), eave + 0.5 + h * 0.5, float(ch[1])), Vector3(float(ch[2]), h, float(ch[3])))
	var mi := _emit(m, "bohemian_roof_shadow_proxy", mats.roof, true, true, true)
	if mi:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	print("BOHEMIAN_ROOF skyline_proxy_tris=%d" % m.count)

const BOHEMIAN_ROOF_OVERHANG := 0.6
const BOHEMIAN_ROOF_RISE := 7.5
# Per-vertex miter offset of a simple polygon (d > 0 outward). `ccw` as in _bohemian_lodge.
func _miter_ring(poly: PackedVector2Array, d: float, ccw: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var a := poly[(i - 1 + n) % n]
		var b := poly[i]
		var c := poly[(i + 1) % n]
		var d1 := (b - a).normalized()
		var d2 := (c - b).normalized()
		var n1 := Vector2(d1.y, -d1.x) if ccw else Vector2(-d1.y, d1.x)
		var n2 := Vector2(d2.y, -d2.x) if ccw else Vector2(-d2.y, d2.x)
		var m := (n1 + n2)
		if m.length_squared() < 1e-6: m = n1
		m = m.normalized()
		out.append(b + m * d / maxf(0.35, m.dot(n1)))
	return out

func _bohemian_roof(footprint: Array, eave: float) -> bool:
	var poly := PackedVector2Array()
	for q in footprint:
		var v := Vector2(float(q[0]), float(q[1]))
		if poly.is_empty() or v.distance_to(poly[poly.size() - 1]) > 0.05:
			poly.append(v)
	if poly.size() > 3 and poly[0].distance_to(poly[poly.size() - 1]) < 0.05:
		poly.remove_at(poly.size() - 1)
	# drop near-collinear / very short edges so the inset ring stays simple
	var clean := PackedVector2Array()
	for i in poly.size():
		var a := poly[(i - 1 + poly.size()) % poly.size()]
		var b := poly[i]
		var c := poly[(i + 1) % poly.size()]
		if b.distance_to(a) < 1.0 or absf((b - a).normalized().cross((c - b).normalized())) < 0.03: continue
		clean.append(b)
	poly = clean
	if poly.size() < 3: return false
	var area := 0.0
	for i in poly.size():
		area += poly[i].x * poly[(i + 1) % poly.size()].y - poly[(i + 1) % poly.size()].x * poly[i].y
	var ccw := area > 0.0
	var outer := _miter_ring(poly, BOHEMIAN_ROOF_OVERHANG, ccw)
	var inner := PackedVector2Array()
	var inset := 0.0
	for d in [7.0, 6.0, 5.0, 4.0, 3.0]:
		var ring := _miter_ring(poly, -d, ccw)
		var ok := Geometry2D.triangulate_polygon(ring).size() > 0
		for i in ring.size():  # every inset edge must still run the same way as its wall edge (no fold-over)
			if not ok: break
			var e0 := poly[(i + 1) % poly.size()] - poly[i]
			var e1 := ring[(i + 1) % ring.size()] - ring[i]
			ok = e1.dot(e0) > 0.0 and e1.length() > 0.3
		if ok:
			var ra := 0.0
			for i in ring.size():
				ra += ring[i].x * ring[(i + 1) % ring.size()].y - ring[(i + 1) % ring.size()].x * ring[i].y
			ok = (ra > 0.0) == ccw and absf(ra) > 50.0
		if ok:
			inner = ring
			inset = d
			break
	if inner.is_empty(): return false
	var rise := BOHEMIAN_ROOF_RISE * inset / 7.0
	var top_y := eave + rise
	var lip_y := eave - BOHEMIAN_ROOF_OVERHANG * rise / inset  # the slope carried on out past the wall
	var roof := MB.new()
	var under := MB.new()
	for i in poly.size():
		var j := (i + 1) % poly.size()
		var e := poly[j] - poly[i]
		var nrm := Vector2(e.y, -e.x).normalized() if ccw else Vector2(-e.y, e.x).normalized()
		var hint := Vector3(nrm.x, 1.0, nrm.y)
		roof.quad(_v(outer[i], lip_y), _v(outer[j], lip_y), _v(inner[j], top_y), _v(inner[i], top_y), hint,
			Vector2(0.0, 0.0), Vector2(e.length() / 2.0, 0.0), Vector2(e.length() / 2.0, inset / 2.0), Vector2(0.0, inset / 2.0))
		under.quad(_v(outer[i], lip_y), _v(outer[j], lip_y), _v(poly[j], eave), _v(poly[i], eave), Vector3(nrm.x, -1.0, nrm.y))
	var idx := Geometry2D.triangulate_polygon(inner)
	for t in range(0, idx.size() - 2, 3):
		roof.tri(_v(inner[idx[t]], top_y), _v(inner[idx[t + 1]], top_y), _v(inner[idx[t + 2]], top_y), Vector3.UP,
			inner[idx[t]] / 2.0, inner[idx[t + 1]] / 2.0, inner[idx[t + 2]] / 2.0)
	_emit(roof, "bohemian_footprint_hip_roof", mats.roof, true, true)
	_emit(under, "bohemian_roof_soffit", mats.wood, false, true)
	print("BOHEMIAN_ROOF footprint_edges=%d inset=%.1f ridge_y=%.2f" % [poly.size(), inset, top_y])
	return true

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
	var ridge_inset := minf(depth * .45, width * .28)
	var c := Vector3(x0 + ridge_inset, peak_y, zm)
	var d := Vector3(x1 - ridge_inset, peak_y, zm)
	var e := Vector3(x0, eave_y, z1)
	var f := Vector3(x1, eave_y, z1)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Two supported roof slopes and two vertical gable ends.
	# The old final face joined one ridge end to the opposite eave.
	for v in [a,b,c,b,d,c,c,d,e,d,f,e,a,c,e,b,f,d]:
		st.add_vertex(v)
	st.generate_normals()
	var roof := MeshInstance3D.new()
	roof.name = "bohemian_supported_hip_roof"
	roof.mesh = st.commit()
	roof.material_override = mats.roof
	add_child(roof)

func _garden(p: Vector2) -> void:
	_disc("stone_garden_terrace",p,9.0,6.3,mats.stone)
	for i in 20:
		var angle := TAU*i/20.0
		var q := p+Vector2(cos(angle)*8.5,sin(angle)*5.9)
		_box("garden_stone_edge",_ground(q,.19),Vector3(1.15,.35,.52),mats.stone)

# Small sprays of cupped blooms. Their stems reach back into the shrub even
# where the bank falls steeply away from the stone at the bridge landing.
func _garden_spray() -> ArrayMesh:
	var spray := MB.new()
	for i in 4:
		var dir := Vector3(cos(i*2.1), 0, sin(i*2.1))
		var center := Vector3.UP*.035 if i == 3 else dir*.06
		var up := (Vector3.UP + dir*(.15 if i == 3 else .89)).normalized()
		var right := up.cross(dir).normalized()
		spray.st.set_color(Color("436832"))
		spray.quad(Vector3(-.005,-.18,0), Vector3(.005,-.18,0), center+right*.005, center-right*.005, dir)
		for k in 5:
			var d := right.rotated(up, k*TAU/5.)
			var n := up.cross(d)
			var tip := center + d*.045 + up*.016
			spray.st.set_color(Color("fff0bd"))
			spray.tri(center, center+d*.014+n*.01, center+d*.014-n*.01, up)
			spray.st.set_color(Color.WHITE)
			spray.quad(center+d*.012+n*.011, center+d*.012-n*.011, tip-n*.016, tip+n*.016, up)
	return spray.commit()

func _garden_flower(blooms: MultiMesh, index: int, center: Vector3, scale: float) -> void:
	var rot := Basis(Vector3.UP, index*2.4).scaled(Vector3.ONE*(.8+.09*(index%5)))
	blooms.set_instance_transform(index, Transform3D(rot, center+Vector3.UP*.463*scale))
	var shades := [Color("c52261"), Color("fff2db"), Color("e83977"), Color("fc7ea2")]
	blooms.set_instance_color(index, shades[(index/6)%shades.size()])

func _build_planting() -> void:
	var shrub := SphereMesh.new()
	shrub.radius = .34
	shrub.height = .4
	shrub.radial_segments = 5
	shrub.rings = 2
	var anchors: Array = plan.seasonal_flower_anchors
	# Finish the existing curved bed up to the foot of the bridge. Keep
	# these out of the walking lane, including the turn onto the flagstones.
	var upper_bed := [
		Vector2(-55.38,71.84),Vector2(-55.29,72.36),Vector2(-55.86,72.05),
		Vector2(-55.83,72.63),Vector2(-56.39,72.27),Vector2(-56.39,72.76),
		Vector2(-57.03,72.33),Vector2(-57.68,72.51),Vector2(-58.27,72.61),
		Vector2(-58.83,72.74),Vector2(-59.45,72.85),Vector2(-59.99,72.95),
		Vector2(-60.57,73.04)]
	for k in 11:
		var mid := Vector2(-55.53,73.15).lerp(Vector2(-57.25,78.11), k/10.)
		upper_bed.append(mid + Vector2(-.17 if k%2 else .06,0))
		upper_bed.append(mid + Vector2(-.61,.02))
	var blooms := MultiMesh.new()
	blooms.transform_format = MultiMesh.TRANSFORM_3D
	blooms.use_colors = true
	blooms.mesh = _garden_spray()
	blooms.instance_count = anchors.size()*128 + upper_bed.size()*4
	var bushes := MultiMesh.new()
	bushes.transform_format = MultiMesh.TRANSFORM_3D
	bushes.mesh = shrub
	bushes.instance_count = anchors.size()*64 + upper_bed.size()
	# b40 HERO (CANOPY follow-up): the beds' shrubs are CANOPY's opaque round-shrub twin when the canopy is on (it matches
	# the planted banks and darkens at night), scaled to the old 0.68 m spheres' size; else the plain spheres as before
	var shrub_mat: Material = mats.shrub
	var shrub_k := 1.0
	var shrub_lift := .20
	var sp := "res://assets/v2/foliage/shrub_round.glb"
	var cp := Canopy.src(sp)
	if cp != sp and ResourceLoader.exists(cp):
		var scn: Node = load(cp).instantiate()
		var ms: Array = scn.find_children("*", "MeshInstance3D", true, false)
		if not ms.is_empty() and (ms[0] as MeshInstance3D).mesh:
			var mesh: Mesh = (ms[0] as MeshInstance3D).mesh
			var bb := mesh.get_aabb()
			bushes.mesh = mesh
			shrub_mat = Canopy.material(cp, "", true)
			shrub_k = 0.85 / maxf(maxf(bb.size.x, bb.size.z), 0.01)
			shrub_lift = -bb.position.y * shrub_k
		scn.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = 512006
	var flower_index := 0
	var shrub_index := 0
	for raw in anchors:
		var c := Vector2(float(raw[0]),float(raw[1]))
		var bed: bool = raw.size() > 2  # a curved bed: metres out from and to, degrees from and to (0 east, 90 south)
		for j in 64:
			var r := 4.0+rng.randf()*3.1
			var a := rng.randf()*TAU
			var p := c+Vector2(cos(a)*r,sin(a)*r*.68)
			if bed: p = c+Vector2.from_angle(deg_to_rad(lerpf(raw[4],raw[5],a/TAU)))*lerpf(raw[2],raw[3],(r-4.0)/3.1)
			var scale := .8+rng.randf()*.55
			bushes.set_instance_transform(shrub_index,Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale * shrub_k),_ground(p,shrub_lift * scale)))
			shrub_index += 1
			for k in 2:
				var branch := Vector3(rng.randf_range(-.18,.18), rng.randf_range(-.03,.03), rng.randf_range(-.18,.18))
				_garden_flower(blooms, flower_index, _ground(p)+branch*scale, scale)
				flower_index += 1
	for p: Vector2 in upper_bed:
		var scale := rng.randf_range(.88,1.24)
		var basis := Basis(Vector3.UP, rng.randf()*TAU).scaled(Vector3.ONE*scale*shrub_k)
		var base := _ground(p)
		bushes.set_instance_transform(shrub_index, Transform3D(basis,base + Vector3.UP*(shrub_lift*scale-.04)))
		shrub_index += 1
		for j in 4:
			var branch := Vector3(.155 if j%2 else -.155, -.03, .133 if j<2 else -.133)
			branch += Vector3(rng.randf_range(-.037,.037),rng.randf_range(-.017,.017),rng.randf_range(-.04,.04))
			_garden_flower(blooms, flower_index, base+branch*scale, scale)
			flower_index += 1
	var shrub_inst := MultiMeshInstance3D.new()
	shrub_inst.name = "garden_shrub_beds"
	shrub_inst.multimesh = bushes
	shrub_inst.material_override = shrub_mat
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
	# A small round lamp: twenty faces, light from every side.
	func bulb(center: Vector3, r: Vector3) -> void:
		var top := center + Vector3(0, r.y, 0)
		var low := center - Vector3(0, r.y, 0)
		for i in 5:
			var a := TAU * i / 5.0
			var b := TAU * (i + 1) / 5.0
			var u0 := center + Vector3(cos(a) * r.x * .894, r.y * .447, sin(a) * r.z * .894)
			var u1 := center + Vector3(cos(b) * r.x * .894, r.y * .447, sin(b) * r.z * .894)
			var d0 := center + Vector3(cos(a + PI / 5.0) * r.x * .894, -r.y * .447, sin(a + PI / 5.0) * r.z * .894)
			var d1 := center + Vector3(cos(b + PI / 5.0) * r.x * .894, -r.y * .447, sin(b + PI / 5.0) * r.z * .894)
			for t: Array in [[top, u0, u1], [u0, d0, u1], [u1, d0, d1], [low, d0, d1]]:
				tri(t[0], t[1], t[2], (t[0] + t[1] + t[2]) / 3.0 - center)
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
		# Keep the temporary TriangleMesh and its BVH off the retained visual.
		cs.shape = mesh.duplicate().create_trimesh_shape()
		if label in ["gis_garden_walks", "gis_walk_walks"]:
			var faces: PackedVector3Array = cs.shape.get_faces()
			for i in faces.size():
				faces[i] = LINKY_WALKS.support(faces[i], terrain.terrain) if label == "gis_garden_walks" else SURVIVORS.falls_support(faces[i])
			cs.shape.set_faces(faces)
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
const BENCH_TRAIL_HW := 1.6  # b39: a trail ribbon's half width (the SRT's 3 m asphalt + a little)
const BENCH_TRAIL_RAMP := 0.055  # b39: grade back up from a trail crossing (under BENCH_STAIR_SLOPE: a ramp, not stairs)
var bench_segs := []
var bench_profiles := []
var bench_report := []       # per path: [id, start_y, end_y, max_grade, max_cross, stairs, len]
var end_caps := 0            # b35: raised walk ends closed with a stone end wall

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
	var pf := {"id": line.id, "kind": line.kind, "P": P, "N": N, "hw": hw, "ds": total / float(n - 1), "len": total}
	_bench_ground(pf)
	var env: PackedFloat32Array = pf.env
	# a short moving average keeps the bench from tracking DEM noise, never dipping under the envelope
	var h := env.duplicate()
	for k in n:
		var s := 0.0
		var c := 0
		for j in range(maxi(0, k - 3), mini(n, k + 4)):
			s += env[j]
			c += 1
		h[k] = maxf(env[k], s / float(c))
	pf.h = h
	pf.fl = env.duplicate()
	# b39 (check_b39_world, the SRT Falls -> Unity ride): a fill-only bench that crosses or runs along a trail stood up to
	# 1.1 m over it (a ridge across the SRT at (-96.5, -114.3), a ledge onto the trail at (-64.2, 136.4)). Where the walk's
	# surface overlaps a trail ribbon it is held at the trail's ground, and ramps away from it at <= BENCH_TRAIL_RAMP.
	var cap := PackedFloat32Array()
	cap.resize(n)
	cap.fill(INF)
	var on_trail := false
	if terrain.get("_trail_segs") != null:
		for k in n:
			# b40 TRAIL2: the trails' own ground (their centrelines; the highest of those the walk overlaps), not the walk's:
			# where a walk lay beside / across the SRT at the foot of a bank (a junction in a hollow, a trail climbing out
			# across the walk) the flat walk held the trail up to 1.4 m under the terrain (Cancer Survivors Park)
			for sg in terrain._trail_segs.get(terrain._cell(P[k]), []):
				var cp := Geometry2D.get_closest_point_to_segment(P[k], sg[0], sg[1])
				if cp.distance_to(P[k]) < hw + BENCH_TRAIL_HW:
					cap[k] = _ground_low(cp) + 0.03 if is_inf(cap[k]) else maxf(cap[k], _ground_low(cp) + 0.03)
					on_trail = true
	if on_trail:
		pf.cap = cap
	_bench_regrade(pf)
	return pf

func _bench_ground(pf: Dictionary) -> void:
	var P: PackedVector2Array = pf.P
	var N: PackedVector2Array = pf.N
	var hw: float = pf.hw
	var n := P.size()
	var env := PackedFloat32Array()
	var gd := PackedFloat32Array()  # ground just outside each edge (for the skirt walls): [k*4+0..3] = left down, left up, right down, right up
	gd.resize(n * 4)
	for k in n:
		var e := _height(P[k])
		for off: float in [-(hw + 0.45), -hw * 0.5, hw * 0.5, hw + 0.45]:
			e = maxf(e, _height(P[k] + N[k] * float(off)))
		env.append(e + 0.03)
		gd[k * 4] = _height(P[k] - N[k] * (hw + 0.3))
		gd[k * 4 + 1] = _height(P[k] - N[k] * (hw + 0.9))
		gd[k * 4 + 2] = _height(P[k] + N[k] * (hw + 0.3))
		gd[k * 4 + 3] = _height(P[k] + N[k] * (hw + 0.9))
	pf.env = env
	pf.gd = gd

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
	if pf.has("cap"):  # b39: down to the trail where it meets one, ramping back up beside it
		var cap: PackedFloat32Array = pf.cap
		var c: PackedFloat32Array = cap.duplicate()
		var rise: float = BENCH_TRAIL_RAMP * float(pf.ds)
		# b40 TRAIL2: a sample on the trail is held at the trail's own ground there, never at a lower one carried along from
		# another trail sample: a walk running along the SRT where it climbs faster than the ramp was dragged under the
		# terrain (0.3-1.6 m at (738, 520), (239, 399), (181, 530), Cancer Survivors Park), and the trail with it (falls_y).
		for k in range(1, n):
			if is_inf(cap[k]): c[k] = minf(c[k], c[k - 1] + rise)
		for k in range(n - 2, -1, -1):
			if is_inf(cap[k]): c[k] = minf(c[k], c[k + 1] + rise)
		for k in n:
			h[k] = minf(h[k], c[k])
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

const LINKY_WALKS = preload("res://world/linky_walks.gd")
func _build_benches() -> void:
	var t0 := Time.get_ticks_msec()
	var profs: Array = []
	for line in plan.paths:
		# gis_412: two blind spurs of the survey behind the houses above the
		# Survivors Park. They lay on top of the real trail and ran into walls.
		if line.id in REEDY_STAGE.PATHS or line.id in ["sidewalk_4090_falls_link", "gis_18_0", "gis_412_0", "gis_412_1"] or line.pts.size() < 2:
			continue
		# The narrow Survivors Park switchbacks have their own fit below.
		# A second set of broad, smoothed bends would pull the stone path up.
		if line.id == SURVIVORS.BENDS_ID: continue
		var approach: Dictionary = REEDY_STAGE.path_line(_eugenia_tie(line))
		if line.id=="gis_424_0":
			# The first knot protrudes through trail 47 at the pavilion.
			approach=line.duplicate()
			approach.pts=line.pts.slice(1)
		if line.get("name", "") == LINKY_WALKS.PATH_NAME:
			# Narrower footpaths leave room between the beds and the arbor.
			approach = line.duplicate()
			approach.kind = "garden"
			approach.width_m = 1.94
			approach.pts = LINKY_WALKS.approach(approach, .97 + BENCH_MARGIN)
		var pf := _bench_profile(approach)
		if not pf.is_empty():
			profs.append(pf)
	for link in LINKY_WALKS.connections():
		profs.append(_bench_profile(link))
	_bench_sync(profs)
	for pf in profs:  # b37: after the sync (it raises the walks where they overlap others), hold the deck's end level
		if pf.id in [LINKY_WALKS.EAST_LEG, LINKY_WALKS.WEST_LEG, "linky_entry"]:
			LINKY_WALKS.seat(pf)
			_bench_ground(pf)
		if pf.id == "gis_319_0" and terrain.has_method("bridge_deck_top"):
			# The southern spur joins the paved trail, 20 cm above the bed.
			# Carry that level back at walking grade across the angled join.
			var level: float = pf.h[-1] + terrain.Y.trail
			for k in range(pf.h.size() - 1, -1, -1):
				pf.h[k] = maxf(pf.h[k], level)
				if pf.P[k].distance_to(pf.P[-1]) >= 5.4: level -= BENCH_G * pf.ds
		if pf.id in ["gis_272_0", "gis_19_0"]:
			_eugenia_end_level(pf, pf.id == "gis_272_0")
		# The garden house sits at the foot of the bank. Leave the first
		# landing flush with the survey path, then follow the slope in
		# short stone steps instead of carrying the fill to the front door.
		if pf.id == "linky_cottage":
			var end: int = pf.h.size() - 1
			var low: float = pf.env[end]
			for i in range(3,end+1):
				var h := lerpf(float(pf.h[2]),low,float(i-2)/float(end-2))
				pf.h[i] = maxf(pf.env[i], h)
	_bench_meet(profs, "gis_143_0", "gis_66_0")
	for fit in SURVIVORS.garden_walks(profs) + SURVIVORS.leap_walks(profs) + SURVIVORS.lawn_walks(profs):
		_bench_ground(fit)
		fit.fl = fit.h.duplicate()
		var index := profs.find_custom(func(path): return path.id == fit.id)
		if index < 0: profs.append(fit)
		else: profs[index] = fit
	REEDY_STAGE.connect_paths(profs)
	bench_profiles = profs
	var walk := {"walk": MB.new(), "stone": MB.new(), "garden": MB.new()}
	var garden := ShaderMaterial.new()
	garden.shader = preload("res://world/market/garden_pavers.gdshader")
	garden.set_shader_parameter("center", LINKY_WALKS.RING)
	garden.set_shader_parameter("landing", LINKY_WALKS.LANDING)
	var finishes := {"walk": mats.walk, "stone": mats.stone, "garden": garden}
	var walls := MB.new()
	_garden_landing(walk.garden, walls)
	for pf in profs:
		_bench_emit(pf, walk[pf.kind], walls)
	for kind in walk:
		var mi := _emit(walk[kind], "gis_%s_walks" % kind, finishes[kind], true, false)
		if mi != null:
			walk_meshes[kind] = mi
	_emit(walls, "gis_bench_retaining_walls", mats.wallstone, true, true)
	if terrain.has_method("falls_bench_register"):
		terrain.falls_bench_register(bench_segs)
	print("FALLS_BENCHES paths=", profs.size(), " segments=", bench_segs.size(), " build_ms=", Time.get_ticks_msec() - t0)

# b37 (Bennett: "the Eugenia Duke Bridge ramp is broken"): the two GIS walks that meet the bridge (gis_272_0 at its west end A,
# gis_19_0 at its east end B) arrive at the deck at 28-32 degrees to its axis, so the 3 m landing slab that carried the
# deck out ended as a stub floating 1-2 m over the bank while the walk beside it veered away. The walks' last TIE_LEN metres
# are replaced by a cubic Hermite blend that leaves the deck along its own axis and ends tangent to the original walk, and
# they are built by the bench machinery like every other Falls walk (envelope over the DEM, grade-limited, skirt walls
# down to the ground, the terrain conformed): no landing slab, no step, no gap.
const EUGENIA_TIE_LEN := 14.0
func _eugenia_tie(line: Dictionary) -> Dictionary:
	var at_a: bool = line.id == "gis_272_0"
	if not at_a and line.id != "gis_19_0":
		return line
	var raw: Array = line.pts
	var pts: Array[Vector2] = []
	for q in raw:
		pts.append(Vector2(float(q[0]), float(q[1])))
	var end := EUGENIA_A if at_a else EUGENIA_B
	var axis := (EUGENIA_B - EUGENIA_A).normalized()  # A -> B
	if pts.size() < 3:
		return line
	if at_a:
		pts.reverse()  # now: A first, walking away from the bridge
	if pts[0].distance_to(end) > 1.5:
		return line
	var kq := 1
	while kq < pts.size() - 1 and pts[kq].distance_to(end) < EUGENIA_TIE_LEN:
		kq += 1
	var q1: Vector2 = pts[kq]
	var tq: Vector2 = (pts[mini(kq + 1, pts.size() - 1)] - pts[kq - 1]).normalized()
	var out_dir: Vector2 = -axis if at_a else axis  # leaving the deck, outward
	var L := end.distance_to(q1)
	var out: Array = []
	var n := maxi(3, int(ceil(L / 2.0)))
	for i in n + 1:
		var t := float(i) / float(n)
		var t2 := t * t
		var t3 := t2 * t
		var v := (2.0 * t3 - 3.0 * t2 + 1.0) * end + (t3 - 2.0 * t2 + t) * out_dir * L + (-2.0 * t3 + 3.0 * t2) * q1 + (t3 - t2) * tq * L
		out.append([v.x, v.y])
	for k in range(kq + 1, pts.size()):
		out.append([pts[k].x, pts[k].y])
	if at_a:
		out.reverse()  # back to the line's own order (far end first, A last)
	var l2 := line.duplicate()
	l2.pts = out
	return l2

# A short link that leaves a trail and has to arrive at the walk above it,
# not in the bank a metre and a half below.
func _bench_meet(profs: Array, id: String, to: String) -> void:
	var link: Dictionary = {}
	var walk: Dictionary = {}
	for pf in profs:
		if pf.id == id: link = pf
		elif pf.id == to: walk = pf
	if link.is_empty() or walk.is_empty(): return
	var last: int = link.P.size() - 1
	var end: int = 0 if link.P[0].distance_squared_to(walk.P[0]) < link.P[last].distance_squared_to(walk.P[0]) else last
	var node := 0
	for k in walk.P.size():
		if walk.P[k].distance_squared_to(link.P[end]) < walk.P[node].distance_squared_to(link.P[end]): node = k
	# The end on the trail stays flush with it; from there the link climbs.
	var h: PackedFloat32Array = link.h
	var way := 1 if end == 0 else -1
	var foot: int = end
	while foot != last - end and not (link.has("cap") and not is_inf(link.cap[foot])): foot += way
	for k in range(end, foot, way):
		h[k] = maxf(h[k], lerpf(h[foot], walk.h[node], absf(k - foot) / absf(end - foot)))
	link.h = h

# The deck's end level: the walk's highest sample within 3 m of the bridge, held to the end (the envelope over a DEM mound
# a metre or two out peaked 7 cm over the end sample, so the deck stood on a hump and then stepped down to the walk).
func _eugenia_end_level(pf: Dictionary, at_end: bool) -> void:
	var h: PackedFloat32Array = pf.h
	var fl: PackedFloat32Array = pf.fl
	var n := h.size()
	var lvl := 0.0
	var span := mini(4, n)
	for i in span:
		lvl = maxf(lvl, h[n - 1 - i] if at_end else h[i])
	for i in span:
		var k := n - 1 - i if at_end else i
		h[k] = lvl
		fl[k] = maxf(fl[k], lvl)
	pf.h = h
	pf.fl = fl
	_bench_regrade(pf)

func _garden_landing(paving: MB, walls: MB) -> void:
	var hub := _v(LINKY_WALKS.LANDING, LINKY_WALKS.LEVEL)
	var rim := LINKY_WALKS.rim(.97 + BENCH_MARGIN)
	for i in rim.size() - 1:
		_landing_face(paving, rim[i], rim[i + 1], hub)
	for i in rim.size():
		# Leave both path mouths open. Skirt the rest below the paving.
		if i == 1 or i == rim.size() - 3:
			continue
		var a := LINKY_WALKS.support(rim[i], terrain.terrain)
		var b := LINKY_WALKS.support(rim[(i + 1) % rim.size()], terrain.terrain)
		var normal := ((a + b) * .5 - hub) * Vector3(1, 0, 1)
		if i == rim.size() - 1:
			normal = -_v(LINKY_WALKS.ALONG.orthogonal(), 0.)
		var length := a.distance_to(b)
		walls.quad(a + Vector3.DOWN * .68, b + Vector3.DOWN * .68, b, a,
			normal.normalized(), Vector2.ZERO, Vector2(length, 0.), Vector2(length, .68), Vector2(0., .68))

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
	var garden := pf.has("garden_walk")
	var park := garden or pf.has("park_walk")
	for k in n - 1:
		var a := P[k]
		var b := P[k + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 0.01:
			continue
		var ya := h[k]
		var yb := h[k + 1]
		var la := _v(a - N[k] * hw, ya)
		var ra := _v(a + N[k] * hw, ya)
		var lb := _v(b - N[k + 1] * hw, yb)
		var rb := _v(b + N[k + 1] * hw, yb)
		if pf.id == "survivors_west" and k == 0:
			# Extend support beneath the asphalt. Even the exposed 4 cm
			# edge kicked a passing tyre up into the air at riding speed.
			var run_in := _v(a.direction_to(b) * -1.6, -.10)
			walk.quad(la+run_in, ra+run_in, ra, la, Vector3.UP)
		var slope := absf(yb - ya) / seg_len
		var steps := maxi(1, ceili(absf(yb - ya) / BENCH_RISER)) if slope > BENCH_STAIR_SLOPE else 0
		var slab := [a, b, ya, yb, hw, false, PackedVector2Array([Vector2(la.x,la.z), Vector2(ra.x,ra.z), Vector2(rb.x,rb.z), Vector2(lb.x,lb.z)]), steps]
		if steps == 0 and park:
			slab.append(true)  # interpolate the actual two triangles, including the plaza overlap
		bench_segs.append(slab)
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
			# b35: down to the lower of the DEM sample and the Terrain3D ground actually drawn/collided there (they part by
			# metres on the gorge banks), so no gap opens under a raised walk or stair to crawl through
			var bot0 := minf(minf(down0, ya), _ground_low(e0 + N[k] * s * 0.3)) - 0.4
			var bot1 := minf(minf(down1, yb), _ground_low(e1 + N[k + 1] * s * 0.3)) - 0.4
			var top0 := maxf(ya, minf(up0 + 0.2, ya + 2.2))
			var top1 := maxf(yb, minf(up1 + 0.2, yb + 2.2))
			var mid := (e0+e1)*.5
			# Keep the bank below the paving where the park paths meet along their sides.
			var linky: bool = pf.id == "linky_entry" or (pf.id in [LINKY_WALKS.EAST_LEG, LINKY_WALKS.WEST_LEG] and mid.distance_squared_to(LINKY_WALKS.LANDING) < 36.)
			if linky:
				top0 = LINKY_WALKS.support(_v(e0, ya), terrain.terrain).y
				top1 = LINKY_WALKS.support(_v(e1, yb), terrain.terrain).y
			if park or (pf.id == "gis_5_0" and k >= n-4) or (pf.id == "gis_413_0" and k >= n-5):
				top0 = ya
				top1 = yb
				if pf.id != SURVIVORS.SPUR_ID and side == 0 and is_equal_approx(ya, SURVIVORS.FORK_Y) \
						and is_equal_approx(yb, SURVIVORS.FORK_Y): continue
				bot0 = minf(bot0, SURVIVORS.garden_footing(terrain.terrain, e0) - .4)
				bot1 = minf(bot1, SURVIVORS.garden_footing(terrain.terrain, e1) - .4)
			var crosses_trail := false
			if terrain.get("_trail_segs") != null:
				for segment in terrain._trail_segs.get(terrain._cell(mid), []):
					var distance := Geometry2D.get_closest_point_to_segment(mid, segment[0], segment[1]).distance_to(mid)
					# Along the full width of the greenway the wall holds up the
					# concrete. Its upper courses used to cross the riding line.
					if distance < 2.45 and pf.id in ["gis_314_0", "gis_142_0", "gis_2_0"]:
						top0 = ya
						top1 = yb
					if distance < 1.0 or Geometry2D.segment_intersects_segment(e0,e1,segment[0],segment[1]) != null:
						crosses_trail = true
						break
			if mid.distance_squared_to(REEDY_STAGE.CENTER)<135.: continue
			# A flush timber landing meets the park side of this walk.
			if pf.id=="gis_414_0" and mid.distance_squared_to(Vector2(319.9623,440.8666))<4.: continue
			if pf.id == "gis_5_0" and k >= n-6:
				top0 = SURVIVORS.falls_support(_v(e0, ya)).y
				top1 = SURVIVORS.falls_support(_v(e1, yb)).y
			if crosses_trail: continue  # pedestrian joins need openings through retaining walls
			# b33: GIS walks that pass under S Main St's bridge (gis_20_0 at its east abutment) raised their bank walls
			# through the deck into the traffic lanes. In a carriageway a wall stays under the street surface.
			if terrain.has_method("in_carriageway") and terrain.in_carriageway(mid, 0.5):
				var road_y: float = terrain.surface_y(mid) - 0.08
				top0 = minf(top0, road_y)
				top1 = minf(top1, road_y)
				if top0 <= bot0 + 0.05 and top1 <= bot1 + 0.05:
					continue
			var out := _v(N[k] * s, 0.0)
			walls.quad(_v(e0, bot0), _v(e1, bot1), _v(e1, top1), _v(e0, top0), out,
				Vector2((arc) / 1.6, bot0 / 1.6), Vector2((arc + seg_len) / 1.6, bot1 / 1.6),
				Vector2((arc + seg_len) / 1.6, top1 / 1.6), Vector2(arc / 1.6, top0 / 1.6))
		arc += seg_len
	# b35 (Bennett: "a stairway in Falls Park you can walk underneath like a tunnel"): where a walk ENDS above the ground
	# (a junction with another raised walk or stair, the DEM a few metres over the drawn terrain on the gorge banks) its two
	# side walls left the cross-section open: a doorway under the treads. A stone end wall closes it, flush under the walk.
	for ei in 2:
		var k0 := 0 if ei == 0 else n - 1
		var k1 := 1 if ei == 0 else n - 2
		if n < 2:
			break
		if garden and (pf.id != SURVIVORS.SPUR_ID or ei == 0): continue
		if pf.id == "gis_426_0" and ei == 0: continue
		var y_end: float = h[k0]
		var c: Vector2 = P[k0]
		var lft: Vector2 = c - N[k0] * hw
		var rgt: Vector2 = c + N[k0] * hw
		var low := minf(_ground_low(lft), minf(_ground_low(rgt), _ground_low(c)))
		if garden:
			low = minf(low, minf(SURVIVORS.garden_footing(terrain.terrain, lft), SURVIVORS.garden_footing(terrain.terrain, rgt)))
		if y_end - low < 0.35:
			continue
		var outward := _v((P[k0] - P[k1]).normalized(), 0.0)
		var top := y_end if garden else y_end - 0.02
		var bot := low - 0.4
		walls.quad(_v(lft, bot), _v(rgt, bot), _v(rgt, top), _v(lft, top), outward,  # MB.tri winds it to face `outward`
			Vector2(0, bot / 1.6), Vector2(hw * 2.0 / 1.6, bot / 1.6), Vector2(hw * 2.0 / 1.6, top / 1.6), Vector2(0, top / 1.6))
		end_caps += 1
	# report: heights at ends, grade along (non-stair stretches), cross-slope is 0 by construction
	bench_report.append([pf.id, snappedf(h[0], 0.01), snappedf(h[n - 1], 0.01), snappedf(max_grade, 0.001), 0.0, stairs, snappedf(float(pf.len), 0.1)])

func _ground_low(p: Vector2) -> float:  # the lowest ground at p: Terrain3D's raster (terrain.terrain), else the DEM
	var t3d = terrain.get("terrain")
	if t3d != null and t3d.has_method("height"):
		return minf(t3d.height(p.x, p.y), _height(p))
	return _height(p)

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
	# b36: _s_main_underpass() (the SRT's slab-and-walls slot through the street's dam) is replaced by the arch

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

# Distance into a bench corridor (half width + 5 cm) of point q, or -INF when no bench is within reach.
var _bench_skip := {}  # bench segment indices _bench_depth ignores (paths running through the footprint being placed)
func _bench_depth(q: Vector2, margin: float) -> Array:
	var best := -INF
	var away := Vector2.ZERO
	for i in bench_segs.size():
		if _bench_skip.has(i): continue
		var e: Array = bench_segs[i]
		var a: Vector2 = e[0]
		var ab: Vector2 = (e[1] as Vector2) - a
		var t := clampf((q - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var on := a + ab * t
		var depth := float(e[4]) + margin - q.distance_to(on)
		if depth > best:
			best = depth
			away = (q - on).normalized() if q.distance_to(on) > 1e-3 else Vector2(-ab.y, ab.x).normalized()
	return [best, away]

# Moves a rectangle (centre c, half sizes hu x hv along ax / pe) until its edge is `margin` clear of every bench path.
func _clear_of_benches(c: Vector2, ax: Vector2, pe: Vector2, hu: float, hv: float, margin: float) -> Vector2:
	var start := c
	# a path that runs through the footprint (the trail through the open arcade) is the building's own walk: kept
	_bench_skip.clear()
	var rect := PackedVector2Array([c + ax * -hu + pe * -hv, c + ax * hu + pe * -hv, c + ax * hu + pe * hv, c + ax * -hu + pe * hv])
	for i in bench_segs.size():
		var a: Vector2 = bench_segs[i][0]
		var b: Vector2 = bench_segs[i][1]
		var m := (a + b) * 0.5
		if Geometry2D.is_point_in_polygon(m, rect) or Geometry2D.is_point_in_polygon(a, rect) or Geometry2D.is_point_in_polygon(b, rect):
			_bench_skip[i] = true
	for it in 12:
		var push := Vector2.ZERO
		var worst := 0.0
		for i in 33:
			var t := float(i) / 32.0 * 4.0
			var e := Vector2(lerpf(-hu, hu, t), hv) if t < 1.0 else (Vector2(hu, lerpf(hv, -hv, t - 1.0)) if t < 2.0 else \
				(Vector2(lerpf(hu, -hu, t - 2.0), -hv) if t < 3.0 else Vector2(-hu, lerpf(-hv, hv, t - 3.0))))
			var q := c + ax * e.x + pe * e.y
			var r := _bench_depth(q, margin)
			if float(r[0]) > worst:
				worst = float(r[0])
				push = (r[1] as Vector2) * float(r[0])  # away from the path's centre line, by the overlap
		if worst <= 0.01: break
		c += push * 1.05
		if c.distance_to(start) > 2.0:
			c = start + (c - start).normalized() * 2.0
			break
	return c

# How far along a ramp's run (from q0, direction nn, up to w) a bench corridor begins, or -1.
func _bench_entry(q0: Vector2, nn: Vector2, w: float) -> float:
	var s := 0.0
	while s <= w:
		if float(_bench_depth(q0 + nn * s, 0.05)[0]) > 0.0: return s
		s += 0.1
	return -1.0

func _wyche_pavilion(cfg: Dictionary) -> void:
	var c := Vector2(float(cfg.xz[0]), float(cfg.xz[1]))
	var ax2 := Vector2(float(cfg.axis[0]), float(cfg.axis[1])).normalized()
	var perp2 := Vector2(-ax2.y, ax2.x)
	var ax := Vector3(ax2.x, 0, ax2.y)
	var length: float = float(cfg.length_m)
	var width: float = float(cfg.width_m)
	var bays: int = int(cfg.bays)
	var bay := length / float(bays)
	# b36 (check_falls_benches, long-standing): the OSM footprint and the surveyed Falls Park Trail (gis_441_0) overlap by
	# ~0.7 m along the long side and round the south end, so the raised slab, a corner pier and its ramp sat on the trail
	# (a 0.6 m step, the path tilted 0.7 m across). The pavilion moves just clear of every bench path (<= 2 m, within
	# the two surveys' error); the ramps on that side then end at the path edge, at the path's height.
	c = _clear_of_benches(c, ax2, perp2, length * 0.5 + 0.3, width * 0.5 + 0.3, 0.3)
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
		# b36: the walking surface, not the raw DEM: where a bench path (gis_441_0 along the river) is cut below the
		# ground, a ramp that ended at DEM height left a lip of up to 0.7 m on the path (check_falls_benches)
		var gout := _ground_b(q0 + nn * 2.0).y
		var diff := y0 - gout
		var w := clampf(absf(diff) / 0.12, 1.5, 9.0)
		var into := _bench_entry(q0, nn, w)  # b36: a bench path within the ramp's run: the ramp ends at its edge
		if into >= 0.0: w = maxf(into, 0.35)
		var outer: Vector2 = q0 + nn * w
		outers.append([outer, _ground_b(outer).y + 0.02])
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
			dt = _height(q) + 0.045 + 4.5 * clampf(minf(u, L - u) / ramp_m, 0.0, 1.0)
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
			for tp in trail_dense:
				if tp.distance_to(pos) < 4.5:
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
		if h > 0.5 and not _crosses_trail(trail_dense, q, dir, perp, hwd, 3.0):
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

# ---- S Main St over the Reedy: three masonry arches ---------------------------------------------------------------
# Separate bank and river openings keep both trails clear, with two solid masonry piers between them.
# The deck, sidewalks, and balustrade remain continuous at the existing street grade.
var s_main_arch_report := {}
const ARCH_ABUT := 6.0       # m of solid abutment behind each springing (deck over it, the dam behind)
const ARCH_STEP := 1.5       # m per vault segment along the street
const ARCH_ROAD_HW := 8.5    # the bridge carriageway (world_builder: roads_primary, 8.5 m half width)
const ARCH_RING := 0.75      # voussoir ring depth on the faces
const MAIN_STAIR_ALONG := 55.25
const ARCH_SINK := 0.06      # b37: the visible deck slab sits this far under the road / walk ribbons (no coplanar z-fight; the ribbons are the surface)
func _s_main_arch() -> void:
	if not terrain.has_method("bridge_deck_top"):
		return  # check stubs: only the real world builder carries the street grade
	var T := _terrain_gd()
	if T == null: return
	var dir: Vector2 = (T.S_MAIN_NORTH - T.S_MAIN_SOUTH).normalized()
	var nrm := Vector2(dir.y, -dir.x)  # +across (terrain.s_main_axis)
	var P := func(al: float, l: float) -> Vector2: return T.S_MAIN_SOUTH + dir * al + nrm * l
	var road_y := func(al: float) -> float: return float(T.s_main_bridge_grade(T.S_MAIN_SOUTH + dir * al).x)
	var a0: float = T.S_MAIN_ARCH.x
	var a1: float = T.S_MAIN_ARCH.y
	var W: float = T.S_MAIN_ARCH_HW
	var d3 := Vector3(dir.x, 0, dir.y)
	var n3 := Vector3(nrm.x, 0, nrm.y)
	var deck := MB.new()
	var deckcol := MB.new()  # b37: the walking/driving surface (collision only), at the ribbons' tops
	var vault := MB.new()
	var faces := MB.new()
	var ring := MB.new()
	var bal := MB.new()
	var wall := MB.new()   # collision only: the balustrade as a plain wall
	var lats := [-W, -ARCH_ROAD_HW, ARCH_ROAD_HW, W]
	var ups := [0.16, 0.045, 0.16]  # walk, carriageway, walk (world_builder Y.sidewalk / Y.roads): the ribbons' tops
	var al := a0 - ARCH_ABUT
	while al < a1 + ARCH_ABUT - 0.01:
		var bl := minf(al + ARCH_STEP, a1 + ARCH_ABUT)
		# Land exactly on every springing; no vault triangle may cross a pier.
		for opening: Vector2 in T.S_MAIN_ARCH_OPENINGS:
			for edge: float in [opening.x, opening.y]:
				if edge > al + 0.001: bl = minf(bl, edge)
		var ya: float = road_y.call(al)
		var yb: float = road_y.call(bl)
		# deck top (under the ribbons: they draw it; this is what wheels and feet stand on)
		for k in 3:
			var l0: float = lats[k]
			var l1: float = lats[k + 1]
			deck.quad(_v(P.call(al, l0), ya + ups[k] - ARCH_SINK), _v(P.call(bl, l0), yb + ups[k] - ARCH_SINK), _v(P.call(bl, l1), yb + ups[k] - ARCH_SINK), _v(P.call(al, l1), ya + ups[k] - ARCH_SINK), Vector3.UP,
				Vector2(al, l0) / 2.0, Vector2(bl, l0) / 2.0, Vector2(bl, l1) / 2.0, Vector2(al, l1) / 2.0)
			deckcol.quad(_v(P.call(al, l0), ya + ups[k]), _v(P.call(bl, l0), yb + ups[k]), _v(P.call(bl, l1), yb + ups[k]), _v(P.call(al, l1), ya + ups[k]), Vector3.UP)
		# kerbs between carriageway and walks
		for side: float in [-1.0, 1.0]:
			var lk := ARCH_ROAD_HW * side
			deck.quad(_v(P.call(al, lk), ya + 0.045 - ARCH_SINK), _v(P.call(bl, lk), yb + 0.045 - ARCH_SINK), _v(P.call(bl, lk), yb + 0.16 - ARCH_SINK), _v(P.call(al, lk), ya + 0.16 - ARCH_SINK), -n3 * side)
			deckcol.quad(_v(P.call(al, lk), ya + 0.045), _v(P.call(bl, lk), yb + 0.045), _v(P.call(bl, lk), yb + 0.16), _v(P.call(al, lk), ya + 0.16), -n3 * side)
		var in_span: bool = T.s_main_arch_index((al + bl) * 0.5) >= 0
		var sa: float = T.s_main_arch_soffit(al) if in_span else -1.0
		var sb: float = T.s_main_arch_soffit(bl) if in_span else -1.0
		if in_span:
			# the vault's underside, in four bands across the street
			for k in 4:
				var l0 := lerpf(-W, W, float(k) / 4.0)
				var l1 := lerpf(-W, W, float(k + 1) / 4.0)
				vault.quad(_v(P.call(al, l0), sa), _v(P.call(bl, l0), sb), _v(P.call(bl, l1), sb), _v(P.call(al, l1), sa), Vector3.DOWN,
					Vector2(al, l0) / 1.6, Vector2(bl, l0) / 1.6, Vector2(bl, l1) / 1.6, Vector2(al, l1) / 1.6)
		for side: float in [-1.0, 1.0]:
			var l := W * side
			# spandrel / abutment face from the soffit (or below the ground beside an abutment) up to the deck edge
			var ga: float = sa if in_span else minf(terrain.surface_y(P.call(al, l), true), T.S_MAIN_ARCH_SPRING) - 1.0
			var gb: float = sb if in_span else minf(terrain.surface_y(P.call(bl, l), true), T.S_MAIN_ARCH_SPRING) - 1.0
			faces.quad(_v(P.call(al, l), ga), _v(P.call(bl, l), gb), _v(P.call(bl, l), yb + 0.16), _v(P.call(al, l), ya + 0.16), n3 * side,
				Vector2(al, ga) / 1.6, Vector2(bl, gb) / 1.6, Vector2(bl, yb) / 1.6, Vector2(al, ya) / 1.6)
			if in_span:
				# the voussoir ring: a lighter band proud of the face, following the intrados
				var lo := l + 0.14 * side
				ring.quad(_v(P.call(al, lo), sa), _v(P.call(bl, lo), sb), _v(P.call(bl, lo), sb + ARCH_RING), _v(P.call(al, lo), sa + ARCH_RING), n3 * side,
					Vector2(al, 0) / 1.2, Vector2(bl, 0) / 1.2, Vector2(bl, 1), Vector2(al, 1))
				ring.quad(_v(P.call(al, l), sa), _v(P.call(bl, l), sb), _v(P.call(bl, lo), sb), _v(P.call(al, lo), sa), Vector3.DOWN)
				ring.quad(_v(P.call(al, l), sa + ARCH_RING), _v(P.call(al, lo), sa + ARCH_RING), _v(P.call(bl, lo), sb + ARCH_RING), _v(P.call(bl, l), sb + ARCH_RING), Vector3.UP)
			# a string course under the balustrade
			var lc := l + 0.2 * side
			faces.quad(_v(P.call(al, lc), ya - 0.25), _v(P.call(bl, lc), yb - 0.25), _v(P.call(bl, lc), yb + 0.16), _v(P.call(al, lc), ya + 0.16), n3 * side)
			faces.quad(_v(P.call(al, l), ya - 0.25), _v(P.call(al, lc), ya - 0.25), _v(P.call(bl, lc), yb - 0.25), _v(P.call(bl, l), yb - 0.25), Vector3.DOWN)
			if side > 0 and al >= 53.0 and bl <= 57.5:
				continue  # open entrance to the Falls Tower stair landing
			# the balustrade: plinth, balusters every 0.5 m, a broad handrail cap at 1.05 m
			var li := l - 0.42 * side
			var lm := l - 0.21 * side
			bal.quad(_v(P.call(al, li), ya + 0.16), _v(P.call(bl, li), yb + 0.16), _v(P.call(bl, li), yb + 0.42), _v(P.call(al, li), ya + 0.42), -n3 * side)
			bal.quad(_v(P.call(al, l), ya + 0.16), _v(P.call(bl, l), yb + 0.16), _v(P.call(bl, l), yb + 0.42), _v(P.call(al, l), ya + 0.42), n3 * side)
			bal.quad(_v(P.call(al, li), ya + 0.42), _v(P.call(bl, li), yb + 0.42), _v(P.call(bl, l), yb + 0.42), _v(P.call(al, l), ya + 0.42), Vector3.UP)
			var cap0 := l - 0.48 * side
			var cap1 := l + 0.06 * side
			bal.quad(_v(P.call(al, cap0), ya + 1.05), _v(P.call(bl, cap0), yb + 1.05), _v(P.call(bl, cap1), yb + 1.05), _v(P.call(al, cap1), ya + 1.05), Vector3.UP)
			bal.quad(_v(P.call(al, cap0), ya + 0.88), _v(P.call(bl, cap0), yb + 0.88), _v(P.call(bl, cap0), yb + 1.05), _v(P.call(al, cap0), ya + 1.05), -n3 * side)
			bal.quad(_v(P.call(al, cap1), ya + 0.88), _v(P.call(bl, cap1), yb + 0.88), _v(P.call(bl, cap1), yb + 1.05), _v(P.call(al, cap1), ya + 1.05), n3 * side)
			bal.quad(_v(P.call(al, cap0), ya + 0.88), _v(P.call(al, cap1), ya + 0.88), _v(P.call(bl, cap1), yb + 0.88), _v(P.call(bl, cap0), yb + 0.88), Vector3.DOWN)
			var b := al + 0.25
			while b < bl - 0.05:
				var yy: float = road_y.call(b)
				bal.box(_v(P.call(b, lm), yy + 0.65), Vector3(0.16, 0.46, 0.16), d3)
				b += 0.5
			wall.quad(_v(P.call(al, lm), ya + 0.1), _v(P.call(bl, lm), yb + 0.1), _v(P.call(bl, lm), yb + 1.1), _v(P.call(al, lm), ya + 1.1), -n3 * side)
		al = bl
	# the abutment faces inside the opening, from below the bank to the springing, full width
	var springings := []
	for opening: Vector2 in T.S_MAIN_ARCH_OPENINGS:
		springings.append([opening.x, 1.0])
		springings.append([opening.y, -1.0])
	for e in springings:
		var ae: float = e[0]
		var fwd: float = e[1]
		for k in 8:
			var l0 := lerpf(-W, W, float(k) / 8.0)
			var l1 := lerpf(-W, W, float(k + 1) / 8.0)
			var q0: Vector2 = P.call(ae, l0)
			var q1: Vector2 = P.call(ae, l1)
			var g0 := minf(terrain.surface_y(q0, true), T.S_MAIN_ARCH_SPRING) - 1.5
			var g1 := minf(terrain.surface_y(q1, true), T.S_MAIN_ARCH_SPRING) - 1.5
			faces.quad(_v(q0, g0), _v(q1, g1), _v(q1, T.S_MAIN_ARCH_SPRING), _v(q0, T.S_MAIN_ARCH_SPRING), d3 * fwd,
				Vector2(l0, g0) / 1.6, Vector2(l1, g1) / 1.6, Vector2(l1, T.S_MAIN_ARCH_SPRING) / 1.6, Vector2(l0, T.S_MAIN_ARCH_SPRING) / 1.6)
		# an impost moulding at the springing
		var m0: Vector2 = P.call(ae + 0.3 * fwd, -W - 0.2)
		var m1: Vector2 = P.call(ae + 0.3 * fwd, W + 0.2)
		ring.quad(_v(m0, T.S_MAIN_ARCH_SPRING - 0.3), _v(m1, T.S_MAIN_ARCH_SPRING - 0.3), _v(m1, T.S_MAIN_ARCH_SPRING), _v(m0, T.S_MAIN_ARCH_SPRING), d3 * fwd)
	# Each opening has its own keystone on both river-facing elevations.
	for opening: Vector2 in T.S_MAIN_ARCH_OPENINGS:
		var crown := (opening.x + opening.y) * 0.5
		for side: float in [-1.0, 1.0]:
			ring.box(_v(P.call(crown, (W + 0.22) * side), T.s_main_arch_soffit(crown) + 0.4), Vector3(1.1, 1.05, 0.3), d3)
	_emit(deck, "S_Main_arch_deck", mats.concrete, false, false)
	var dcm := deckcol.commit()
	if dcm:
		var dbody := StaticBody3D.new()
		dbody.name = "S_Main_arch_deck_collision"
		var dcs := CollisionShape3D.new()
		dcs.shape = dcm.create_trimesh_shape()
		dcs.shape.backface_collision = true
		dbody.add_child(dcs)
		add_child(dbody)
		collision_count += 1
	_valet_apron()
	_emit(vault, "S_Main_arch_vault", mats.wallstone, true, true)
	_emit(faces, "S_Main_arch_spandrels_abutments", mats.wallstone, true, true)
	_emit(ring, "S_Main_arch_voussoirs", mats.stone, false)
	_emit(bal, "S_Main_arch_balustrade", mats.parapet, false)
	var wm := wall.commit()
	if wm:
		var body := StaticBody3D.new()
		body.name = "S_Main_arch_balustrade_collision"
		var cs := CollisionShape3D.new()
		cs.shape = wm.create_trimesh_shape()
		cs.shape.backface_collision = true
		body.add_child(cs)
		add_child(body)
		collision_count += 1
	# headroom over every path under the vault (bench paths: the Falls Park Trail on the east bank; the SRT bed)
	var worst := INF
	var worst_at := Vector2.INF
	for e2 in bench_segs:
		for t in 9:
			var q: Vector2 = (e2[0] as Vector2).lerp(e2[1], float(t) / 8.0)
			var ax: Vector2 = T.s_main_axis(q)
			if ax.x <= a0 or ax.x >= a1 or absf(ax.y) > W: continue
			var head: float = T.s_main_arch_soffit(ax.x) - lerpf(float(e2[2]), float(e2[3]), float(t) / 8.0)
			if head < worst: worst = head; worst_at = q
	s_main_arch_report = {"arch_count": T.S_MAIN_ARCH_OPENINGS.size(), "pier_count": T.S_MAIN_ARCH_OPENINGS.size() - 1, "span_m": a1 - a0, "width_m": 2.0 * W, "crown_soffit": T.S_MAIN_ARCH_SOFFIT, "spring": T.S_MAIN_ARCH_SPRING,
		"min_path_headroom_m": worst, "at": worst_at}
	print("S_MAIN_ARCH span=", a1 - a0, " width=", 2.0 * W, " min_path_headroom=", snappedf(worst, 0.01), " at=", worst_at)

# D03: the paved shoulder widens around the bike valet. Sample the valley
# surface below the street at every grid point. Ground collision and ramp
# grades remain owned by the existing continuous walk underneath.
func _valet_apron():
	var along := Vector2(-.70710678,-.70710678)
	var behind := Vector2(-.70710678,.70710678)
	var base := Vector2(-40.,-25.4)
	var pad := MB.new()
	var last := PackedVector3Array()
	var old := PackedVector2Array()
	for i in 37:
		var points := PackedVector3Array()
		var coords := PackedVector2Array()
		var x := (i-18)*.329
		var end := smoothstep(4.95,5.93,absf(x))
		for j in 15:
			var v := j/14.
			var z := lerpf(-.764,3.969-end*.76,v)
			var q := base+along*x+behind*z
			var y: float = terrain.surface_y(q,true)+.057
			points.append(_v(q,y))
			coords.append(Vector2(x,z+end*.76*v))
			if i>0 and j>0:
				pad.quad(last[j-1],points[j-1],points[j],last[j],Vector3.UP,old[j-1],coords[j-1],coords[j],old[j])
		last=points
		old=coords
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://world/market/riverwalk.gdshader")
	_emit(pad,"Riverwalk_brick_inlay",mat,false,false,false)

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
	var joinery := MB.new()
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
				# b36: close the skin's ends where the next 2 m piece isn't stepped (or at a corner): those were open slits
				var step_at := func(k: int) -> bool:
					if k < 0 or k >= pieces: return false
					var pa := a.lerp(b, float(k) / float(pieces))
					var pb := a.lerp(b, float(k + 1) / float(pieces))
					var ga := minf(_height(pa), _height(pa + out * 1.5)) - 0.7
					var gb := minf(_height(pb), _height(pb + out * 1.5)) - 0.7
					return floor_y - minf(ga, gb) > 3.6
				if not step_at.call(s - 1):
					walls.quad(_v(p0, g0 - 0.3), _v(q0, g0 - 0.3), _v(q0, mid0), _v(p0, mid0), _v(-dirv, 0.0))
				if not step_at.call(s + 1):
					walls.quad(_v(p1, g1 - 0.3), _v(q1, g1 - 0.3), _v(q1, mid1), _v(p1, mid1), _v(dirv, 0.0))
				walls.quad(_v(p0, mid0), _v(p1, mid1), _v(p1, floor_y), _v(p0, floor_y), _v(out, 0.0),
					Vector2(u0 / 1.6, mid0 / 1.6), Vector2(u1 / 1.6, mid1 / 1.6), Vector2(u1 / 1.6, floor_y / 1.6), Vector2(u0 / 1.6, floor_y / 1.6))
				walls.quad(_v(p0, mid0), _v(p1, mid1), _v(q1, mid1), _v(q0, mid0), Vector3.UP)
				walls.quad(_v(q0, g0), _v(q1, g1), _v(q1, mid1), _v(q0, mid0), _v(out, 0.0),
					Vector2(u0 / 1.6, g0 / 1.6), Vector2(u1 / 1.6, g1 / 1.6), Vector2(u1 / 1.6, mid1 / 1.6), Vector2(u0 / 1.6, mid0 / 1.6))
				if s%3==1 and pieces>=3:
					_podium_window(glass,joinery,dirv,out,(q0+q1)*.5,(mid0+mid1)*.5-.956)
			else:
				walls.quad(_v(p0, g0), _v(p1, g1), _v(p1, floor_y), _v(p0, floor_y), _v(out, 0.0),
					Vector2(u0 / 1.6, g0 / 1.6), Vector2(u1 / 1.6, g1 / 1.6), Vector2(u1 / 1.6, floor_y / 1.6), Vector2(u0 / 1.6, floor_y / 1.6))
				if wall_h>2.4 and s%3==1 and pieces>=3:
					_podium_window(glass,joinery,dirv,out,(p0+p1)*.5,floor_y-1.339)
		arc += edge_len
	_emit(top, "Grand_Bohemian_podium_floor", mats.stone, true)
	_emit(walls, "Grand_Bohemian_podium_walls", mats.wallstone, true, true)
	var panes := _mat(Color("315055"),.41)
	panes.emission_enabled = true
	panes.emission = Color("89462e")
	panes.emission_energy_multiplier = .205
	_emit(glass, "Grand_Bohemian_podium_windows", panes, false, false, false)
	_emit(joinery, "Bohemian_podium_joinery", mats.timber, false, false, false)

func _podium_window(glass: MB, trim: MB, along: Vector2, out: Vector2, at: Vector2, y: float):
	var p := _v(at+out*.049,y)
	var u := Vector3.UP
	var a := _v(along,0.)
	var f := _v(out,0.)
	glass.quad(p-.838*a-.748*u,p+.838*a-.748*u,p+.838*a+.748*u,p-.838*a+.748*u,f)
	for side in [-1.,1.]:
		trim.box(p+f*.013+a*side*.849,Vector3(.145,1.61,.121),a)
		trim.box(p+f*.038+u*side*.753,Vector3(1.954,.146,.186),a)
		trim.box(p+f*.041+a*side*.283,Vector3(.049,1.502,.056),a)
	trim.box(p+f*.038+u*.335,Vector3(1.66,.067,.071),a)


# Café massing, furnished patios and a protected timber bridge share native/web geometry.
func _build_b7_landmarks():
	preload("res://world/passerelle.gd").install(self)
	preload("res://world/falls_cottage.gd").install(self)
	_build_eugenia_bridge()

# City GIS 18 is the crossing; GIS 272 is the curved west-bank approach.
# OSM way 37058401 confirms the crossing alignment. A bridge must not drape
# onto riverbed samples, nor share a second concrete path through its deck.
const EUGENIA_A := Vector2(-79.5,-104.1)
const EUGENIA_B := Vector2(-34.9,-88.6)
const EUGENIA_HW := 1.8
var eugenia_report := {}
func _bridge_bank_height(p: Vector2) -> float:
	var y := _height(p)
	# A GIS junction can contain several slabs. Match the topmost actual
	# approach, not the nearest-centreline lookup (48 cm lower at east bank).
	for pf in bench_profiles:
		for i in pf.P.size()-1:
			var a: Vector2=pf.P[i]
			var b: Vector2=pf.P[i+1]
			var q:=Geometry2D.get_closest_point_to_segment(p,a,b)
			if q.distance_to(p)>float(pf.hw)+.35: continue
			var t:=a.distance_to(q)/maxf(a.distance_to(b),.001)
			y=maxf(y,lerpf(pf.h[i],pf.h[i+1],t))
	return y

func _build_eugenia_bridge() -> void:
	var a := EUGENIA_A
	var b := EUGENIA_B
	var d := (b-a).normalized()
	var n := Vector2(-d.y,d.x)
	var y0 := _bridge_bank_height(a)
	var y1 := _bridge_bank_height(b)
	var deck := MB.new()
	var green := MB.new()
	var length := a.distance_to(b)
	# A closed, thin slab: one continuous physical top; planks are a material,
	# not hundreds of coplanar slivers or individual collision bodies.
	var corners := [_v(a-n*EUGENIA_HW,y0),_v(a+n*EUGENIA_HW,y0),
		_v(b+n*EUGENIA_HW,y1),_v(b-n*EUGENIA_HW,y1)]
	deck.quad(corners[0],corners[1],corners[2],corners[3],Vector3.UP,
		Vector2(0,0),Vector2(3.6,0),Vector2(3.6,length),Vector2(0,length))
	for i in 4:
		var j := (i+1)%4
		var hint: Vector3 = (corners[i]+corners[j])*.5-(corners[0]+corners[2])*.5
		hint.y=0
		deck.quad(corners[i],corners[i]-Vector3.UP*.22,corners[j]-Vector3.UP*.22,corners[j],hint)
	deck.quad(corners[3]-Vector3.UP*.22,corners[2]-Vector3.UP*.22,
		corners[1]-Vector3.UP*.22,corners[0]-Vector3.UP*.22,Vector3.DOWN)
	for side in [-1.0,1.0]:
		for i in 24:
			var t0 := float(i)/24
			var t1 := float(i+1)/24
			var p0: Vector2 = a.lerp(b,t0)+n*side*(EUGENIA_HW-.08)
			var p1: Vector2 = a.lerp(b,t1)+n*side*(EUGENIA_HW-.08)
			var h0 := lerpf(y0,y1,t0)
			var h1 := lerpf(y0,y1,t1)
			for up in [.35,.75,1.2]: green.beam(_v(p0,h0+up),_v(p1,h1+up),.07,.07)
			green.beam(_v(p0,h0),_v(p0,h0+1.2),.08,.08)
			var arch0 := 1.2+1.7*sin(t0*PI)
			var arch1 := 1.2+1.7*sin(t1*PI)
			green.beam(_v(p0,h0+arch0),_v(p1,h1+arch1),.14,.14)
			green.beam(_v(p0,h0+.35),_v(p1,h1+arch1),.07,.07)
			green.beam(_v(p0,h0+1.2),_v(p0,h0+arch0),.07,.07)
		green.beam(_v(b+n*side*(EUGENIA_HW-.08),y1),_v(b+n*side*(EUGENIA_HW-.08),y1+1.2),.08,.08)
	var timber := ShaderMaterial.new()
	timber.shader=load("res://world/bridge_timber.gdshader")
	_emit(deck,"Eugenia_Duke_bridge_floor",timber,true,true)
	_emit(green,"Eugenia_Duke_green_railings",_mat(Color("518079"),.8),false,true)
	# One simple guard per side keeps riders on the deck, with open ends.
	for side in [-1.0,1.0]:
		var guard := MB.new()
		guard.beam(_v(a+n*side*(EUGENIA_HW-.04),y0+.6),_v(b+n*side*(EUGENIA_HW-.04),y1+.6),.08,1.2)
		var mesh := _emit(guard,"Eugenia_side_guard",mats.rail,true,true)
		mesh.visible=false
	var polygon := PackedVector2Array([a-n*EUGENIA_HW,a+n*EUGENIA_HW,b+n*EUGENIA_HW,b-n*EUGENIA_HW])
	bench_segs.append([a,b,y0,y1,EUGENIA_HW,false,polygon,0])
	# b37: no landing slabs. The approach walks (_eugenia_tie) carry the deck's grade onto the banks, flush at both ends.
	if terrain.has_method("falls_bench_register"): terrain.falls_bench_register(bench_segs)
	eugenia_report={"a":[a.x,y0,a.y],"b":[b.x,y1,b.y],"length_m":length,"grade":absf(y1-y0)/length,"width_m":EUGENIA_HW*2}
	print("EUGENIA_BRIDGE ",eugenia_report)

func _build_downtown_lights():
	# Batched, night-only bulbs keep draw calls constant on phones.
	var bulbs := MB.new()
	var wire := MB.new()
	# String lights on N Laurens. At the plaza there is no east wall for
	# 48 metres. Hang those ends from a carrier between the two corners.
	var carrier := Vector3.ZERO
	for station in range(-82, 94, 4):
		var v := float(station)
		var west := -25.1 if v < -30. else (-28. if v < -17. else -20.65)
		if v >= -5.5 and v <= 14.9: west = -23.2  # recessed glass atrium at 101 N Main
		var east := -9.0 if v < -18. else -8.45
		if v >= 30.:
			west = -19.25
			if v >= 62. and v <= 66.: east = -6.1
		var a := ONE.point(west, v)
		var b := ONE.point(east, v)
		var y := _height(a.lerp(b, .5)) + 6.75
		if v >= -18. and v <= 30.:
			var t := (v+18.)/48.
			y = lerpf(_height(ONE.point(east,-18.)), _height(ONE.point(east,30.)), t) + 7.25 - 2.8*t*(1.-t)
			var pin := _v(b, y)
			if carrier != Vector3.ZERO: wire.beam(carrier,pin,.034,.034)
			carrier = pin
		var previous := _v(a, y)
		var count := roundi(a.distance_to(b))
		for i in range(1, count+1):
			var t := float(i)/count
			var joint := _v(a.lerp(b,t), y-2.4*t*(1.-t))
			wire.beam(previous, joint, .019, .019)
			previous = joint
			if i < count: bulbs.bulb(joint-Vector3.UP*.053, Vector3(.05,.07,.05))
	# Warm miniature bulbs spiral around mature Main Street trunks. One mesh per 160 m, and none beyond 300 m: nobody sees them there.
	var trunks := {}
	var main_segments := []
	if terrain.get("world_json") is Dictionary:
		for road in terrain.world_json.get("roads",[]):
			if road.get("name","") not in ["Main Street","South Main Street","North Main Street"]: continue
			for i in road.pts.size()-1:
				main_segments.append([Vector2(road.pts[i][0],road.pts[i][1]),Vector2(road.pts[i+1][0],road.pts[i+1][1])])
	for p: Vector2 in terrain.tree_spots:
		if p.distance_to(Vector2(100,-600))>1300: continue
		var near := false
		for segment in main_segments:
			if Geometry2D.get_closest_point_to_segment(p,segment[0],segment[1]).distance_to(p)<18:
				near=true;break
		if not near: continue
		var y := _height(p)
		var cell := Vector2i((p/160.0).floor())
		if cell not in trunks: trunks[cell]=MB.new()
		var around: MB = trunks[cell]
		for i in 24:
			var a := i*TAU/8.0
			around.bulb(Vector3(p.x+cos(a)*.34,y+1.0+i*.14,p.y+sin(a)*.34),Vector3(.03,.034,.03))
	var lit := _mat(Color("ffe7af"),.65)
	lit.emission_enabled=true
	lit.emission=Color("ffd49a")
	lit.emission_energy_multiplier=2.0
	_emit(wire,"One_City_Plaza_overhead_wires",mats.rail,false,true)
	var lamps := [_emit(bulbs,"One_City_Plaza_night_lights",lit,false,true)]
	for cell in trunks: lamps.append(_emit(trunks[cell],"Main_Street_trunk_lights",lit,false,true,false))
	for lights: MeshInstance3D in lamps:
		lights.visibility_range_end = 420.0   # from the middle of the mesh: up to 113 m to its corner
		lights.add_to_group("night_only")
		lights.visible = false

# Sidewalk access down both banks beside the southern end of the Main Street arch.
# The west entrance clears the abutment; the east landing has a balustrade opening.
func _build_main_bridge_stairs() -> void:
	var T := _terrain_gd()
	if T == null or not terrain.has_method("bridge_deck_top"): return
	var dir: Vector2 = (T.S_MAIN_NORTH - T.S_MAIN_SOUTH).normalized()
	var across := Vector2(dir.y, -dir.x)
	var walk := MB.new()
	var walls := MB.new()
	var rails := MB.new()
	_rail_col = MB.new()
	_rail_pending = []
	for side in [-1.0, 1.0]:
		var along := 42.0 if side < 0 else MAIN_STAIR_ALONG
		var top: Vector2 = T.S_MAIN_SOUTH + dir * along + across * side * 24.0
		var join: Vector2 = T.S_MAIN_SOUTH + dir * along + across * side * 17.0
		var bottom: Vector2 = T.S_MAIN_SOUTH + dir * (65.0 if side < 0 else 78.0) + across * side * (30.0 if side < 0 else 29.0)
		var upper_y: float = T.s_main_bridge_grade(join).x + 0.195  # landing clears the sidewalk ribbon
		var lower_y: float = terrain.surface_y(bottom, true) + 0.16
		var steps := maxi(2, ceili((upper_y - lower_y) / 0.18))
		var half := steps / 2
		var axis := (top - bottom).normalized()
		var center := bottom.lerp(top, 0.5)
		var lo := center - axis * 1.0
		var hi := center + axis * 1.0
		var mid_y := lerpf(lower_y, upper_y, float(half) / steps)
		var points := [bottom, lo, hi, top, join]
		var heights := [lower_y, mid_y, mid_y, upper_y, upper_y]
		var counts := [half, 0, steps - half, 0]
		var flights := []
		if side > 0:
			# Stop the rise short of the turn. Both flat legs share one mitred edge,
			# so neither parapet crosses the other leg or the last few treads.
			points.insert(3, top - axis * 1.7)
			heights.insert(3, upper_y)
			counts.append(0)
		for k in counts.size():
			var a: Vector3 = falls.affine_inverse() * Vector3(points[k].x, 0, points[k].y)
			var b: Vector3 = falls.affine_inverse() * Vector3(points[k+1].x, 0, points[k+1].y)
			flights.append({"a": [a.x, a.z], "b": [b.x, b.z], "y0": heights[k] - falls.origin.y, "y1": heights[k+1] - falls.origin.y, "n": counts[k]})
		if side > 0:
			var miter := -(axis - across).orthogonal() / (1.0 - axis.dot(across))
			flights[3].miter_b = miter
			flights[4].miter_a = miter
			# The east-bank walk runs beneath the landing and the first 3.6 m
			# of the upper flight. Close the soffit and both ends of the opening.
			var soffit := mid_y - 0.24
			var run := hi.distance_to(points[3]) / float(steps - half)
			var bays := ceili(4.0 / run)
			flights[1].passage = Vector2(1, soffit)
			flights[2].passage = Vector2(bays, soffit)
			var end := hi + axis * (run * bays)
			var edge := axis.orthogonal() * 1.4
			walls.quad(_v(lo - edge, soffit), _v(lo + edge, soffit), _v(end + edge, soffit), _v(end - edge, soffit), Vector3.DOWN)
			for at: Vector2 in [lo, end]:
				var base := minf(_height(at - edge), _height(at + edge)) - 0.6
				walls.quad(_v(at - edge, base), _v(at + edge, base), _v(at + edge, soffit), _v(at - edge, soffit), _v(axis if at == lo else -axis, 0.0))
		var id := "main_bridge_eugenia_stairs" if side < 0 else "main_bridge_falls_tower_stairs"
		_tier_stairs({"id": id, "width": 2.8, "flights": flights}, walk, walls, rails)
		tier_report[id]["bottom"] = [bottom.x, lower_y, bottom.y]
		tier_report[id]["entrance"] = [join.x, upper_y, join.y]
	_emit(walk, "Main_Street_bridge_stair_treads", mats.concrete, true, true)
	_emit(walls, "Main_Street_bridge_stair_cheeks", mats.wallstone, true, true)
	_emit(rails, "Main_Street_bridge_stair_handrails", mats.rail, false, true)
	terrain.falls_bench_register(bench_segs)
