# Ambient population (DESIGN.md "Living city"): trail users on the SRT chains, pedestrians on the real
# sidewalks layer, cyclists on bike lanes, patio diners, families in parks. Agents are plain Dictionaries
# spawned and recycled inside a 250 m ring around the local player; within 120 m each borrows a pooled
# visual (NPC library LOD0 < 40 m, LOD1 40..120 m via visibility ranges), beyond it they are one MultiMesh
# of capsule cards. Children: traffic.gd (road cars), trolley.gd (Main St loop), pedicab.gd (Bike Taxi).
# Autoload `Crowd`; it polls main (me(), env, wj, ground, econ) like Audio does, so main needs no signals.
# ponytail: cosmetic and local to each peer (seeded per session, not synced); DESIGN.md wants the host to
# own crowds once multiplayer v2 returns.
extends Node3D

const GEO = preload("res://crowd/geo.gd")
const CONTENT = preload("res://content/content.gd")  # static npc_body(): the NPC library dresser
const PLAYER = preload("res://player/player.gd")      # WHEEL_R, rider paths
const ENV = preload("res://world/env.gd")

signal bell(agent: Dictionary)          # an overtaking cyclist rang ("On your left!")
signal said(text: String, at: Vector3)  # any speech bubble
signal waved(agent: Dictionary)

const RING := 250.0
const NEAR := 120.0          # pooled node inside, MultiMesh card beyond
const SPAWN_MIN := 130.0     # recycled agents reappear out of sight
const BUDGET := {"High": 72, "Low": 30}
const SHARE := {"trail": 0.45, "sidewalk": 0.25, "bike": 0.1, "patio": 0.1, "park": 0.1}
const MIX := {"walker": 35, "jogger": 20, "cyclist": 17, "ebike": 8, "skater": 8, "dog": 7, "stroller": 3, "trishaw": 2}
const SPEED := {"walker": [1.2, 1.45], "ped": [1.2, 1.45], "jogger": [2.6, 3.0], "cyclist": [5.0, 7.0], "ebike": [7.0, 7.0],
	"skater": [3.8, 4.2], "dog": [1.1, 1.3], "stroller": [1.0, 1.2], "trishaw": [3.2, 3.6], "parent": [0.8, 1.0], "kid": [1.0, 1.6]}
const LANE := {"trail": 1.2, "sidewalk": 0.35, "bike": 1.0}   # m right of the line (trail ribbon 4 m, sidewalk 1.5 m)
const LANE_FAST := 0.7                                           # wheels ride nearer the trail center
const SURF_Y := {"trail": 0.2, "sidewalk": 0.16, "bike": 0.15, "": 0.0}
const WHEELED := ["cyclist", "ebike", "trishaw", "skater"]
const NPC_TYPES := ["walker", "ped", "dog", "stroller", "diner", "parent", "kid", "table"]
const BODIES := ["slim", "average", "athletic", "sturdy"]
const RIDER := "res://assets/v2/rider/rider_%s.glb"
const VEH := "res://assets/v2/vehicles/%s.glb"
const DOG := "res://assets/v2/wildlife/dog%s.glb"
const PROP := "res://assets/v2/props/%s.glb"
const HANDS := Vector3(0, 1.0, -0.42)   # walker's hands, rider/NPC rest space (ponytail: eyeballed)
const CROSS_CLASSES := ["primary", "secondary", "tertiary", "residential", "unclassified", "living_street", "trunk"]
const CELL := 64.0
const HIP := 0.58            # NPC sit clip: male hip over a 0.46 m stool (assets-src/npc/README.md)
const GREET := ["Morning!", "Hey there!", "Nice day for it!", "Howdy!", "Evening!"]

var main: Node
var player: Node3D
var enabled := true
var quality := "High"
var lines := {}        # kind -> Array[line]   (trail, sidewalk, bike)
var grid := {}         # kind -> {Vector2i: PackedInt32Array [line, vertex, ...]}
var crossings := {}    # "kind:i" -> PackedFloat32Array of s where the line crosses a road
var road_grid := {}    # Vector2i -> Array of [a, b] road segments (CROSS_CLASSES)
var furniture_grid := {} # Vector2i -> Array of [XZ, half-width] for sidewalk clearance
var places := {}
var profiles := {}
var rides := {}        # data/npc/rides.json
var npc_by_id := {}
var patios := []       # [xz, patio marker?] restaurants + ambient food
var agents: Array[Dictionary] = []
var pool := {}         # visual type -> Array[Node3D] (out of the tree)
var cards: MultiMeshInstance3D
var bubbles := []      # [Label3D, agent or null, t_end]
var bubble_pool: Array[Label3D] = []
var traffic: Node3D
var trolley: Node3D
var pedicab: Node3D
var rng := RandomNumberGenerator.new()
var _uid := 0
var _census_t := 0.0
var _chat_t := 20.0
var _hood_cache := {}
var inst_per_frame := 2      # glb instantiations per physics frame (pool warms up over a few frames)
var _tick := 0
var stats := {"logic_us": [], "inst_us": 0, "built": 0, "bells": 0, "waves": 0, "bell_waves": 0, "chats": 0}
var fixed := {}              # checks: {"hour", "day", "season"} override the clock

func _ready():
	name = "Crowd"
	rng.seed = 20260924

func _main() -> Node:
	if main and is_instance_valid(main):
		return main
	var m := get_tree().current_scene
	if m == null or not m.has_method("me"):
		m = null
		for c in get_tree().root.get_children():
			if c.has_method("me") and "wj" in c:
				m = c
	if m and not m.get("dedicated") and m.get("wj") is Dictionary and not m.wj.is_empty():
		main = m
		_load()
	return main

# --- data -----------------------------------------------------------------------------------------

