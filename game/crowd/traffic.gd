# Light ambient road traffic: Codex sedan / small_suv / pickup / delivery_van (+ LOD1) on the world.json
# streets, right-hand lane, speed by road class capped at 13 m/s (ponytail: class table, not the streets
# layer's speed_mph, which world.json drops), Main St downtown at a 3..5 m/s crawl in one lane each way.
# Stop 2 s at intersections and before trail crossings, never on roads that run along the trail or through
# parks, yield to the player / trolley / pedicabs / crowd agents ahead (stop within 6 m), honk once after
# 3 s of a player standing in the lane. Density by time and place; closures from an `Events` autoload.
# World-content round (Bennett: "busy roads need far more cars, and cars get sound"): the arterials (ARTERIALS: Augusta
# St, Church St, Academy St, Laurens Rd, Pleasantburg Dr, Wade Hampton Blvd, Poinsett Hwy) get their own cars on top of
# the ring budget, ART_PER_KM by the length of them inside the ring (4-8x the other streets' density, check_crowd);
# downtown cars stop behind the crosswalk at every junction (DT_STOP m before it, longer while someone waits to cross);
# the nearest cars within 40 m roll and hum (the Greenlink roll loop, pitched by speed, and an octave-down engine hum,
# on the Vehicle bus: no horns).
extends Node3D

const GEO = preload("res://crowd/geo.gd")
const CATALOG = "res://assets/v2/vehicles/ambient_vehicle_catalog.json"
const BUDGET := {"High": 20, "Low": 8}
const ARTERIALS := ["Augusta Street", "Augusta Road", "Church Street", "Academy Street", "Laurens Road", "Pleasantburg Drive", "Wade Hampton Boulevard", "Poinsett Highway"]
const ART_PER_KM := 24.0         # cars per km of arterial (both directions) at the busiest hour (~5x the other streets)
const ART_CAP := {"High": 32, "Low": 12}
const DT_STOP := 8.0             # m before a downtown junction: behind its crosswalk
const DOWNTOWN := 1500.0
const AUDIO_CARS := 6            # the nearest cars heard
const AUDIO_R := 40.0
const RING := 300.0
const SPAWN_MIN := 150.0
const V := {"residential": 11.0, "unclassified": 10.0, "living_street": 5.0, "tertiary": 13.0, "secondary": 13.0, "primary": 13.0, "trunk": 13.0}
const ROAD_W := {"trunk": 12.0, "primary": 10.0, "secondary": 9.0, "tertiary": 8.0, "residential": 6.0, "unclassified": 6.0, "living_street": 5.0}  # world_builder.ROAD_W
const MAIN := ["North Main Street", "South Main Street"]
const PAINTS := [Color8(65, 96, 137), Color8(145, 58, 43), Color8(190, 196, 202), Color8(38, 40, 44), Color8(232, 232, 226), Color8(74, 92, 70)]
const SHADER = preload("res://crowd/car_paint.gdshader")

signal honk(car: Dictionary)

var crowd: Node
var roads := []       # {line, cls, main}
var adj := {}         # vertex key -> Array[[road, vertex]]
var inter := {}       # road -> PackedFloat32Array: s of intersections (stop 2 s)
var _bad := {}        # road -> true when it runs along the trail or through a park (lazy)
var _tcross := {}     # road -> PackedFloat32Array: s where it crosses a trail (lazy)
var models := {}      # name -> [glb, lod1, wheel radius, default paint]
var cars: Array[Dictionary] = []
var pool := {}
var honks := 0
var _census_t := 0.0
var _frame := 0
var rng := RandomNumberGenerator.new()
var main_near := false
var art_roads := PackedInt32Array()  # indices of the arterial roads
var art_m := 0.0                    # arterial length inside the ring at the last census (m)
var _voices := []                   # [roll, hum] AudioStreamPlayer3D pairs, moved onto the nearest cars
var _audio_t := 0.0

static func vkey(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))

