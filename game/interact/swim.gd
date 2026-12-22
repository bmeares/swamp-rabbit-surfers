# Swimming. Water volumes: the Reedy reaches (world.json river centerlines, 14 m ribbon, 2 m deep in the
# middle shoaling to the banks), the Falls Park lower pool (sampled from the
# authored water mesh), lakes (world.json water polygons + Furman Lake from lakes.json, 3 m deep,
# shelving 0.5 m per m from shore). No-swim: the cascade and the reach above the falls ("never above a
# drop"); swimming at the lip meets a pushback current stronger than a sprint stroke.
# Deeper than 1.2 m at or below the surface -> swim: buoyant at the surface, stroke 1.6 m/s (Shift 2.4,
# drains stamina), tread when idle, Ctrl dives briefly, climb out where the bank is under 1 m above the
# surface. Wheels wait at the bank (a parked marker) and come back on exit; 5 s of drips after.
extends Node

const RIVER_HALF := 7.0
const RIVER_DEPTH := 2.0
const RIVER_FLOW := 0.3        # m/s, gentle downstream drift
const LAKE_DEPTH := 3.0
const POOL_DEPTH := 2.5
const LIP_Z := 5.0             # local z at the lower end of the cascade; above it is a drop
const PUSH_FROM_Z := -4.0      # pushback current ramps up from here to the lip
const PUSH_V := 3.2            # > sprint stroke 2.4
const SWIM_DEPTH := 1.2
const STROKE := 1.6
const SPRINT := 2.4
const DRAIN := 1.0 / 8.0
const TURN := 120.0
const SUBMERGE := 1.25         # fallback (walk/idle clips): rider origin this far below the surface
# Codex's swim / tread / dive / climb_out clips are authored with the water plane at rider Y 0.
const DIVE_S := 1.4
const DIVE_M := 1.2
const BANK_MAX := 1.0
const DRIP_S := 5.0
const GRID := 64.0
# Falls pool: a rider swims only where the ground / rock under them is at least this far below the water surface, so granite
# ledges, boulders and shallows inside the pool volume stay walkable (probe_falls_pool_bank).
const POOL_MIN_DEPTH := 0.5
const PG_X0 := -62.0   # pool ground grids: the core's local frame, x -62..62, z -40..40
const PG_Z0 := -40.0
const PG_NX := 125     # terrain vertices, 1 m
const PG_NZ := 81
const PG_RS := 0.5     # granite (boulders) raster cell

var ix: Node
var swimming := false
var surface := 0.0
var entries := 0
var exits := 0
var last_dry := Vector3.ZERO
var saved_mode := ""
var marker: Node3D
var splash_missing := false
var _segs := []                # [a, b, surf_a, surf_b]
var _seg_grid := {}            # Vector2i -> Array[int]
var _dsegs := []               # b39 fixup: the river segments under the no-swim drop zone (still_water_at only)
var _dseg_grid := {}
var _lakes := []               # [PackedVector2Array, Rect2, surface]
var _falls := Transform3D()
var _falls_inv := Transform3D()
var _has_falls := false
var _pool_profile: Array[Vector4] = []  # each water slice: local z, y, left x, right x
var _pg_terrain := PackedFloat32Array()  # core ground y on its 1 m vertex grid (local frame)
var _pg_rock := PackedFloat32Array()     # top of the granite boulders on a 0.5 m raster (-INF: none)
var _dive_t := 0.0
var _clip_t := 0.0
var _ledge := Vector3.ZERO