func _load():
	var w: Dictionary = main.wj
	quality = "Low" if ENV.load_quality() == "Low" or OS.has_feature("mobile") or RenderingServer.get_current_rendering_method() == "gl_compatibility" else "High"  # as world_builder's density
	places = JSON.parse_string(FileAccess.get_file_as_string("res://data/places.json"))
	profiles = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/profiles.json"))
	for n in JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs:
		npc_by_id[n.id] = n
	# rides.json: tools/osm copies data/npc/rides.json into game/data/content (CONTENT list); ../data is the dev fallback.
	for p in ["res://data/content/rides.json", ProjectSettings.globalize_path("res://").path_join("../data/npc/rides.json")]:
		if FileAccess.file_exists(p):
			rides = JSON.parse_string(FileAccess.get_file_as_string(p))
			break
	lines.trail = w.trail.map(func(l): return GEO.line(l))  # SRT + city trails as world_builder chains them
	lines.sidewalk = w.get("sidewalks", []).map(func(l): return GEO.line(l))
	lines.bike = []
	for l in places.get("bike_lanes", []):  # tools/osm exports the EXISTING non-sharrow lanes, projected
		lines.bike.append(GEO.line(l))
	var bl = JSON.parse_string(FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../data/geo/bike_lanes.geojson"))) \
		if lines.bike.is_empty() and FileAccess.file_exists(ProjectSettings.globalize_path("res://").path_join("../data/geo/bike_lanes.geojson")) else null
	if bl is Dictionary:  # older places.json without bike_lanes: read ../data (dev tree only)
		for f in bl.features:
			if f.properties.get("status") != "EXISTING" or f.properties.get("bike_type") == "SHARROW":
				continue
			var parts: Array = [f.geometry.coordinates] if f.geometry.type == "LineString" else f.geometry.coordinates
			for part in parts:
				lines.bike.append(GEO.line(part.map(func(c): return GEO.tm(c[1], c[0]))))
	for r in w.roads:
		if r["class"] == "cycleway":
			lines.bike.append(GEO.line(r.pts))
		if r["class"] in CROSS_CLASSES:
			for i in r.pts.size() - 1:
				var a := Vector2(r.pts[i][0], r.pts[i][1])
				var b := Vector2(r.pts[i + 1][0], r.pts[i + 1][1])
				var seen := {}
				for k in int(a.distance_to(b) / 32.0) + 2:
					var c := _cell(a.lerp(b, minf(1.0, k * 32.0 / maxf(a.distance_to(b), 0.01))))
					if not seen.has(c):
						seen[c] = true
						if not road_grid.has(c): road_grid[c] = []
						road_grid[c].append([a, b])
	for kind in lines:
		grid[kind] = _index(lines[kind])
	# Patio spots [xz, table set?, yaw]: a restaurant's `patio` marker, else the nearest sidewalk within 12 m
	# with a >= 4 m straight run (table 1.6 m off its centerline, building side); else diners on stools.
	for rid in places.restaurants:
		var q: Array = places.restaurants[rid]
		var patio: Vector3 = main.anchor(rid, "patio", Vector3.INF) if main.has_method("anchor") else Vector3.INF
		patios.append(_patio(Vector2(q[0], q[1])) if patio == Vector3.INF else [Vector2(patio.x, patio.z), true, 0.0])
	for f in places.get("ambient_food", []):
		patios.append(_patio(Vector2(f.xz[0], f.xz[1])))
	var img := Image.create(16, 48, false, Image.FORMAT_RGBA8)  # capsule silhouette card
	for y in 48:
		for x in 16:
			var q := Vector2(x + 0.5, clampf(y + 0.5, 8.0, 40.0))
			img.set_pixel(x, y, Color(1, 1, 1, 1.0 if q.distance_to(Vector2(8, clampf(y + 0.5, 8.0, 40.0))) < 7.5 else 0.0))
	var m := StandardMaterial3D.new()
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	m.billboard_keep_scale = true
	var q := QuadMesh.new()
	q.size = Vector2(0.6, 1.75)
	q.center_offset = Vector3(0, 0.875, 0)
	q.material = m
	cards = MultiMeshInstance3D.new()  # ponytail: flat colored capsule cards until real impostors exist
	cards.multimesh = MultiMesh.new()
	cards.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	cards.multimesh.use_colors = true
	cards.multimesh.mesh = q
	cards.multimesh.instance_count = BUDGET.High + 8
	cards.multimesh.visible_instance_count = 0
	cards.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cards)
	traffic = load("res://crowd/traffic.gd").new()
	trolley = load("res://crowd/trolley.gd").new()
	pedicab = load("res://crowd/pedicab.gd").new()
	for c in [traffic, trolley, pedicab]:
		c.crowd = self
		add_child(c)
		c.setup()

func _patio(r: Vector2) -> Array:
	var best := [r, false, 0.0]
	var bd := 12.0
	var e: PackedInt32Array = grid.sidewalk.get(_cell(r), PackedInt32Array())
	for k in range(0, e.size(), 2):
		var l: Dictionary = lines.sidewalk[e[k]]
		var a: Vector2 = l.pts[e[k + 1]]
		var b: Vector2 = l.pts[e[k + 1] + 1]
		var c := Geometry2D.get_closest_point_to_segment(r, a, b)
		if a.distance_to(b) >= 4.0 and c.distance_to(r) < bd:
			bd = c.distance_to(r)
			var t := (b - a).normalized()
			best = [c + (r - c).normalized() * 1.6, true, GEO.yaw(t)]
	return best

func _cell(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.y / CELL))

func _index(ls: Array) -> Dictionary:
	var g := {}
	for li in ls.size():
		var pts: PackedVector2Array = ls[li].pts
		for vi in pts.size() - 1:
			var c := _cell(pts[vi])
			if not g.has(c): g[c] = PackedInt32Array()
			g[c].append(li)
			g[c].append(vi)
	return g

# s positions where line `li` of `kind` crosses a road centerline (lazy, cached).
func _crossings(kind: String, li: int) -> PackedFloat32Array:
	var key := "%s:%d" % [kind, li]
	if crossings.has(key):
		return crossings[key]
	var l: Dictionary = lines[kind][li]
	var out := PackedFloat32Array()
	for i in l.pts.size() - 1:
		var a: Vector2 = l.pts[i]
		var b: Vector2 = l.pts[i + 1]
		for s in road_grid.get(_cell(a), []) + (road_grid.get(_cell(b), []) if _cell(a) != _cell(b) else []):
			var x = Geometry2D.segment_intersects_segment(a, b, s[0], s[1])
			if x != null:
				var sx: float = l.cum[i] + a.distance_to(x)
				if out.is_empty() or absf(out[-1] - sx) > 5.0:
					out.append(sx)
	out.sort()
	crossings[key] = out
	return out

# Neighborhood profile at p (places.json polygons, 128 m cache); {} outside all of them.
func hood(p: Vector2) -> Dictionary:
	var c := Vector2i(floori(p.x / 128.0), floori(p.y / 128.0))
	if not _hood_cache.has(c):
		_hood_cache[c] = {}
		for np in places.get("neighborhoods", []):
			if np.rings.is_empty() or Vector2(np.c[0], np.c[1]).distance_to(p) > 4000:
				continue
			if Geometry2D.is_point_in_polygon(p, PackedVector2Array(np.rings[0].map(func(q): return Vector2(q[0], q[1])))):
				_hood_cache[c] = profiles.get(np.key, {"display_name": np.name})
				break
	return _hood_cache[c]

# ponytail: profiles have no sociability field; a banner/character that mentions waving or neighbors,
# or sidewalks on both sides, reads as friendlier.
func sociability(prof: Dictionary) -> float:
	var t := (str(prof.get("banner", "")) + str(prof.get("character", ""))).to_lower()
	return 1.0 + (1.0 if "wave" in t or "neighbor" in t else 0.0) + (0.5 if prof.get("sidewalks") == "both" else 0.0)

# --- clock ----------------------------------------------------------------------------------------

func clock() -> Dictionary:
	if not fixed.is_empty():
		return fixed
	var e = main.get("env") if main else null
	return {"hour": e.hour, "day": e.day, "season": e.season} if e else {"hour": 18.5, "day": 0, "season": "fall"}

static func _in(h: float, a: float, b: float) -> bool:
	return h >= a and h < b

# 0..1 busy-ness of a category at hour h on game day d (d % 7 in {5, 6} = weekend).
static func busy(cat: String, h: float, d: int, season: String, downtown := true) -> float:
	var wk := d % 7 in [5, 6]
	var v := 0.0
	if _in(h, 1, 5):
		v = 0.03  # near-empty
	elif cat == "trail":
		v = 1.0 if wk and _in(h, 7, 11) else (0.9 if _in(h, 17, 20) else (0.6 if _in(h, 7, 11) else (0.65 if wk and _in(h, 11, 17) else
			(0.5 if _in(h, 11, 17) else (0.3 if _in(h, 5, 7) or _in(h, 20, 22) else 0.1)))))
	elif cat == "sidewalk":
		v = (1.0 if _in(h, 17, 22) else (0.7 if _in(h, 11, 14) else (0.5 if _in(h, 7, 17) else 0.25))) * (1.0 if downtown else 0.5)
	elif cat == "patio":
		v = 1.0 if _in(h, 17, 21.5) else (0.8 if _in(h, 11.5, 14) else (0.4 if wk and _in(h, 9, 11.5) else (0.25 if _in(h, 8, 22.5) else 0.0)))
	elif cat == "park":
		v = (1.0 if wk else 0.8) if _in(h, 9, 19) else (0.3 if _in(h, 7, 9) or _in(h, 19, 20.5) else 0.0)
	elif cat == "bike":
		v = 0.8 if _in(h, 7, 9) or _in(h, 16.5, 19) else (0.5 if _in(h, 9, 16.5) else (0.3 if _in(h, 19, 22) else 0.05))
	return v * {"winter": 0.55, "summer": 0.85}.get(season, 1.0)  # fewer in winter, most in spring/fall