func setup():
	rng.seed = 7
	var ms: Vector3 = crowd.main.lm.get("main_street", Vector3.ZERO)
	for r in crowd.main.wj.roads:
		if not V.has(r["class"]):
			continue  # no cars on motorways (grade separated), cycleways or pedestrian streets
		var l := GEO.line(r.pts)
		var is_main: bool = r.get("name", "") in MAIN and l.pts[0].distance_to(Vector2(ms.x, ms.z)) < 1500.0  # world_builder is_main
		var nm: String = r.get("name", "")
		var art: bool = r["class"] in ["trunk", "primary", "secondary"] and ARTERIALS.any(func(a): return nm.ends_with(a))
		roads.append({"line": l, "cls": r["class"], "main": is_main, "art": art, "down": l.pts[l.pts.size() / 2].distance_to(Vector2(ms.x, ms.z)) < DOWNTOWN})
		if art:
			art_roads.append(roads.size() - 1)
		var ri := roads.size() - 1
		for vi in l.pts.size():
			var k := vkey(l.pts[vi])
			if not adj.has(k): adj[k] = []
			adj[k].append([ri, vi])
	for ri in roads.size():
		var l: Dictionary = roads[ri].line
		var out := PackedFloat32Array()
		for vi in l.pts.size():
			var e: Array = adj[vkey(l.pts[vi])]
			var interior: bool = vi > 0 and vi < l.pts.size() - 1
			if e.size() >= 3 or (e.size() == 2 and (interior or e.any(func(x): return x[1] > 0 and x[1] < roads[x[0]].line.pts.size() - 1))):
				out.append(l.cum[vi])
		inter[ri] = out
	crowd.lines.road = roads.map(func(r): return r.line)
	crowd.grid.road = crowd._index(crowd.lines.road)
	var cat = JSON.parse_string(FileAccess.get_file_as_string(CATALOG)) if FileAccess.file_exists(CATALOG) else {"modules": []}
	for m in cat.modules:
		var p: String = "res://" + m.path.trim_prefix("game/")
		if ResourceLoader.exists(p):
			var d: Array = m.metadata.get("paint_default_srgb", [190, 196, 202])
			models[m.name] = [p, "res://" + m.get("lod1", {}).get("asset", "").trim_prefix("game/"), float(m.metadata.get("wheel_radius_m", 0.34)), Color8(d[0], d[1], d[2])]

# Busy-ness of roads: mornings and evenings, downtown evenings, none 02:00..05:00.
static func busy(h: float, downtown: bool) -> float:
	if h >= 2.0 and h < 5.0: return 0.0
	if (h >= 7.0 and h < 9.0) or (h >= 16.0 and h < 19.0): return 1.0
	if h >= 19.0 and h < 22.0: return 0.9 if downtown else 0.5
	if h >= 9.0 and h < 16.0: return 0.6
	return 0.3 if h >= 5.0 and h < 7.0 else 0.15

func bad(ri: int) -> bool:
	if _bad.has(ri): return _bad[ri]
	var l: Dictionary = roads[ri].line
	var near := 0
	var n := 0
	var s := 0.0
	while s <= l.len:  # samples every 5 m within 5 m of a trail chain
		var p := GEO.at(l, s)
		n += 1
		var e: PackedInt32Array = crowd.grid.trail.get(crowd._cell(p), PackedInt32Array())
		for k in range(0, e.size(), 2):
			var tl: Dictionary = crowd.lines.trail[e[k]]
			if p.distance_to(Geometry2D.get_closest_point_to_segment(p, tl.pts[e[k + 1]], tl.pts[e[k + 1] + 1])) < 5.0:
				near += 1
				break
		s += 5.0
	var mid := GEO.at(l, l.len / 2)
	var in_park: bool = crowd.places.get("parks", []).any(func(pk): return not pk.get("rings", []).is_empty() and Vector2(pk.c[0], pk.c[1]).distance_to(mid) < 2500.0 \
		and Geometry2D.is_point_in_polygon(mid, PackedVector2Array(pk.rings[0].map(func(q): return Vector2(q[0], q[1])))))
	_bad[ri] = in_park or near > maxi(2, n / 4)
	return _bad[ri]

func tcross(ri: int) -> PackedFloat32Array:
	if _tcross.has(ri): return _tcross[ri]
	var l: Dictionary = roads[ri].line
	var out := PackedFloat32Array()
	for i in l.pts.size() - 1:
		var e: PackedInt32Array = crowd.grid.trail.get(crowd._cell(l.pts[i]), PackedInt32Array())
		for k in range(0, e.size(), 2):
			var tl: Dictionary = crowd.lines.trail[e[k]]
			var x = Geometry2D.segment_intersects_segment(l.pts[i], l.pts[i + 1], tl.pts[e[k + 1]], tl.pts[e[k + 1] + 1])
			if x != null:
				out.append(l.cum[i] + l.pts[i].distance_to(x))
	out.sort()
	_tcross[ri] = out
	return out