func bind():
	var w: Node3D = ix.world
	_segs.clear(); _seg_grid.clear(); _lakes.clear(); _dsegs.clear(); _dseg_grid.clear()
	_has_falls = w.falls != null or w.landmarks.has("falls_park")
	_falls = w.falls if w.falls != null else (w.landmarks.falls_park.transform if w.landmarks.has("falls_park") else Transform3D())
	_falls_inv = _falls.affine_inverse()
	_load_pool_profile()
	for line in ix.main.wj.river:
		for i in line.size() - 1:
			var a := Vector2(line[i][0], line[i][1])
			var b := Vector2(line[i + 1][0], line[i + 1][1])
			if _drop(a) or _drop(b) or _in_falls(a) or _in_falls(b):  # the pool is its own volume
				if not (_in_falls(a) and _in_falls(b)):  # the reach above the falls: water to stand in, never to swim in
					_dsegs.append([a, b, w.terrain.height(a.x, a.y) + w.Y.river, w.terrain.height(b.x, b.y) + w.Y.river])
					var dr := Rect2(a, Vector2.ZERO).expand(b).grow(RIVER_HALF)
					for gx in range(floori(dr.position.x / GRID), floori(dr.end.x / GRID) + 1):
						for gz in range(floori(dr.position.y / GRID), floori(dr.end.y / GRID) + 1):
							_dseg_grid.get_or_add(Vector2i(gx, gz), []).append(_dsegs.size() - 1)
				continue
			# b40 HERO: the drawn river is flat across (world_builder.RIVER_FLAT): swim on its level, not the bed's
			var ya: float = w.river_level(a, b - a) if w.has_method("river_level") else w.terrain.height(a.x, a.y)
			var yb: float = w.river_level(b, b - a) if w.has_method("river_level") else w.terrain.height(b.x, b.y)
			_segs.append([a, b, ya + w.Y.river, yb + w.Y.river])
			var r := Rect2(a, Vector2.ZERO).expand(b).grow(RIVER_HALF)
			for gx in range(floori(r.position.x / GRID), floori(r.end.x / GRID) + 1):
				for gz in range(floori(r.position.y / GRID), floori(r.end.y / GRID) + 1):
					_seg_grid.get_or_add(Vector2i(gx, gz), []).append(_segs.size() - 1)
	var polys := []
	for p in ix.main.wj.water:
		var pv := PackedVector2Array()
		pv.resize(p.size())
		for i in p.size():
			pv[i] = Vector2(p[i][0], p[i][1])
		polys.append(pv)
	var extra: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://interact/lakes.json"))
	for l in extra.lakes:  # Furman Lake: not in world.json (OSM); drawn here with the world's water material
		var pts := PackedVector2Array()
		pts.resize(l.pts.size())
		for i in l.pts.size():
			pts[i] = Vector2(l.pts[i][0], l.pts[i][1])
		polys.append(pts)
		_lake_mesh(pts)
	for pts: PackedVector2Array in polys:
		if pts.size() < 3 or _in_falls(pts[0]):
			continue
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		_lakes.append([pts, r, w.terrain.lake_level(pts)])

func _lake_mesh(pts: PackedVector2Array):
	var lake_y: float = ix.world.terrain.lake_level(pts)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	for i in Geometry2D.triangulate_polygon(pts):
		st.add_vertex(Vector3(pts[i].x, lake_y, pts[i].y))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = ix.world._water_mat()
	mi.name = "interact_lake"
	ix.world.add_child(mi)

func _local(at: Vector2) -> Vector3:
	return _falls_inv * Vector3(at.x, _falls.origin.y, at.y)

func _in_falls(at: Vector2) -> bool:
	var l := _local(at)
	return _has_falls and absf(l.x) < 62.0 and absf(l.z) < 40.0

# The cascade and the reach just above it (falls-local +Z is upstream).
func _drop(at: Vector2) -> bool:
	var l := _local(at)
	return _has_falls and absf(l.x) < 60.0 and l.z > LIP_Z and l.z < 160.0