func budget() -> int:
	return BUDGET[quality]

static func far_update_stride(ticks: int) -> int:
	return maxi(1, roundi(float(ticks) / 30.0))

# --- main loop ------------------------------------------------------------------------------------

func _physics_process(dt: float):
	if not enabled or _main() == null:
		return
	var p: Node3D = main.me()
	if p != player:
		player = p
		clear()
	if player == null:
		return
	var t0 := Time.get_ticks_usec()
	var inst0: int = stats.inst_us
	_census_t -= dt
	if _census_t <= 0.0:
		_census_t = 0.5
		census(false)
	var t1 := Time.get_ticks_usec()
	var pos := Vector2(player.global_position.x, player.global_position.z)
	var by_line := {}  # line key (int) -> agents on it
	for a in agents:
		if a.kind != "":
			var k: int = _line_key(a)
			if not by_line.has(k): by_line[k] = []
			by_line[k].append(a)
	var n_inst := inst_per_frame
	var fine_radius: float = minf(NEAR, maxf(0.0, float(main.detail_radius_m)))
	var far := 0
	_tick += 1
	var far_stride := far_update_stride(Engine.physics_ticks_per_second)
	for a in agents:
		# Agents drawn as distant cards move at 30 Hz at both physics tiers.
		var far_a: bool = a.node == null and float(a.get("dp", 0.0)) > NEAR + 10.0
		if not far_a or (_tick + int(a.id)) % far_stride == 0:
			var sdt: float = dt * far_stride if far_a else dt
			if a.kind != "":
				_move_line(a, by_line[_line_key(a)], sdt, pos)
			else:
				_move_free(a, sdt)
			if not far_a:
				_social(a, sdt, pos)
		var d: float = a.xz.distance_to(pos)
		a.dp = d
		if d < fine_radius and a.node == null and (n_inst > 0 or not pool.get(a.type, []).is_empty()):
			if pool.get(a.type, []).is_empty():
				n_inst -= 1
			_take(a)
		elif (fine_radius < 1.0 or d >= fine_radius + 10.0) and a.node != null:
			_give(a)
		# the ground under the agent: re-sampled once it has moved 0.75 m (perf round: a terrain sample per agent per
		# frame); trail: through the Springer tunnel
		if a.xz.distance_squared_to(a.get("gxz", Vector2.INF)) > 0.5625:
			a.gxz = a.xz
			a.gy = main.ground(a.xz, a.kind == "trail", a.kind == "").y + SURF_Y[a.kind]  # on a line: its own ribbon's lift (cheaper than a surface search)
		var y: float = a.gy + a.get("lift", 0.0)  # a.gy: the drawn surface under the agent (ribbon lift incl.)
		if a.node:
			a.node.position = Vector3(a.xz.x, y, a.xz.y)
			a.node.rotation.y = a.yaw
			_pose(a, dt, d)
		elif far < cards.multimesh.instance_count:
			cards.multimesh.set_instance_transform(far, Transform3D(Basis.from_scale(Vector3(1.8 if a.type in WHEELED else 1.0, 0.7 if a.type == "kid" else 1.0, 1)), Vector3(a.xz.x, y, a.xz.y)))
			cards.multimesh.set_instance_color(far, a.col)
			far += 1
	cards.multimesh.visible_instance_count = far
	var t2 := Time.get_ticks_usec()
	_bubble_tick(dt)
	traffic.tick(dt, pos)
	var t3 := Time.get_ticks_usec()
	trolley.tick(dt, pos)
	pedicab.tick(dt, pos)
	var t4 := Time.get_ticks_usec()
	var sc: Dictionary = stats.get_or_add("sect_us", {})  # per-section time (checks: check_world's frame proxy)
	sc.census = sc.get("census", 0) + t1 - t0
	sc.agents = sc.get("agents", 0) + t2 - t1 - (stats.inst_us - inst0)
	sc.traffic = sc.get("traffic", 0) + t3 - t2
	sc.trolley_cabs = sc.get("trolley_cabs", 0) + t4 - t3
	sc.frames = sc.get("frames", 0) + 1
	PerfTelemetry.add(&"crowd_census", t1 - t0)
	PerfTelemetry.add(&"crowd_agents", t2 - t1 - (stats.inst_us - inst0))
	PerfTelemetry.add(&"crowd_inst", stats.inst_us - inst0)
	PerfTelemetry.add(&"traffic", t3 - t2)
	PerfTelemetry.add(&"trolley_cabs", t4 - t3)
	var us: int = Time.get_ticks_usec() - t0 - (stats.inst_us - inst0)
	stats.logic_us.append(us)
	if stats.logic_us.size() > 240:
		stats.logic_us.remove_at(0)

# Spawn / recycle to the time-of-day target. fill = true places everyone at once anywhere in the ring
# (teleports, checks); otherwise a few per census, beyond SPAWN_MIN so nobody pops in view.
func census(fill: bool):
	var pos := Vector2(player.global_position.x, player.global_position.z)
	for a in agents.duplicate():
		if a.xz.distance_to(pos) > RING + 20.0 and a.parent == null:
			despawn(a)
	var want := targets(pos)
	for cat in want:
		var have := agents.filter(func(a): return a.cat == cat)
		have.sort_custom(func(a, b): return a.xz.distance_squared_to(pos) > b.xz.distance_squared_to(pos))
		var extra: int = have.size() - int(want[cat])
		for a in have:
			if extra <= 0: break
			if a.parent == null and (fill or a.xz.distance_to(pos) > NEAR * 0.6):
				extra -= 1 + agents.filter(func(k): return is_same(k.parent, a)).size()
				despawn(a)
		var tries := 60 if fill else 4
		while agents.filter(func(a): return a.cat == cat).size() < int(want[cat]) and tries > 0:
			tries -= 1
			spawn(cat, pos, 0.0 if fill else SPAWN_MIN)

# Desired agents per category near pos: budget split by SHARE over the categories that exist here.
func targets(pos: Vector2) -> Dictionary:
	var c := clock()
	var dt_near: bool = main.lm.has("main_street") and pos.distance_to(Vector2(main.lm.main_street.x, main.lm.main_street.z)) < 900.0
	var avail := {}
	for kind in ["trail", "sidewalk", "bike"]:
		avail[kind] = 1.0 if not _cells(kind, pos, 0.0).is_empty() else 0.0
	avail.patio = 1.0 if patios.any(func(q): return q[0].distance_to(pos) < RING) else 0.0
	avail.park = 1.0 if not _parks(pos).is_empty() else 0.0
	var tot := 0.0
	for k in SHARE: tot += SHARE[k] * avail[k]
	var out := {}
	var local_activity := 1.15 if dt_near else (1.10 if avail.trail > 0.0 else 1.0)
	for k in SHARE:
		out[k] = roundi(budget() * SHARE[k] * avail[k] / maxf(tot, 0.01) * busy(k, c.hour, int(c.day), c.season, dt_near) * local_activity)
	return out