func _closed(p: Vector2) -> bool:  # Events autoload (not written yet): road_closed(xz) during Fall for Greenville
	var ev := get_node_or_null("/root/Events")
	return ev != null and ev.has_method("road_closed") and ev.road_closed(p)

func census(fill: bool, pos: Vector2):
	var c: Dictionary = crowd.clock()
	var ms: Vector3 = crowd.main.lm.get("main_street", Vector3.ZERO)
	var downtown := pos.distance_to(Vector2(ms.x, ms.z)) < 1200.0
	var area := 1.0 if downtown else (0.6 if not crowd.hood(pos).is_empty() else 0.8)
	var want := roundi(BUDGET[crowd.quality] * busy(c.hour, downtown) * area)
	# the arterials' own cars: their length inside the ring x ART_PER_KM x how busy the hour is
	art_m = 0.0
	var art_segs := []  # [road, s0, s1] of the arterial pieces inside the ring
	for ri in art_roads:
		var l: Dictionary = roads[ri].line
		for i in l.pts.size() - 1:
			var m: Vector2 = (l.pts[i] + l.pts[i + 1]) * 0.5
			if m.distance_squared_to(pos) < RING * RING:
				art_m += l.pts[i].distance_to(l.pts[i + 1])
				art_segs.append([ri, l.cum[i], l.cum[i + 1]])
	var want_art := mini(ART_CAP[crowd.quality], roundi(art_m / 1000.0 * ART_PER_KM * busy(c.hour, true)))
	var n_art := cars.filter(func(o): return roads[o.ri].art).size()
	for car in cars.duplicate():
		var is_art: bool = roads[car.ri].art
		var over: bool = (n_art > want_art) if is_art else (cars.size() - n_art > want)
		if car.xz.distance_to(pos) > RING + 30.0 or (over and (fill or car.xz.distance_to(pos) > 80.0)):
			if is_art:
				n_art -= 1
			_drop(car)
	var art_tries := 60 if fill else 4
	var art_total := 0.0
	for e in art_segs:
		art_total += e[2] - e[1]
	while n_art < want_art and art_tries > 0 and not art_segs.is_empty():
		art_tries -= 1
		var pick := rng.randf() * art_total  # uniform along the arterial length in the ring
		var e: Array = art_segs[0]
		for sg in art_segs:
			e = sg
			pick -= sg[2] - sg[1]
			if pick <= 0.0:
				break
		var ri: int = e[0]
		var l: Dictionary = roads[ri].line
		var s: float = rng.randf_range(e[1], e[2])
		var xz := GEO.at(l, s)
		var dd := xz.distance_to(pos)
		if dd > RING or (not fill and dd < SPAWN_MIN) or _closed(xz) or bad(ri):
			continue
		if cars.any(func(o): return o.xz.distance_to(xz) < 10.0) or Array(tcross(ri)).any(func(sx): return absf(sx - s) < 8.0):
			continue
		_spawn(ri, s, xz)
		n_art += 1
	var cells: Array = crowd._cells("road", pos, 0.0 if fill else SPAWN_MIN)
	var main_cells := cells.filter(_has_main)
	var tries := 80 if fill else 3
	while cars.size() - n_art < want and tries > 0 and not cells.is_empty():
		tries -= 1
		var pick: Vector2i = main_cells[rng.randi() % main_cells.size()] if not main_cells.is_empty() and rng.randf() < 0.35 else cells[rng.randi() % cells.size()]
		var e: PackedInt32Array = crowd.grid.road[pick]
		var k := (rng.randi() % (e.size() / 2)) * 2
		var ri := e[k]
		var r: Dictionary = roads[ri]
		if bad(ri) or (r.cls == "residential" and rng.randf() < 0.6): continue
		var s: float = r.line.cum[e[k + 1]] + rng.randf() * (r.line.cum[e[k + 1] + 1] - r.line.cum[e[k + 1]])
		var xz := GEO.at(r.line, s)
		if xz.distance_to(pos) > RING or (not fill and xz.distance_to(pos) < SPAWN_MIN) or _closed(xz): continue
		if cars.any(func(o): return o.xz.distance_to(xz) < 12.0): continue
		if Array(tcross(ri)).any(func(sx): return absf(sx - s) < 8.0): continue
		if r.art:
			continue  # the arterials have their own budget above
		_spawn(ri, s, xz)