func _load_pool_profile() -> void:
	_pool_profile.clear()
	if not _has_falls:
		return
	var scene: PackedScene = load("res://assets/v3/falls_core.glb")
	if scene == null:
		return
	var model: Node3D = scene.instantiate()
	var water: MeshInstance3D = model.find_child("water", true, false)
	if water == null or water.mesh == null:
		model.free()
		return
	var rows := {}
	for vertex: Vector3 in water.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var p: Vector3 = water.transform * vertex  # water is a direct child of the imported core root
		var key := roundi(p.z * 4.0)  # 0.25 m along the authored strip
		if not rows.has(key):
			rows[key] = Vector4(p.z, p.y, p.x, p.x)
		else:
			var row: Vector4 = rows[key]
			row.z = minf(row.z, p.x)
			row.w = maxf(row.w, p.x)
			rows[key] = row
	_pool_profile.assign(rows.values())
	_pool_profile.sort_custom(func(a: Vector4, b: Vector4): return a.x < b.x)
	_load_pool_ground(model)
	model.free()

# The core's ground under the pool volume: the terrain mesh's vertex heights (1 m grid) and the granite boulders' tops.
func _load_pool_ground(model: Node3D) -> void:
	_pg_terrain = PackedFloat32Array()
	_pg_terrain.resize(PG_NX * PG_NZ)
	_pg_terrain.fill(-INF)
	_pg_rock = PackedFloat32Array()
	var terr: MeshInstance3D = model.find_child("falls_park_terrain", true, false)
	if terr != null and terr.mesh != null:
		for si in terr.mesh.get_surface_count():
			for vertex: Vector3 in terr.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				var p: Vector3 = terr.transform * vertex
				var i := roundi(p.x - PG_X0)
				var j := roundi(p.z - PG_Z0)
				if i >= 0 and i < PG_NX and j >= 0 and j < PG_NZ:
					_pg_terrain[j * PG_NX + i] = maxf(_pg_terrain[j * PG_NX + i], p.y)
	var gran: MeshInstance3D = model.find_child("granite_ledges", true, false)
	if gran != null and gran.mesh != null:
		var rn := int(124.0 / PG_RS) + 1
		var rm := int(80.0 / PG_RS) + 1
		_pg_rock.resize(rn * rm)
		_pg_rock.fill(-INF)
		for si in gran.mesh.get_surface_count():
			var arrays := gran.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var ix_a = arrays[Mesh.ARRAY_INDEX]
			var idx: PackedInt32Array = ix_a if ix_a is PackedInt32Array and not ix_a.is_empty() else PackedInt32Array(range(v.size()))
			for t in range(0, idx.size() - 2, 3):
				var a: Vector3 = gran.transform * v[idx[t]]
				var b: Vector3 = gran.transform * v[idx[t + 1]]
				var c: Vector3 = gran.transform * v[idx[t + 2]]
				var den := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
				if absf(den) < 1e-6:
					continue
				var i0 := maxi(0, floori((minf(a.x, minf(b.x, c.x)) - PG_X0) / PG_RS))
				var i1 := mini(rn - 1, ceili((maxf(a.x, maxf(b.x, c.x)) - PG_X0) / PG_RS))
				var j0 := maxi(0, floori((minf(a.z, minf(b.z, c.z)) - PG_Z0) / PG_RS))
				var j1 := mini(rm - 1, ceili((maxf(a.z, maxf(b.z, c.z)) - PG_Z0) / PG_RS))
				for j in range(j0, j1 + 1):
					for i in range(i0, i1 + 1):
						var px := PG_X0 + (float(i) + 0.5) * PG_RS - PG_RS * 0.5
						var pz := PG_Z0 + (float(j) + 0.5) * PG_RS - PG_RS * 0.5
						var l1 := ((b.z - c.z) * (px - c.x) + (c.x - b.x) * (pz - c.z)) / den
						var l2 := ((c.z - a.z) * (px - c.x) + (a.x - c.x) * (pz - c.z)) / den
						var l3 := 1.0 - l1 - l2
						if l1 < -0.02 or l2 < -0.02 or l3 < -0.02:
							continue
						_pg_rock[j * rn + i] = maxf(_pg_rock[j * rn + i], l1 * a.y + l2 * b.y + l3 * c.y)