func _cells(kind: String, pos: Vector2, rmin: float) -> Array:
	var out := []
	var c0 := _cell(pos)
	var r := ceili(RING / CELL)
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var c := c0 + Vector2i(dx, dz)
			var d := (Vector2(c) * CELL + Vector2.ONE * CELL / 2).distance_to(pos)
			if grid[kind].has(c) and d < RING + CELL * 0.7 and d > rmin - CELL * 0.7:
				out.append(c)
	return out

func _parks(pos: Vector2) -> Array:
	return places.get("parks", []).filter(func(pk): return pk.has("rings") and not pk.rings.is_empty() and Vector2(pk.c[0], pk.c[1]).distance_to(pos) < RING + 300.0 \
		and _park_spot(pk, pos, 0.0) != Vector2.INF)

func _park_spot(pk: Dictionary, pos: Vector2, rmin: float) -> Vector2:
	var ring := PackedVector2Array(pk.rings[0].map(func(q): return Vector2(q[0], q[1])))
	for i in 12:
		var q := pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(rmin, RING)
		if Geometry2D.is_point_in_polygon(q, ring):
			return q
	var c := Vector2(pk.c[0], pk.c[1])
	return c if c.distance_to(pos) < RING and c.distance_to(pos) >= rmin and Geometry2D.is_point_in_polygon(c, ring) else Vector2.INF

func _agent(type: String, cat: String, xz: Vector2) -> Dictionary:
	_uid += 1
	var sp: Array = SPEED.get(type, [0.0, 0.0])
	var a := {"id": _uid, "type": type, "cat": cat, "kind": "", "li": -1, "s": 0.0, "dir": 1, "v0": rng.randf_range(sp[0], sp[1]), "v": 0.0,
		"lane": 0.0, "shift": 0.0, "pause": 0.0, "cross": -1.0, "xz": xz, "yaw": rng.randf() * TAU, "node": null, "parent": null,
		"col": Color.from_hsv(rng.randf(), 0.5, 0.8), "greeted": false, "rang": {}, "hold": "", "hold_t": 0.0, "coast": false, "t": rng.randf_range(2, 6),
		"home": xz, "goal": xz, "wheel": 0.0, "aside": 0.0, "blocked": 0.0,
		"turn_left": 0.0, "turn_from": 0.0, "corner_left": 0.0,
		"corner_from": xz, "furniture_off": 0.0}
	a.v = a.v0
	a.prof = hood(xz)
	agents.append(a)
	return a

func spawn(cat: String, pos: Vector2, rmin: float):
	if cat in ["trail", "sidewalk", "bike"]:
		var cells := _cells(cat, pos, rmin)
		if cells.is_empty():
			return
		for i in (14 if cat == "sidewalk" else 6):  # rejection sampling: sidewalk density by neighborhood profile
			var ent: PackedInt32Array = grid[cat][cells[rng.randi() % cells.size()]]
			var k := (rng.randi() % (ent.size() / 2)) * 2
			var l: Dictionary = lines[cat][ent[k]]
			# Tiny two-point corner fragments make a pedestrian pace and snap-turn
			# every few metres. Spawn on a route with a real walking destination.
			if cat == "sidewalk" and l.len < 15.0:
				continue
			var s: float = l.cum[ent[k + 1]] + rng.randf() * (l.cum[ent[k + 1] + 1] - l.cum[ent[k + 1]])
			var xz := GEO.at(l, s)
			if xz.distance_to(pos) > RING or xz.distance_to(pos) < rmin:
				continue
			if cat == "sidewalk" and rng.randf() > {"both": 1.0, "one": 0.6, "none": 0.0}.get(hood(xz).get("sidewalks", "one"), 0.6):
				continue
			var type := "ped" if cat == "sidewalk" else ("cyclist" if cat == "bike" else _pick_trail())
			var a := _agent(type, cat, xz)
			a.kind = cat
			a.li = ent[k]
			a.s = s
			a.dir = 1 if rng.randf() < 0.5 else -1
			a.lane = LANE[cat] * (LANE_FAST / LANE.trail if cat == "trail" and type in WHEELED else 1.0)
			return
	elif cat == "patio":
		var near := patios.filter(func(q): return q[0].distance_to(pos) < RING and q[0].distance_to(pos) >= rmin \
			and not (q[1] and agents.any(func(o): return o.type == "table" and o.home == q[0])))
		if near.is_empty(): return
		var q: Array = near[rng.randi() % near.size()]
		# a table set seats two (one agent, one pooled visual); no set: one diner on a stool near the door
		var a := _agent("table" if q[1] else "diner", cat, q[0] if q[1] else q[0] + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(3.0, 7.0))
		if q[1]: a.yaw = q[2]
		a.v0 = 0.0
		a.v = 0.0
	elif cat == "park":
		var pks := _parks(pos)
		if pks.is_empty(): return
		var at := Vector2.INF
		var pg: Vector3 = main.lm.get("unity_park_playground", Vector3.INF)  # playgrounds draw families
		if pg != Vector3.INF and Vector2(pg.x, pg.z).distance_to(pos) < RING and Vector2(pg.x, pg.z).distance_to(pos) >= rmin and rng.randf() < 0.6:
			at = Vector2(pg.x, pg.z) + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2, 14)
		else:
			at = _park_spot(pks[rng.randi() % pks.size()], pos, rmin)
		if at == Vector2.INF: return
		var par := _agent("parent", cat, at)
		for i in 1 + rng.randi() % 2:
			var kid := _agent("kid", cat, at + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3)))
			kid.parent = par

func _pick_trail() -> String:  # the type furthest below its MIX share (exact mix, no dice streaks)
	var n := {}
	var tot := 1
	for a in agents:
		if a.cat == "trail":
			n[a.type] = n.get(a.type, 0) + 1
			tot += 1
	var best := "walker"
	var gap := -INF
	for t in MIX:
		var g: float = MIX[t] / 100.0 * tot - n.get(t, 0)
		if g > gap:
			gap = g
			best = t
	return best

func despawn(a: Dictionary):
	if a.node:
		_give(a)
	for b in bubbles:
		if is_same(b[1], a): b[1] = null
	for i in agents.size():  # by identity (Array.erase compares Dictionaries field by field)
		if is_same(agents[i], a):
			agents.remove_at(i)
			break
	for k in agents.filter(func(k): return is_same(k.parent, a)):
		despawn(k)

func clear():
	for a in agents.duplicate():
		despawn(a)
	if cards: cards.multimesh.visible_instance_count = 0

# --- movement -------------------------------------------------------------------------------------

var _world: Node3D  # main's World (trail gates), bound on first use