func _spawn(ri: int, s: float, xz: Vector2):
	var names := models.keys()
	var car := {"ri": ri, "s": s, "dir": 1 if rng.randf() < 0.5 else -1, "v": 0.0, "stop": -1.0, "pause": 0.0, "xz": xz, "yaw": 0.0,
		"model": names[rng.randi() % names.size()] if not names.is_empty() else "", "paint": PAINTS[rng.randi() % PAINTS.size()],
		"node": null, "blocked": 0.0, "honked": false, "wheel": 0.0, "target": 0.0, "id": rng.randi()}
	_enter(car, ri)
	car.v = car.v0
	cars.append(car)

func _has_main(cl: Vector2i) -> bool:
	var e: PackedInt32Array = crowd.grid.road[cl]
	for k in range(0, e.size(), 2):
		if roads[e[k]].main: return true
	return false

func _enter(car: Dictionary, ri: int):
	var r: Dictionary = roads[ri]
	car.ri = ri
	car.v0 = rng.randf_range(3.0, 5.0) if r.main else minf(13.0, V[r.cls]) * rng.randf_range(0.85, 1.0)
	car.lane = 1.8 if r.main else ROAD_W[r.cls] / 4.0

func _drop(car: Dictionary):
	if car.node:
		remove_child(car.node)
		if not pool.has(car.model): pool[car.model] = []
		pool[car.model].append(car.node)
	cars.erase(car)

func tick(dt: float, pos: Vector2):
	_census_t -= dt
	if _census_t <= 0.0:
		_census_t = 1.0
		census(false, pos)
	_frame += 1
	var obs := []  # [xz, is_player]
	obs.append([pos, true])
	if crowd.trolley and crowd.trolley.t.has("xz"): obs.append([crowd.trolley.t.xz, false])
	for cab in crowd.pedicab.cabs: obs.append([cab.xz, false])
	for car in cars: obs.append([car.xz, false])
	for a in crowd.agents:
		if a.kind == "sidewalk" or a.kind == "bike": obs.append([a.xz, false])
	if not Engine.is_editor_hint():
		_audio(dt, pos)
	for car in cars:  # perf round: cars out of sight (no node, > 170 m) drive at a third of the rate, three steps at once
		if car.node == null and car.xz.distance_squared_to(pos) > 28900.0:
			if (_frame + int(car.id)) % 3 == 0:
				_drive(car, dt * 3.0, obs)
		else:
			_drive(car, dt, obs)