# Ground y under a core-local point (terrain, or a boulder top): -INF outside the core.
func pool_ground_local(x: float, z: float) -> float:
	if _pg_terrain.is_empty():
		return -INF
	var u := x - PG_X0
	var w := z - PG_Z0
	if u < 0.0 or w < 0.0 or u > PG_NX - 1 or w > PG_NZ - 1:
		return -INF
	var i := mini(int(u), PG_NX - 2)
	var j := mini(int(w), PG_NZ - 2)
	var fu := u - i
	var fw := w - j
	var q00 := _pg_terrain[j * PG_NX + i]
	var q10 := _pg_terrain[j * PG_NX + i + 1]
	var q01 := _pg_terrain[(j + 1) * PG_NX + i]
	var q11 := _pg_terrain[(j + 1) * PG_NX + i + 1]
	# the highest corner of the cell wins over the bilinear blend where a ledge edge cuts the cell (never call a ledge wet)
	var g := maxf(lerpf(lerpf(q00, q10, fu), lerpf(q01, q11, fu), fw), maxf(maxf(q00, q10), maxf(q01, q11)) - 0.3)
	if not _pg_rock.is_empty():
		var rn := int(124.0 / PG_RS) + 1
		var ri := clampi(roundi(u / PG_RS), 0, rn - 1)
		var rj := clampi(roundi(w / PG_RS), 0, int(80.0 / PG_RS))
		g = maxf(g, _pg_rock[rj * rn + ri])
	return g

func _pool_slice(local: Vector3) -> Vector4:
	if _pool_profile.size() < 2 or local.z < _pool_profile[0].x or local.z > _pool_profile[-1].x:
		return Vector4(INF, INF, INF, -INF)
	var lo := 0
	var hi := _pool_profile.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _pool_profile[mid].x <= local.z:
			lo = mid
		else:
			hi = mid
	var a: Vector4 = _pool_profile[lo]
	var b: Vector4 = _pool_profile[hi]
	var row := a.lerp(b, (local.z - a.x) / maxf(b.x - a.x, 0.00001))
	return row if local.x >= row.z and local.x <= row.w else Vector4(INF, INF, INF, -INF)

# {depth, surface, current (Vector2 m/s), kind: none|river|lake|pool|drop}
func water_at(at: Vector2) -> Dictionary:
	var none := {"depth": 0.0, "surface": -INF, "current": Vector2.ZERO, "kind": "none"}
	if _segs.is_empty() and ix and ix.world == null:  # b36: headless Interact starts disabled (never bound): bind on first query
		ix._bind()
	if _has_falls:
		var l := _local(at)
		var pool := _pool_slice(l)
		if is_finite(pool.y):
			if l.z >= LIP_Z:
				none.kind = "drop"
				return none
			var down := _falls.basis * Vector3.FORWARD  # -Z local = downstream
			var push := clampf((l.z - PUSH_FROM_Z) / (LIP_Z - PUSH_FROM_Z), 0.0, 1.0) * PUSH_V
			var shore := minf(l.x - pool.z, pool.w - l.x)
			var wet := pool.y - pool_ground_local(l.x, l.z)  # water over the ground / boulder under this spot (no grid: swim as before)
			if wet < POOL_MIN_DEPTH:  # a granite ledge, boulder or shallow inside the pool volume: walkable, not swimmable
				shore = 0.0
			return {"depth": POOL_DEPTH * clampf(shore / 3.0, 0.0, 1.0), "surface": (_falls * Vector3(0, pool.y, 0)).y,
				"current": Vector2(down.x, down.z).normalized() * push, "kind": "pool"}
		if _drop(at):
			none.kind = "drop"
			return none
	var best := RIVER_HALF
	var hit := {}
	for i in _seg_grid.get(Vector2i((at / GRID).floor()), []):
		var s: Array = _segs[i]
		var q := Geometry2D.get_closest_point_to_segment(at, s[0], s[1])
		var d := q.distance_to(at)
		if d < best:
			best = d
			var u := q.distance_to(s[0]) / maxf(s[0].distance_to(s[1]), 0.01)
			var dir: Vector2 = (s[1] - s[0]).normalized() * (1.0 if s[2] >= s[3] else -1.0)
			hit = {"depth": RIVER_DEPTH * (1.0 - pow(d / RIVER_HALF, 2.0)), "surface": lerpf(s[2], s[3], u), "current": dir * RIVER_FLOW, "kind": "river"}
	if hit:
		return hit
	for lk in _lakes:
		if lk[1].has_point(at) and Geometry2D.is_point_in_polygon(at, lk[0]):
			var edge := INF
			var pts: PackedVector2Array = lk[0]
			for i in pts.size():
				edge = minf(edge, Geometry2D.get_closest_point_to_segment(at, pts[i], pts[(i + 1) % pts.size()]).distance_to(at))
			return {"depth": minf(LAKE_DEPTH, edge * 0.5), "surface": lk[2], "current": Vector2.ZERO, "kind": "lake"}
	return none