func _ensure_furniture():
	if not furniture_grid.is_empty() or _world == null or not "props" in _world or _world.props.is_empty():
		return
	# The builder keeps prop transforms even while their streamed meshes are
	# absent. Index the fixed poles and planters once; a pedestrian only probes
	# its neighbouring 64 m cells while walking.
	var widths := {"lamp_post": 0.15, "lamp_post_main_st": 0.15, "lamp_post_cobra": 0.15,
		"traffic_signal": 0.18, "stop_sign": 0.16, "gallery_sign": 0.3,
		"sidewalk_planter": 0.55, "fire_hydrant": 0.23, "bike_rack": 0.6,
		"trash_can": 0.35, "trail_sign": 0.25}
	for id in widths:
		for xf: Transform3D in _world.props.get(id, []):
			var q := Vector2(xf.origin.x, xf.origin.z)
			furniture_grid.get_or_add(_cell(q), []).append([q, widths[id]])
	# Keep an empty-but-initialized sentinel if this map has no furniture.
	if furniture_grid.is_empty(): furniture_grid[Vector2i(2147483647, 2147483647)] = []

func _furniture_offset(a: Dictionary, at: Vector2, f: Vector2, off: float, dt: float) -> float:
	_ensure_furniture()
	var right := GEO.right(f)
	var target := 0.0
	var nearest := INF
	var c := _cell(at)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			for entry in furniture_grid.get(c + Vector2i(dx, dz), []):
				var rel: Vector2 = entry[0] - at
				var ahead := rel.dot(f)
				if ahead < -0.9 or ahead > 2.2: continue
				var lateral := rel.dot(right)
				var clear: float = float(entry[1]) + 0.6 # 0.4 m gap plus 0.2 m person radius
				if absf(lateral - (a.lane + a.shift)) >= clear or absf(ahead) >= nearest: continue
				var left := lateral - clear
				var right_off := lateral + clear
				var chosen := left if absf(left - off) <= absf(right_off - off) + 0.01 else right_off
				target = clampf(chosen, -0.7, 0.7) - off
				nearest = absf(ahead)
	a.furniture_off = move_toward(float(a.furniture_off), target, dt * 1.8)
	return a.furniture_off

func _next_sidewalk(a: Dictionary, end: Vector2, incoming: Vector2) -> bool:
	var seen := {}
	var c := _cell(end)
	var best := -INF
	var next_li := -1
	var next_dir := 1
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var entries: PackedInt32Array = grid.sidewalk.get(c + Vector2i(dx, dz), PackedInt32Array())
			for i in range(0, entries.size(), 2):
				var li: int = entries[i]
				if li == a.li or seen.has(li): continue
				seen[li] = true
				var l: Dictionary = lines.sidewalk[li]
				if l.len < 3.0: continue
				for d in [1, -1]:
					var s: float = 0.0 if d == 1 else l.len
					var q: Vector2 = GEO.at(l, s)
					if q.distance_to(end) > 0.22: continue
					var out: Vector2 = GEO.tangent(l, s) * d
					var alignment := incoming.dot(out)
					if alignment < -0.15: continue # backtracking is the dead-end fallback
					var score: float = alignment * 3.0 + minf(l.len, 50.0) / 50.0
					if score > best:
						best = score
						next_li = li
						next_dir = d
	if next_li < 0: return false
	a.li = next_li
	a.dir = next_dir
	a.s = 0.0 if next_dir == 1 else lines.sidewalk[next_li].len
	a.corner_from = a.xz
	a.corner_left = 0.4
	a.erase("cxs") # road-crossing arclengths belong to the previous line
	a.rang.clear()
	return true

func _move_line(a: Dictionary, mates: Array, dt: float, ppos: Vector2):
	if _world == null or not is_instance_valid(_world):
		_world = main.get_node_or_null("World")
	var l: Dictionary = lines[a.kind][a.li]
	if a.kind == "sidewalk" and a.turn_left > 0.0:
		a.turn_left = maxf(0.0, float(a.turn_left) - dt)
		a.yaw = lerp_angle(float(a.turn_from), float(a.turn_from) + PI, 1.0 - float(a.turn_left) / 0.4)
		a.v = 0.0
		if a.turn_left <= 0.0:
			a.dir = -a.dir
			a.lane = -a.lane # preserve the physical side of the walk on reversal
			a.furniture_off = -a.furniture_off
			a.rang.clear()
		return
	var f: Vector2 = GEO.tangent(l, a.s) * a.dir
	var target: float = a.v0
	var pass_ := 0.0
	for b in mates:  # same line: overtake slower same-direction agents on their left, ring first on wheels
		if is_same(b, a) or b.dir != a.dir: continue  # identity (== on Dictionaries compares every field: O(n^2) deep)
		var ahead: float = (b.s - a.s) * a.dir
		if ahead > 0.0 and ahead < 12.0 and b.v < a.v0 - 0.3:
			pass_ = -1.4 - a.lane + b.lane - 0.4 if a.kind == "trail" else 0.0
			if a.type in ["cyclist", "ebike"] and not a.rang.has(b.id) and ahead < 10.0:
				a.rang[b.id] = true
				stats.bells += 1
				say(a, "On your left!")
				_audio("bicycle_bell", Vector3(a.xz.x, main.ground(a.xz).y + 1.0, a.xz.y))
				bell.emit(a)
			if a.kind != "trail" and ahead < 2.5:
				target = minf(target, b.v)  # sidewalks, bike lanes: no room to pass, follow
	var to_p: Vector2 = ppos - a.xz  # step aside for the player, slow when close
	var fwd: float = to_p.dot(f)
	if fwd > -1.0 and fwd < 6.0 and absf(to_p.dot(GEO.right(f))) < 1.8:
		a.aside = 0.8
		if fwd < 2.5: target *= 0.3
	a.aside = maxf(0.0, a.aside - dt * 0.3)
	a.shift = move_toward(a.shift, pass_ + a.aside, dt * 1.2)
	if a.pause > 0.0:
		a.pause -= dt
		target = 0.0
	elif a.hold != "":
		target = 0.0
	else:  # road crossings: stop 1..3 s once per crossing
		if not a.has("cxs"):
			a.cxs = _crossings(a.kind, a.li)
		for sx in a.cxs:
			var ahead: float = (sx - a.s) * a.dir
			if ahead > 0.0 and ahead < 1.5 and absf(a.cross - sx) > 0.1:
				a.cross = sx
				a.pause = rng.randf_range(1.0, 3.0)
	a.v = move_toward(a.v, target, dt * (2.5 if a.type in WHEELED else 3.0))
	a.s += a.v * a.dir * dt
	if a.s < 0.0 or a.s > l.len:
		a.s = clampf(a.s, 0.0, l.len)
		if a.kind == "sidewalk":
			var end: Vector2 = GEO.at(l, a.s)
			var incoming: Vector2 = GEO.tangent(l, a.s) * a.dir
			if _next_sidewalk(a, end, incoming):
				l = lines.sidewalk[a.li]
			else: # a genuine dead end: turn in place over 0.4 s, then walk back
				a.turn_from = a.yaw
				a.turn_left = 0.4
				a.v = 0.0
				return
		else:
			a.dir = -a.dir
			a.rang.clear()
	f = GEO.tangent(l, a.s) * a.dir
	var at: Vector2 = GEO.at(l, a.s)
	var off: float = a.lane + a.shift
	if a.kind == "trail" and _world and "trail_gates" in _world and not _world.trail_gates.is_empty():
		off *= clampf((_world.gate_dist(at) - 1.0) / 5.0, 0.0, 1.0)  # bollard gates at road crossings: single file through the passage
	if a.kind == "sidewalk":
		off += _furniture_offset(a, at, f, off, dt)
	var next_xz: Vector2 = at + GEO.right(f) * off
	if a.kind == "sidewalk" and a.corner_left > 0.0:
		a.corner_left = maxf(0.0, float(a.corner_left) - dt)
		a.xz = a.corner_from.lerp(next_xz, 1.0 - float(a.corner_left) / 0.4)
	else:
		a.xz = next_xz
	a.yaw = lerp_angle(a.yaw, GEO.yaw(f), clampf(dt / 0.4, 0.0, 1.0)) if a.kind == "sidewalk" else GEO.yaw(f)
	a.t -= dt
	if a.t < 0.0:  # cyclists alternate pedaling and coasting
		a.t = rng.randf_range(2, 6)
		a.coast = rng.randf() < 0.35