func _drive(car: Dictionary, dt: float, obs: Array):
	var r: Dictionary = roads[car.ri]
	var l: Dictionary = r.line
	var f: Vector2 = GEO.tangent(l, car.s) * car.dir
	if (_frame + car.id) % 6 == 0:  # obstacle scan at 10 Hz per car
		var target: float = car.v0
		var by_player := false
		for o in obs:
			var d: Vector2 = o[0] - car.xz
			var fwd := d.dot(f)
			if fwd > 0.5 and fwd < 14.0 and absf(d.dot(GEO.right(f))) < 1.7:
				var lim: float = 0.0 if fwd < 6.0 else car.v0 * (fwd - 6.0) / 8.0
				if lim < target:
					target = lim
					by_player = o[1]
		car.target = target
		car.blocked = car.blocked + dt * 6.0 if by_player and target == 0.0 else 0.0
		if car.blocked > 3.0 and not car.honked:
			car.honked = true
			honks += 1
			pass  # horn removed (sound round: no traffic noise)
			honk.emit(car)
		if _closed(car.xz + f * 10.0):
			car.dir = -car.dir
	var target: float = car.target
	if car.pause > 0.0:
		car.pause -= dt
		target = 0.0
	else:
		var down: bool = r.down
		for sx in inter[car.ri]:
			var ahead: float = (sx - car.s) * car.dir
			if absf(car.stop - sx) <= 0.1:
				continue
			if down:  # behind the crosswalk: ease to a stop DT_STOP m short of the junction, then 2-4 s (more while people wait)
				if ahead > DT_STOP - 0.5 and ahead < DT_STOP + 22.0:
					target = minf(target, maxf(0.0, (ahead - DT_STOP) * 0.9))
				elif ahead > 0.0 and ahead <= DT_STOP - 0.5 and car.v < 1.5:
					car.stop = sx
					car.pause = rng.randf_range(2.0, 4.0) + (2.0 if _waiting(GEO.at(l, sx)) else 0.0)
					target = 0.0
			elif ahead > 0.0 and ahead < 3.0:
				car.stop = sx
				car.pause = 2.0
		for sx in tcross(car.ri):  # yield before the trail corridor
			var ahead: float = (sx - car.s) * car.dir
			if ahead > 4.0 and ahead < 7.0 and absf(car.stop - sx) > 0.1:
				car.stop = sx
				car.pause = 2.0
	car.v = move_toward(car.v, target, dt * (6.0 if target < car.v else 2.5))
	car.s += car.v * car.dir * dt
	if car.s < 0.0 or car.s > l.len:
		_next_road(car)
		r = roads[car.ri]
		l = r.line
	f = GEO.tangent(l, car.s) * car.dir
	car.xz = GEO.at(l, car.s) + GEO.right(f) * car.lane
	car.yaw = GEO.yaw(f)
	if car.xz.distance_to(crowd.player_xz()) < 160.0 or car.node:
		_visual(car, dt)

func _next_road(car: Dictionary):
	var l: Dictionary = roads[car.ri].line
	var end: Vector2 = l.pts[-1] if car.s > l.len else l.pts[0]
	var opts: Array = adj.get(vkey(end), []).filter(func(x): return x[0] != car.ri and not bad(x[0]))
	if opts.is_empty():
		car.dir = -car.dir  # dead end: U-turn
		car.s = clampf(car.s, 0.0, l.len)
		return
	var o: Array = opts[rng.randi() % opts.size()]
	var nl: Dictionary = roads[o[0]].line
	_enter(car, o[0])
	car.dir = 1 if o[1] == 0 else (-1 if o[1] == nl.pts.size() - 1 else (1 if rng.randf() < 0.5 else -1))
	car.s = nl.cum[o[1]]
	car.stop = car.s

func _visual(car: Dictionary, dt: float):
	if car.node == null:
		if car.model == "": return
		var arr: Array = pool.get(car.model, [])
		car.node = arr.pop_back() if not arr.is_empty() else _build(car.model)
		add_child(car.node)
		for m in car.node.get_meta("mats"):
			m.set_shader_parameter("paint", car.paint)
	var n: Node3D = car.node
	if car.xz.distance_squared_to(car.get("gxz", Vector2.INF)) > 1.0:  # ground re-sampled every metre (perf round)
		car.gxz = car.xz
		car.gy = crowd.main.ground(car.xz, false, false).y + 0.15  # the street ribbon's lift (world_builder Y.roads)
	n.position = Vector3(car.xz.x, car.gy, car.xz.y)  # main.ground: the street surface (ribbon lift incl.)
	n.rotation.y = car.yaw
	car.wheel += car.v * dt
	var rad: float = models[car.model][2]
	var dp: float = car.xz.distance_to(crowd.player_xz())
	if dp > 90.0:
		return  # wheels: not visible spinning this far
	var skels: Array = n.get_meta("skels")
	if skels.size() > 1:  # the LOD the player sees (LOD0 < 60 m)
		skels = [skels[0] if dp < 60.0 else skels[1]]
	for sk: Skeleton3D in skels:
		if not sk.has_meta("wheels"):  # bone indices, looked up once per skeleton
			sk.set_meta("wheels", PackedInt32Array(["wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R"].map(func(b): return sk.find_bone(b))))
		for i: int in sk.get_meta("wheels"):
			if i >= 0:
				sk.set_bone_pose_rotation(i, sk.get_bone_rest(i).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -car.wheel / rad))