# b39 fixup: water_at() for "is this spot in the water", not "can I swim here" (world_builder._wet_at for spawns and
# fast travel, content._dry for NPCs). water_at() reports the cascade and the Reedy's reach above the falls as "drop"
# with no depth, so the swim logic never enters them; here they get their real water: the cascade from the falls water
# mesh over its granite (kind "cascade"), the reach from the river centerline like any other reach (kind "reach"). Banks,
# lawns and decks in the drop zone stay "drop" / shallow. Never use this for swimming.
func still_water_at(at: Vector2) -> Dictionary:
	var q := water_at(at)
	if q.kind != "drop":
		return q
	if _in_falls(at):
		var l := _local(at)
		var pool := _pool_slice(l)
		if not is_finite(pool.y):
			return q
		var g := pool_ground_local(l.x, l.z)
		return {"depth": maxf(0.0, pool.y - g) if is_finite(g) else POOL_DEPTH, "surface": (_falls * Vector3(0, pool.y, 0)).y,
			"current": Vector2.ZERO, "kind": "cascade"}
	var best := RIVER_HALF
	var hit := {}
	for i in _dseg_grid.get(Vector2i((at / GRID).floor()), []):
		var s: Array = _dsegs[i]
		var c := Geometry2D.get_closest_point_to_segment(at, s[0], s[1])
		var d := c.distance_to(at)
		if d < best:
			best = d
			var u := c.distance_to(s[0]) / maxf(s[0].distance_to(s[1]), 0.01)
			hit = {"depth": RIVER_DEPTH * (1.0 - pow(d / RIVER_HALF, 2.0)), "surface": lerpf(s[2], s[3], u), "current": Vector2.ZERO, "kind": "reach"}
	return hit if hit else q

# Clip length (non-looping transitions) or the fallback when the rider has no such clip.
func _len(c: String, fallback: float) -> float:
	var p: CharacterBody3D = ix.p
	if ix.clip(c, "") == "":
		return fallback
	var a: Animation = p.rider_anim.get_animation(c)
	a.loop_mode = Animation.LOOP_NONE  # player.gd loops every clip but `jump`; climb_out / dive play once
	return a.length