func _move_free(a: Dictionary, dt: float):
	if a.type in ["diner", "table"]:
		return
	if a.hold != "":
		return
	var anchor: Vector2 = a.parent.xz if a.parent else a.home
	if a.pause > 0.0:
		a.pause -= dt
		a.v = 0.0
		if a.pause <= 0.0:
			a.goal = anchor + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(1.0, 7.0 if a.parent else 15.0)
		return
	var to: Vector2 = a.goal - a.xz
	if to.length() < 0.4:
		a.pause = rng.randf_range(1.0, 3.0) if a.parent else rng.randf_range(3.0, 8.0)
		return
	a.v = a.v0
	a.xz += to.normalized() * minf(to.length(), a.v * dt)
	a.yaw = GEO.yaw(to.normalized())

# --- social ---------------------------------------------------------------------------------------

func _social(a: Dictionary, dt: float, ppos: Vector2):
	if a.hold != "":
		a.hold_t -= dt
		if a.hold_t <= 0.0:
			a.hold = ""
	var d: float = a.xz.distance_to(ppos)
	if d < 3.0 and not a.greeted and absf(float(player.get("speed"))) < 3.0:
		a.greeted = true  # one roll per encounter
		if rng.randf() < 0.1 * sociability(a.prof):
			greet(a)
	elif d > 6.0:
		a.greeted = false

func greet(a: Dictionary):
	stats.waves += 1
	waved.emit(a)
	if a.type in NPC_TYPES:  # the NPC library has a wave clip; riders nod and say hi instead
		a.hold = "wave"
		a.hold_t = 2.0
	else:
		say(a, GREET[0] if clock().hour < 12 else GREET[1 + rng.randi() % 3])

func _unhandled_input(e: InputEvent):  # the player's bell (Audio rings it): the agents ahead wave and make room
	if e.is_action_pressed("bell") and not e.is_echo() and player and player.get("mode") in ["bike", "ebike", "skates", "trishaw"]:
		bell_heard()
	elif e.is_action_pressed("call_taxi") and not e.is_echo() and player and pedicab:  # C / D-pad down (T is co-op chat)
		pedicab.toggle_phone()

func bell_heard():
	var ppos := Vector2(player.global_position.x, player.global_position.z)
	var fwd := Vector2(-player.global_basis.z.x, -player.global_basis.z.z).normalized()  # sound round 2: only NPCs within 6 m ahead
	for a in agents:
		if a.xz.distance_to(ppos) < 6.0 and (a.xz - ppos).dot(fwd) > 0.0:
			a.aside = 1.0
			stats.bell_waves += 1
			greet(a)

func _chat(dt: float):  # rare resident lines from the neighborhood profile
	_chat_t -= dt
	if _chat_t > 0.0: return
	_chat_t = rng.randf_range(25.0, 50.0)
	var ppos := Vector2(player.global_position.x, player.global_position.z)
	var near := agents.filter(func(a): return a.type in NPC_TYPES and a.xz.distance_to(ppos) < 25.0 and not a.prof.get("resident_lines", []).is_empty())
	if not near.is_empty() and rng.randf() < 0.5:
		var a: Dictionary = near[rng.randi() % near.size()]
		stats.chats += 1
		say(a, a.prof.resident_lines[rng.randi() % a.prof.resident_lines.size()])

# --- bubbles --------------------------------------------------------------------------------------

func say(a, text: String, at := Vector3.INF, secs := 3.0):
	var l: Label3D = bubble_pool.pop_back() if not bubble_pool.is_empty() else Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.font_size = 40
	l.pixel_size = 0.006
	l.outline_size = 10
	l.no_depth_test = false
	l.visibility_range_end = 60.0
	if not l.is_inside_tree(): add_child(l)
	l.visible = true
	var pos: Vector3 = at if at != Vector3.INF else Vector3(a.xz.x, main.ground(a.xz).y + 2.3, a.xz.y)
	l.global_position = pos
	bubbles.append([l, a, secs])
	said.emit(text, pos)

func _bubble_tick(dt: float):
	_chat(dt)
	for b in bubbles.duplicate():
		b[2] -= dt
		if b[1] is Dictionary and b[1].node:
			b[0].global_position = b[1].node.global_position + Vector3.UP * 2.3
		if b[2] <= 0.0:
			b[0].visible = false
			bubble_pool.append(b[0])
			bubbles.erase(b)

func _audio(ev: String, at: Vector3, pitch := 1.0):
	var au := get_node_or_null("/root/Audio")
	if au: au.play_event(ev, at, 0.0, pitch)

# --- visuals --------------------------------------------------------------------------------------

func _take(a: Dictionary):
	var t0 := Time.get_ticks_usec()
	var arr: Array = pool.get(a.type, [])
	var n: Node3D = arr.pop_back() if not arr.is_empty() else build(a.type)
	if not n.is_inside_tree(): add_child(n)
	a.node = n
	a.lift = n.get_meta("lift", 0.0)
	stats.inst_us += Time.get_ticks_usec() - t0

func _give(a: Dictionary):
	var n: Node3D = a.node
	a.node = null
	remove_child(n)
	if not pool.has(a.type): pool[a.type] = []
	pool[a.type].append(n)

func _npc(n: Dictionary) -> Node3D:  # NPC library body + LOD1, one node; meta aps
	var root := Node3D.new()
	var body := CONTENT.npc_body(n)
	root.add_child(body)
	var aps := [body.get_meta("anim") if body.has_meta("anim") else null]
	if body.has_meta("lod1"):
		root.add_child(body.get_meta("lod1"))
		aps.append(body.get_meta("lod1").get_meta("anim"))
	root.set_meta("aps", aps.filter(func(x): return x != null))
	return root

static func _ranges(n: Node, a: float, b: float):
	for m: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		m.visibility_range_begin = a
		m.visibility_range_end = b

func _rider(outfit: String) -> Node3D:  # rider base outfit (+ LOD1), clips looped as player.gd does
	var root := Node3D.new()
	var aps := []
	for suf in ["", "_lod1"]:
		if not ResourceLoader.exists(RIDER % (outfit + suf)): continue
		var r: Node3D = load(RIDER % (outfit + suf)).instantiate()
		_ranges(r, 0.0 if suf == "" else 40.0, 40.0 if suf == "" else NEAR + 10.0)
		root.add_child(r)
		var ap: AnimationPlayer = r.find_children("*", "AnimationPlayer", true, false).front() if r.find_children("*", "AnimationPlayer", true, false) else null
		if ap:
			for c in ap.get_animation_list():
				ap.get_animation(c).loop_mode = Animation.LOOP_NONE if c == "jump" else Animation.LOOP_LINEAR
			aps.append(ap)
	root.set_meta("aps", aps)
	return root