func _build(model: String) -> Node3D:
	var root := Node3D.new()
	var mats := []
	var skels := []
	var md: Array = models[model]
	for i in 2:
		if not ResourceLoader.exists(md[i]): continue
		var g: Node3D = load(md[i]).instantiate()
		root.add_child(g)
		for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
			mi.visibility_range_begin = 0.0 if i == 0 else 60.0
			mi.visibility_range_end = 60.0 if i == 0 else RING + 30.0
			var src := mi.get_active_material(0) as BaseMaterial3D
			var m := ShaderMaterial.new()
			m.shader = SHADER
			if src:
				m.set_shader_parameter("albedo_tex", src.albedo_texture)
				m.set_shader_parameter("normal_tex", src.normal_texture)
				m.set_shader_parameter("orm_tex", src.roughness_texture)
			m.set_shader_parameter("emission_tex", TexAlias.tex("res://assets/v2/vehicles/ambient_vehicle_emissive.png"))
			m.set_shader_parameter("paint_mask", TexAlias.tex("res://assets/v2/vehicles/ambient_vehicle_paint_mask.png"))
			m.set_shader_parameter("paint_default", md[3])
			mi.material_override = m
			mats.append(m)
		skels.append_array(g.find_children("*", "Skeleton3D", true, false))
	root.set_meta("mats", mats)
	root.set_meta("skels", skels)
	return root

# Someone on foot within 7 m of a junction (the crosswalks round it): the car waits for them.
func _waiting(j: Vector2) -> bool:
	for a in crowd.agents:
		if a.kind in ["sidewalk", ""] and a.xz.distance_squared_to(j) < 49.0:
			return true
	return j.distance_squared_to(crowd.player_xz()) < 49.0

# The nearest cars within AUDIO_R: a rolling loop pitched by speed and a low engine hum, on the Vehicle bus (4 Hz).
func _audio(dt: float, pos: Vector2):
	_audio_t -= dt
	if _audio_t > 0.0:
		return
	_audio_t = 0.25
	var au := get_node_or_null("/root/Audio")
	if au == null or not au.has_method("stream"):
		return
	var roll: AudioStream = au.stream("bus_roll_loop")
	if roll == null:
		return
	if _voices.is_empty():
		for i in AUDIO_CARS:
			var pair := []
			for k in 2:
				var pl := AudioStreamPlayer3D.new()
				pl.name = "car_%s_%d" % ["roll" if k == 0 else "hum", i]
				pl.stream = roll
				pl.bus = "Vehicle"
				pl.unit_size = 5.0
				pl.max_distance = AUDIO_R
				pl.volume_db = -80.0
				pl.attenuation_filter_cutoff_hz = 3000.0 if k == 0 else 900.0
				add_child(pl)
				pair.append(pl)
			_voices.append(pair)
	var near := cars.filter(func(c): return c.node != null and c.xz.distance_squared_to(pos) < AUDIO_R * AUDIO_R)
	near.sort_custom(func(a, b): return a.xz.distance_squared_to(pos) < b.xz.distance_squared_to(pos))
	var g: float = au.gain("bus_roll_loop")
	for i in AUDIO_CARS:
		var pair: Array = _voices[i]
		var car = near[i] if i < near.size() else null
		for k in 2:
			var pl: AudioStreamPlayer3D = pair[k]
			if car == null:
				pl.volume_db = move_toward(pl.volume_db, -80.0, 12.0)
				if pl.volume_db <= -79.0 and pl.playing:
					pl.stop()
				continue
			var v: float = car.v
			pl.global_position = car.node.global_position + Vector3.UP * (0.4 if k == 0 else 0.8)
			var want: float = (g - 4.0 + linear_to_db(clampf(v / 12.0, 0.05, 1.0))) if k == 0 else (g - 7.0 + linear_to_db(clampf(0.35 + v / 20.0, 0.3, 1.0)))
			pl.pitch_scale = clampf(0.85 + v / 25.0, 0.8, 1.4) if k == 0 else clampf(0.42 + v / 60.0, 0.4, 0.7)
			pl.max_db = clampf(want, -24.0, 0.0)
			pl.volume_db = move_toward(pl.volume_db, want, 12.0)
			if not pl.playing:
				pl.play(randf() * maxf(roll.get_length() - 0.1, 0.0))

func on_main(car: Dictionary) -> bool:
	return roads[car.ri].main