func tick(dt: float):
	var p: CharacterBody3D = ix.p
	if p.party_stats.get("duck_derby", false):  # Duck Derby: the rider's body is a floating duck, never a swimmer (no lip push-back)
		if swimming: _exit(p.global_position, false)
		return
	if _clip_t > 0.0:  # climbing out: the clip lifts the pelvis to the ledge, then the root steps onto it
		_clip_t -= dt
		if _clip_t <= 0.0:
			p.global_position = _ledge
			p.hold_clip = ""
			p.parked = false
			_wheels_back()
		return
	if not swimming:
		if p.parked or p.mode == "plane" or ix.glide.active:
			return
		var q := water_at(ix.xz(p.global_position))
		if q.depth > SWIM_DEPTH and p.global_position.y < q.surface + 0.4:
			_enter(q)
		elif p.is_on_floor():
			last_dry = p.global_position
		return
	var here: Vector2 = ix.xz(p.global_position)
	var q := water_at(here)
	if q.kind in ["none", "drop"] or p.global_position.y > q.surface + 1.0:  # teleported / map travel out of the water (b36: or up onto a bridge deck over it)
		_exit(p.global_position, false)
		return
	surface = q.surface
	if q.kind == "pool" and q.depth < SWIM_DEPTH * 0.5:  # standing over a granite ledge / boulder / shallow (teleported, drifted): on foot
		var gy: float = ix.ground_y(here, q.surface + LEDGE_MAX + 1.5)
		if gy > q.surface - 1.0:
			_exit(Vector3(here.x, gy + 0.05, here.y), false)
			return
	var throttle: float = p._iax("move_back", "move_forward")
	var steer: float = p._iax("move_right", "move_left") * preload("res://player/feel_prefs.gd").turn_sensitivity()
	var sprint: bool = p._ip("sprint") and throttle > 0.1 and p.stamina > 0.0 and p.sprint_ready()
	p.sprinting = sprint
	p.stamina = clampf(p.stamina + (-DRAIN if sprint else p.STAMINA_REGEN * 0.5 * p.regen_mult * p.gear_regen) * dt / p.stamina_rings, 0.0, 1.0)
	p.speed = move_toward(p.speed, throttle * (SPRINT if sprint else STROKE) * (1.0 if throttle >= 0.0 else 0.5), 3.0 * dt)
	p.rotation.y += deg_to_rad(TURN) * steer * dt
	if p._ijp("dive") and _dive_t <= 0.0:
		_dive_t = _len("water/dive", DIVE_S)
	_dive_t = maxf(0.0, _dive_t - dt)
	var fwd := -p.global_transform.basis.z
	var next: Vector2 = here + (Vector2(fwd.x, fwd.z) * p.speed + q.current) * dt
	# world-content round (Bennett: "the player must be able to leave the water quickly and easily"): swimming toward
	# any bank or wall, the first dry spot within EXIT_REACH ahead is taken: stepped onto when it is under BANK_MAX
	# above the water, climbed onto (the climb_out clip, a ledge grab) up to LEDGE_MAX; Jump climbs out at the nearest
	# dry spot round you at once. Higher walls hold you in the water (never through them).
	if p._ip("jump"):
		var ex := exit_spot(here, q.surface, Vector2.ZERO)
		if ex != Vector3.INF:
			_exit(ex, ex.y - q.surface > BANK_MAX * 0.5)
			return
	var qn := water_at(next)
	if qn.depth < SWIM_DEPTH or (throttle > 0.1 and _wall_ahead(here, Vector2(fwd.x, fwd.z), q.surface)):
		if qn.kind == "drop":
			next = here + q.current * dt  # the lip: only the current moves you, back downstream
			p.speed = 0.0
		else:
			var ex := exit_spot(here, q.surface, Vector2(fwd.x, fwd.z)) if throttle > 0.1 else Vector3.INF
			if ex != Vector3.INF:
				_exit(ex, ex.y - q.surface > BANK_MAX * 0.5)
				return
			if qn.depth < SWIM_DEPTH * 0.5 and throttle > 0.1:
				pass  # wading up a gentle shelf: keep going (the next frame's step leaves the water)
			else:
				next = here  # a wall higher than LEDGE_MAX (or backing into the shallows): hold on
	var bob := sin(Time.get_ticks_msec() * 0.003) * 0.04
	var dive := sin(PI * (1.0 - _dive_t / DIVE_S)) * DIVE_M if _dive_t > 0.0 else 0.0
	var sub := 0.0 if ix.clip("water/swim", "") != "" else SUBMERGE
	if ix.clip("water/dive", "") != "":
		dive = 0.0  # the clip carries the dive motion
	p.global_position = Vector3(next.x, q.surface - sub + bob - dive, next.y)
	p.velocity = Vector3(next.x - here.x, 0.0, next.y - here.y) / maxf(dt, 1e-4)
	p.hold_clip = ix.clip("water/dive", ix.clip("water/swim", "walk")) if _dive_t > 0.0 else (ix.clip("water/swim", "walk") if absf(p.speed) > 0.2 else ix.clip("water/tread", "idle"))
	p._follow_cam(dt, Vector3(0, 2.5, 6.5))