# Role NPCs (npcs.json outfit_style: biketaxi, trolley, barista, gardener, furman; content.gd dresses them in those NPC
# library outfits): the rider outfit a crowd vehicle's named driver wears. Rider glbs: casual, cycling, furman, jogger,
# skater; the Bike Taxi drivers ride in the cycling kit (no rider_biketaxi).
const RIDER_FOR_STYLE := {"biketaxi": "cycling", "furman": "furman", "runner": "jogger", "cycling": "cycling"}
func rider_outfit(npc_id: String, fallback := "casual") -> String:
	var st: String = str(npc_by_id.get(npc_id, {}).get("outfit_style", ""))
	var o: String = st if st != "" and ResourceLoader.exists(RIDER % st) else RIDER_FOR_STYLE.get(st, fallback)
	return o if ResourceLoader.exists(RIDER % o) else fallback

func npc_dict(style: String, age := "adult") -> Dictionary:
	_uid += 1
	return {"id": "crowd_%d" % _uid, "body_type": BODIES[rng.randi() % 4], "sex": "male" if rng.randf() < 0.5 else "female",
		"age_band": age, "outfit_style": style, "outfit": "crowd_%d" % _uid}

func build(type: String) -> Node3D:
	stats.built += 1
	var n: Node3D
	var styles := {"walker": ["casual", "hoodie", "sundress"], "ped": ["casual", "business", "sundress", "hoodie"], "dog": ["casual", "hoodie"],
		"stroller": ["casual", "sundress"], "diner": ["casual", "business", "sundress"], "parent": ["casual", "hoodie", "sundress"], "kid": ["casual", "hoodie"]}
	if type == "table" and ResourceLoader.exists(PROP % "patio_table_set"):  # Codex set: two seat markers at Y 0.48
		n = Node3D.new()
		var aps := []
		var ts: Node3D = load(PROP % "patio_table_set").instantiate()
		_ranges(ts, 0.0, 40.0)
		n.add_child(ts)
		if ResourceLoader.exists(PROP % "patio_table_set_lod1"):
			var t1: Node3D = load(PROP % "patio_table_set_lod1").instantiate()
			_ranges(t1, 40.0, NEAR + 10.0)
			n.add_child(t1)
		for seat: Node3D in ts.find_children("seat*", "Node3D", true, false).slice(0, 2):
			var nd := npc_dict(["casual", "business", "sundress"][rng.randi() % 3])
			var dn := _npc(nd)
			var hip: float = 0.58 if nd.sex == "male" else 0.5452
			dn.transform = seat.transform  # oriented marker: diner faces the table
			dn.position.y = seat.position.y - hip
			n.add_child(dn)
			aps.append_array(dn.get_meta("aps"))
		n.set_meta("aps", aps)
		n.set_meta("clip", "sit")
		return n
	if type in NPC_TYPES:
		var age := "child" if type == "kid" else ("senior" if type in ["walker", "ped", "diner"] and rng.randf() < 0.15 else "adult")
		var nd := npc_dict(styles[type][rng.randi() % styles[type].size()], age)
		n = _npc(nd)
		var hip: float = {"child": 0.3551, "senior": 0.5655}.get(age, 0.58 if nd.sex == "male" else 0.5452)
		if type == "diner":
			n.set_meta("lift", HIP - hip)
			n.set_meta("clip", "sit")
			n.add_child(_box(Vector3(0.36, 0.46, 0.36), Vector3(0, 0.23 - (HIP - hip), 0.05), Color("#5A4632"), true))
	else:
		var outfit: String = "cycling" if type in ["cyclist", "ebike", "trishaw"] and rng.randf() < 0.7 else PLAYER.OUTFITS[rng.randi() % PLAYER.OUTFITS.size()]
		if type in ["jogger", "skater"] and ResourceLoader.exists(RIDER % type):
			outfit = type  # Codex rider_jogger / rider_skater outfits
		n = _rider(outfit)
		var mode: String = {"cyclist": "bike", "ebike": "ebike", "skater": "skates", "trishaw": "trishaw"}.get(type, "")
		for ch in n.get_children():
			ch.position = PLAYER.MODES.get(mode, PLAYER.MODES.walk).offset
		if mode == "bike" and ResourceLoader.exists(VEH % "road_bike") and rng.randf() < 0.5:
			mode = "road_bike"  # same wheel/crank contract, drop bars
		if mode != "" and ResourceLoader.exists(VEH % mode):
			var v: Node3D = load(VEH % mode).instantiate()
			_ranges(v, 0.0, (40.0 if ResourceLoader.exists(VEH % (mode + "_lod1")) else NEAR + 10.0))
			n.add_child(v)
			var rigs := []  # [skeleton, [[wheel bone, radius]], crank, handlebar (-1 unless it carries wheel_front)] per LOD
			for veh in [v] + ([load(VEH % (mode + "_lod1")).instantiate()] if ResourceLoader.exists(VEH % (mode + "_lod1")) else []):
				if veh != v:  # Codex LOD1 (0114): its own Skeleton3D, bone indices rebound below
					_ranges(veh, 40.0, NEAR + 10.0)
					n.add_child(veh)
				var sk: Skeleton3D = veh.find_children("*", "Skeleton3D", true, false).front() if veh.find_children("*", "Skeleton3D", true, false) else null
				if sk:
					var h := sk.find_bone("handlebar")
					var wf := sk.find_bone("wheel_front")
					rigs.append([sk, PLAYER.WHEEL_R.keys().filter(func(b): return sk.find_bone(b) >= 0).map(func(b): return [sk.find_bone(b), PLAYER.WHEEL_R[b]]),
						sk.find_bone("crank"), h if wf >= 0 and sk.get_bone_parent(wf) == h else -1])
			if not rigs.is_empty():
				n.set_meta("vrigs", rigs)
		if type == "trishaw":  # two NPC passengers side by side on the bench, pelvis at the trishaw `seat` height
			var sits := []
			var st: Vector3 = PLAYER.trishaw_seat()
			for x in [-0.27, 0.27]:
				var nd := npc_dict(["casual", "sundress", "business"][rng.randi() % 3])
				var pn := _npc(nd)
				pn.position = Vector3(st.x + x, st.y - (0.58 if nd.sex == "male" else 0.5452), st.z)
				n.add_child(pn)
				sits.append_array(pn.get_meta("aps"))
			for ap in sits:
				ap.play("sit")
	if type == "dog" and ResourceLoader.exists(DOG % ""):  # ponytail: no leash mesh between hand and leash_attach
		var dg := Node3D.new()
		for suf in ["", "_lod1"]:
			if ResourceLoader.exists(DOG % suf):
				var g: Node3D = load(DOG % suf).instantiate()
				_ranges(g, 0.0 if suf == "" else 40.0, 40.0 if suf == "" else NEAR + 10.0)
				dg.add_child(g)
		dg.position = Vector3(0.55, 0, -0.9)
		n.add_child(dg)
		n.set_meta("dog", dg.find_children("*", "AnimationPlayer", true, false))
	if type == "stroller" and ResourceLoader.exists(PROP % "stroller"):  # pushed: push_handle at the walker's hands
		for suf in ["", "_lod1"]:
			if not ResourceLoader.exists(PROP % ("stroller" + suf)): continue
			var st: Node3D = load(PROP % ("stroller" + suf)).instantiate()
			_ranges(st, 0.0 if suf == "" else 40.0, 40.0 if suf == "" else NEAR + 10.0)
			for body in st.find_children("*", "CollisionObject3D", true, false):
				body.free()  # crowds carry no physics bodies
			var h: Node3D = st.find_child("push_handle", true, false)
			st.position = Vector3(0, 0, HANDS.z - (h.position.z if h else 0.4))
			n.add_child(st)
	elif type == "stroller":  # placeholder boxes
		n.add_child(_box(Vector3(0.55, 0.45, 0.8), Vector3(0, 0.55, -0.75), Color("#2F3A45")))
	return n