const LEDGE_MAX := 2.6   # m above the water a ledge grab still reaches
const EXIT_REACH := 3.2  # m ahead (or round you, on Jump) searched for a dry spot

# The first dry, walkable spot ahead (dir) or round you (dir ZERO) within EXIT_REACH: its ground (physics ray: the bank,
# the falls model, a deck) at most LEDGE_MAX over the water, the spot not under water, clear to stand (a capsule test).
# Vector3.INF when there is none.
func exit_spot(here: Vector2, surf: float, dir: Vector2) -> Vector3:
	var dirs: Array = [dir, dir.rotated(-PI/6), dir.rotated(PI/6), dir.rotated(-PI/3), dir.rotated(PI/3)] if dir != Vector2.ZERO else range(24).map(func(k): return Vector2.from_angle(k * TAU / 24.0))
	var best := Vector3.INF
	for d: Vector2 in dirs:
		for r in [0.5, 0.9, 1.3, 1.8, 2.4, EXIT_REACH]:
			var at: Vector2 = here + d * r
			var qa := water_at(at)
			if qa.depth >= SWIM_DEPTH * 0.8 and qa.kind != "none":
				continue
			var g: float = ix.ground_y(at, surf + LEDGE_MAX + 1.5)
			if g - surf > LEDGE_MAX or g < surf - 1.0:
				break
			# Test exactly the location we sampled: nudging past it could place feet in a wall.
			var spot := Vector3(at.x, g + 0.05, at.y)
			if not _clear(spot):
				continue
			if best == Vector3.INF or Vector2(spot.x, spot.z).distance_to(here) < Vector2(best.x, best.z).distance_to(here):
				best = spot
			break

	return best

func _wall_ahead(here: Vector2, dir: Vector2, surf: float) -> bool:  # a wall / bank face within 0.8 m at the water line
	var p: CharacterBody3D = ix.p
	if dir.length_squared() < 0.01 or not is_finite(surf) or not is_finite(here.x) or not is_finite(here.y):
		return false
	var q := PhysicsRayQueryParameters3D.create(Vector3(here.x, surf + 0.3, here.y), Vector3(here.x + dir.x * 0.8, surf + 0.3, here.y + dir.y * 0.8))
	q.exclude = [p.get_rid()]
	return not p.get_world_3d().direct_space_state.intersect_ray(q).is_empty()

func _clear(at: Vector3) -> bool:  # the rider's capsule fits standing there
	var p: CharacterBody3D = ix.p
	var sh := CapsuleShape3D.new()
	sh.radius = 0.3
	sh.height = 1.6
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
	q.exclude = [p.get_rid()]
	return p.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _enter(q: Dictionary):
	var p: CharacterBody3D = ix.p
	swimming = true
	entries += 1
	surface = q.surface
	p.parked = true
	p.sprinting = false
	if p.mode != "walk":  # wheels stay at the bank
		saved_mode = p.mode
		marker = _parked_marker(p.mode, last_dry if last_dry != Vector3.ZERO else p.global_position)
		p.mode = "walk"
	p.speed = minf(absf(p.speed), STROKE)
	_dive_t = DIVE_S * 0.6 if p.velocity.y < -6.0 else 0.0  # jumped in from height: go under briefly
	var at := Vector3(p.global_position.x, q.surface + 0.02, p.global_position.z)
	_splash(at)
	if not ix.play("splash", at):
		splash_missing = true

func _exit(at: Vector3, climb: bool):
	var p: CharacterBody3D = ix.p
	swimming = false
	exits += 1
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.hold_clip = ""
	p.sprinting = false
	p.parked = false
	p.global_position = at
	if climb and ix.clip("climb_out", "") != "":  # hold at the water edge while the clip climbs the ledge
		_clip_t = _len("climb_out", 0.0)
		_ledge = at
		p.global_position = Vector3(at.x, surface, at.z) - Vector3(-p.global_transform.basis.z.x, 0, -p.global_transform.basis.z.z) * 0.4
		p.parked = true
		p.hold_clip = "climb_out"
	else:
		_wheels_back()
	var drip: GPUParticles3D = ix.particles(Color(0.75, 0.85, 0.95, 0.6), 24, 0.6, 0.04, Vector3(0, -9.8, 0), 20.0, Vector2(0.0, 0.3), Vector3(0.25, 0.6, 0.15))
	drip.name = "interact_drip"
	drip.position = Vector3(0, 1.0, 0)
	p.add_child(drip)
	get_tree().create_timer(DRIP_S).timeout.connect(func(): if is_instance_valid(drip): drip.queue_free())

func _wheels_back():
	if saved_mode != "":
		ix.p.mode = saved_mode  # ponytail: wheels come back wherever you climb out
		saved_mode = ""
	if is_instance_valid(marker):
		marker.queue_free()

func _parked_marker(mode: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "interact_parked_" + mode
	var path: String = ix.p.VEHICLE % mode if ResourceLoader.exists(ix.p.VEHICLE % mode) else ix.p.VEHICLE_V1 % mode
	if ResourceLoader.exists(path):
		n.add_child(load(path).instantiate())
	var l := Label3D.new()
	l.text = "Your %s" % mode
	l.position.y = 1.6
	l.visibility_range_end = 60.0
	preload("res://content/content.gd").style_tag(l)  # the menus' small caps on a warm backing card
	n.add_child(l)
	ix.world.add_child(n)
	n.global_position = at
	return n

# Splash burst + an expanding ring decal on the water.
func _splash(at: Vector3):
	var sp: GPUParticles3D = ix.particles(Color(0.9, 0.95, 1.0, 0.7), 40, 0.9, 0.12, Vector3(0, -9.8, 0), 35.0, Vector2(2.0, 4.5))
	sp.one_shot = true
	sp.explosiveness = 0.9
	ix.world.add_child(sp)
	sp.global_position = at
	var ring := Decal.new()
	ring.texture_albedo = _ring_tex()
	ring.size = Vector3(1.0, 1.0, 1.0)
	ring.modulate = Color(1, 1, 1, 0.8)
	ix.world.add_child(ring)
	ring.global_position = at
	var tw := ring.create_tween().set_parallel()
	tw.tween_property(ring, "size", Vector3(5.0, 1.0, 5.0), 1.6)
	tw.tween_property(ring, "modulate:a", 0.0, 1.6)
	tw.chain().tween_callback(ring.queue_free)
	get_tree().create_timer(2.0).timeout.connect(sp.queue_free)

static var _ring: ImageTexture
static func _ring_tex() -> ImageTexture:
	if _ring == null:
		var im := Image.create(64, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var r := Vector2(x - 31.5, y - 31.5).length() / 31.5
				im.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - absf(r - 0.85) * 12.0, 0.0, 1.0)))
		_ring = ImageTexture.create_from_image(im)
	return _ring