static func _box(size: Vector3, at: Vector3, c: Color, cyl := false) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	if cyl:
		m.mesh = CylinderMesh.new()
		m.mesh.top_radius = size.x * 0.6
		m.mesh.bottom_radius = size.x * 0.5
		m.mesh.height = size.y
	else:
		m.mesh = BoxMesh.new()
		m.mesh.size = size
	m.position = at
	m.material_override = StandardMaterial3D.new()
	m.material_override.albedo_color = c
	m.visibility_range_end = NEAR + 10.0
	return m

const KIND_ID := {"trail": 1, "sidewalk": 2, "bike": 3}
static func _line_key(a: Dictionary) -> int:
	return KIND_ID.get(a.kind, 0) << 24 | int(a.li)

# d: the agent's distance to the player. Wheels, crank and bars are posed on the LOD the player sees (LOD0 < 40 m,
# LOD1 beyond), not beyond 70 m (perf round: every bike's bones on both LODs each frame).
func _pose(a: Dictionary, dt: float, d := 0.0):
	var n: Node3D = a.node
	var moving: bool = a.v > 0.25
	var clip: String = n.get_meta("clip", "")
	if clip == "":
		match a.type:
			"jogger": clip = "run" if moving else "idle"
			"skater": clip = "skate" if moving else "idle"
			"cyclist", "ebike", "trishaw": clip = "idle" if not moving else ("coast" if a.coast else "pedal")
			_: clip = "walk" if moving else "idle"
	if a.hold != "": clip = a.hold
	for ap: AnimationPlayer in n.get_meta("aps"):
		if ap.has_animation(clip) and ap.current_animation != clip:
			ap.play(clip, 0.3)
	for ap: AnimationPlayer in n.get_meta("dog", []):
		var dc := "walk" if moving else "sit"
		if ap.current_animation != dc: ap.play(dc, 0.3)
	if n.has_meta("vrigs"):  # wheels spin on bone-local Y, crank follows the 1 s pedal clip, handlebar steers (player.gd)
		a.wheel += a.v * dt
		var yr: float = wrapf(a.yaw - a.get("yaw_last", a.yaw), -PI, PI) / maxf(dt, 1e-4)
		a.yaw_last = a.yaw
		a.bar = lerpf(a.get("bar", 0.0), clampf(atan2(1.05 * yr, maxf(a.v, 1.0)), -0.6, 0.6), clampf(dt * 8.0, 0.0, 1.0))
		var ap: AnimationPlayer = n.get_meta("aps")[0] if not n.get_meta("aps").is_empty() else null
		var ph: float = TAU * ap.current_animation_position if ap and ap.current_animation == "pedal" else PI / 2
		var rigs: Array = n.get_meta("vrigs")
		if d > 70.0:
			rigs = []
		elif rigs.size() > 1:
			rigs = [rigs[0] if d < 40.0 else rigs[1]]
		for rig in rigs:
			var sk: Skeleton3D = rig[0]
			for w in rig[1]:
				sk.set_bone_pose_rotation(w[0], sk.get_bone_rest(w[0]).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -a.wheel / w[1]))
			if rig[2] >= 0:
				sk.set_bone_pose_rotation(rig[2], sk.get_bone_rest(rig[2]).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, -ph))
			if rig[3] >= 0:
				sk.set_bone_pose_rotation(rig[3], sk.get_bone_rest(rig[3]).basis.get_rotation_quaternion() * Quaternion(Vector3.UP, a.bar))

# --- API for main / checks ------------------------------------------------------------------------

# F: trolley (Greenlink boarding via content.board) and the Bike Taxi. true = handled.
func use(p: Node3D) -> bool:
	if main == null or (main.get("content") and main.content.riding != null):
		return false
	return pedicab.use(p) or trolley.use(p)

func open_phone():  # map screen's Bike Taxi call button
	if pedicab: pedicab.toggle_phone()

# World-content round ("collision with NPCs and cars broken"): how far a rider circle (xz, radius r) must move to clear
# the crowd agents near it (a 0.3 m person, 0.45 m on wheels / a dog 0.3 m), the cars (their 4.6 x 1.9 m box), the
# trolley (10 x 2.6 m) and the Bike Taxis (2.2 x 1.2 m). player.gd applies it after its move each physics frame.
const CAR_HALF := Vector2(0.95, 2.3)
const TROLLEY_HALF := Vector2(1.3, 5.0)
const CAB_HALF := Vector2(0.6, 1.1)
func push_out(xz: Vector2, r: float, y := 0.0) -> Vector2:
	var out := Vector2.ZERO
	for a in agents:
		if a.type == "table":
			continue
		var ar: float = 0.45 if a.type in WHEELED else 0.3
		var d: Vector2 = xz + out - a.xz
		var L := d.length()
		if L < r + ar and L > 1e-4:
			out += d / L * (r + ar - L)
	if traffic:
		for car in traffic.cars:
			out += _box_out(xz + out, r, car.xz, car.yaw, CAR_HALF)
	if trolley and trolley.get("t") is Dictionary and trolley.t.has("xz"):
		var tn = trolley.t.get("node")
		if tn is Node3D and is_instance_valid(tn):
			out += _box_out(xz + out, r, trolley.t.xz, tn.rotation.y, TROLLEY_HALF)
	if pedicab:
		for cab in pedicab.cabs:
			var cn = cab.get("node")
			if cn is Node3D and is_instance_valid(cn) and cab.has("xz"):
				out += _box_out(xz + out, r, cab.xz, cn.rotation.y, CAB_HALF)
	return out

# The push that takes a circle out of an oriented box (yaw: GEO.yaw convention, its forward along local +Y of half).
static func _box_out(p: Vector2, r: float, c: Vector2, yaw: float, half: Vector2) -> Vector2:
	var d := p - c
	if d.length_squared() > (half.length() + r) * (half.length() + r):
		return Vector2.ZERO
	var fw := Vector2(-sin(yaw), -cos(yaw))  # GEO.yaw(f) = atan2(-f.x, -f.y)
	var rt := Vector2(-fw.y, fw.x)
	var l := Vector2(d.dot(rt), d.dot(fw))
	var q := Vector2(clampf(l.x, -half.x, half.x), clampf(l.y, -half.y, half.y))
	var e := l - q
	if e.length_squared() > 1e-8:
		var L := e.length()
		return (rt * e.x + fw * e.y) / L * maxf(0.0, r - L) if L < r else Vector2.ZERO
	# centre inside the box: out through the nearest side
	var px := half.x - absf(l.x) + r
	var py := half.y - absf(l.y) + r
	return rt * signf(l.x if l.x != 0.0 else 1.0) * px if px < py else fw * signf(l.y if l.y != 0.0 else 1.0) * py

func player_xz() -> Vector2:
	return Vector2(player.global_position.x, player.global_position.z) if player else Vector2.INF

func counts() -> Dictionary:
	var c := {}
	for a in agents:
		c[a.type] = c.get(a.type, 0) + 1
	return c

func logic_ms() -> Vector2:  # average, max over the last 240 physics frames
	var s := 0
	var mx := 0
	for u in stats.logic_us:
		s += u
		mx = maxi(mx, u)
	return Vector2(s / 1000.0 / maxf(1, stats.logic_us.size()), mx / 1000.0)
