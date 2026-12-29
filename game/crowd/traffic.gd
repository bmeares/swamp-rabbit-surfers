# Light ambient road traffic: Codex sedan / small_suv / pickup / delivery_van (+ LOD1) on the world.json
# streets, right-hand lane, speed by road class capped at 13 m/s (ponytail: class table, not the streets
# layer's speed_mph, which world.json drops), Main St downtown at an easy 6..8 m/s in one lane each way.
# Stop 2 s at intersections and before trail crossings, never on roads that run along the trail or through
# parks, yield to the player / trolley / pedicabs / crowd agents ahead (stop within 6 m), honk once after
# 3 s of a player standing in the lane. Density by time and place; closures from an `Events` autoload.
# Traffic-flow round (Bennett: "cars need to keep moving and not clip through each other"): every car follows the car ahead
# in its lane (same road and direction, or the lane of the road it will turn onto) with the Intelligent Driver Model plus a
# hard no-overlap clamp; junctions are reserved (jl): cars of one road (either direction) share a junction, a car that turns
# or crosses has it alone, waiting cars are served in turn (jq), a car is granted a junction only if there is room beyond it,
# and nothing waits for ever (a waiter is dropped out of sight after JAM_MAX s, forced through after JAM_FORCE s; a car stopped
# STALL_KILL s is dropped when 45 m from the player, at STALL_HARD s wherever it is). Spawns keep SPAWN_GAP m clear in their lane.
# World-content round (Bennett: "busy roads need far more cars, and cars get sound"): the arterials (ARTERIALS: Augusta
# St, Church St, Academy St, Laurens Rd, Pleasantburg Dr, Wade Hampton Blvd, Poinsett Hwy) get their own cars on top of
# the ring budget, ART_PER_KM by the length of them inside the ring (4-8x the other streets' density, check_crowd);
# downtown cars stop behind the crosswalk at every junction (DT_STOP m before it, longer while someone waits to cross);
# the nearest cars within 40 m roll and hum (the Greenlink roll loop, pitched by speed, and an octave-down engine hum,
# on the Vehicle bus: no horns).
extends Node3D

const GEO = preload("res://crowd/geo.gd")
const ROAD_SPANS = preload("res://world/road_spans.gd")
const CHURCH = preload("res://world/church_bridge.gd")
const UNITY_BRIDGES = preload("res://world/unity_trail_bridges.gd")
const CATALOG = "res://assets/v2/vehicles/ambient_vehicle_catalog.json"
const BUDGET := {"High": 110, "Low": 52, "Basic": 16}  # build 3: 2x (downtown and neighbourhood streets)
const ARTERIALS := ["Augusta Street", "Augusta Road", "Church Street", "Academy Street", "Laurens Road", "Pleasantburg Drive", "Wade Hampton Boulevard", "Poinsett Highway"]
const ART_PER_KM := 95.0         # build 3 (Bennett: "highways and roads need many more cars"): 3.5x the old 27; arterials + trunk + motorway
const ART_CAP := {"High": 170, "Low": 72, "Basic": 20}
const ART_GAP := 18.0            # m of clear lane at an arterial spawn (a moving lane holds a car per ~22 m)
const FAR_R := 170.0             # m: beyond it a car has no node (instanced model), updates at FAR_HZ
const FAR_HZ := 5.0              # its picture moves on at MM_HZ in between (_far_mm)
const MID_R := 60.0              # m: between MID_R and FAR_R a car updates at MID_HZ (its wheels and body are small on screen)
const MID_HZ := 20.0
const NEAR_R := 30.0             # b39: within it a car updates every physics tick
const NEAR_HZ := 30.0            # b39: between NEAR_R and MID_R
const MM_MAX := 260              # far-car instances
const MM_HZ := 10.0
const SRT_UNDERPASS := Vector2(-38.4, -27.0)  # S Main St over the SRT at RiverPlace
# At the south map edge, I-85 spans both Parkins Mill Road and the SRT.
const I85_SPANS := ["33418,49289|34080,49148", "34078,48988|33410,49118"]  # world_builder.gd
const PARKINS_MILL := "36274,40816|34010,51904"
const I85_UNDERPASS := Rect2(3364., 4886., 36., 52.)
const TC_STOP := 6.6             # m before a trail crossing centre: keeps front bumper behind Willard's stop bars and crosswalks
const TC_YIELD_MAX := 8.0        # s max extra yield pause while a pedestrian, cyclist, or rider is within 7 m of a crossing
const DT_STOP := 8.0             # m before a downtown junction: behind its crosswalk
const DOWNTOWN := 1500.0
const AUDIO_CARS := 6            # the nearest cars heard
const AUDIO_R := 40.0
const RING := 300.0
const SPAWN_MIN := 150.0
const FILL_MIN := 24.0       # m: when a whole place is filled at once, none starts closer to her than this
const PROX := true               # physical-proximity backstop (bins)
const CAR_BIN := 8.0
const OBS_CELL := 16.0
const CAR_LEN := 4.6              # bumper to bumper (2 x CAR_HALF.y)
const IDM_A := 2.2                # max acceleration (m/s2)
const IDM_B := 3.0                # comfortable braking
const IDM_T := 1.2                # time headway (s)
const IDM_S0 := 2.0               # standstill gap (m)
const MIN_GAP := 0.3              # hard floor between bumpers, whatever the model says
const LOOK := 70.0                # m before the end of a road: pick the next road, look for a leader on it
const JOUT := 7.0                 # m past a junction centre: the box is clear again (cross lanes + half a car)
const JAM_MAX := 6.0              # s waiting at a junction line before the waiter is dropped (out of sight)
const JAM_FORCE := 12.0           # s before a waiter near the player is let through anyway
const STALL_KILL := 10.0
const STALL_HARD := 25.0
const KEEP_R := 45.0              # m: cars nearer the player than this are not dropped for jams unless they hit STALL_HARD
const SPAWN_GAP := 26.0           # m of clear lane both ways at a spawn
const CLEAR_T := 1.8              # s: a waiter may take a box whose holders will be out of it in this time
const EMPTY := []
const NOJ := Vector2i(-2147483647, 0)
const CLUSTER_R := 22.0          # m: junctions closer than this share one reservation (two boxes 12 m apart deadlock otherwise)
const CAR_HALF := Vector2(0.95, 2.3)  # body half width/length (crowd.gd rider collision dimensions)
# Full rendered bumper/mirror bounds, shared by side contacts and roof support.
# The old sedan-only 4.6 m box left the pickup/van rear visibly penetrable.
const CONTACT_BOUNDS := {
	"sedan": Vector3(1.13, 1.48, 2.45),
	"small_suv": Vector3(1.15, 1.77, 2.30),
	"pickup": Vector3(1.21, 1.82, 2.77),
	"delivery_van": Vector3(1.19, 2.37, 2.63)
}
static func contact_bounds(car: Dictionary) -> Vector3:
	return CONTACT_BOUNDS.get(str(car.get("model","sedan")),CONTACT_BOUNDS.sedan)

const CAR_CLEARANCE := 0.55
const V := {"motorway": 22.0, "residential": 11.0, "unclassified": 10.0, "living_street": 5.0, "tertiary": 13.0, "secondary": 13.0, "primary": 13.0, "trunk": 13.0}
const ARTERIAL_SECTION := preload("res://world/arterial_section.gd")
const ROAD_W := {"motorway": 14.0, "trunk": 12.0, "primary": 10.0, "secondary": 9.0, "tertiary": 8.0, "residential": 6.0, "unclassified": 6.0, "living_street": 5.0}  # world_builder.ROAD_W
const MAIN := ["North Main Street", "South Main Street"]
# River blue, persimmon, honey, jade, paper, sage, brick, periwinkle, apricot and sea glass.
const PAINTS := [
	Color("6294a7"), Color("d36446"), Color("efb956"), Color("599d8f"), Color("f6e4c2"),
	Color("98ac76"), Color("aa5352"), Color("7284a3"), Color("e69769"), Color("b9ceca")
]
const SHADER = preload("res://crowd/car_paint.gdshader")

signal honk(car: Dictionary)

var crowd: Node
var roads := []       # {line, cls, main}
var adj := {}         # vertex key -> Array[[road, vertex]]
var inter := {}       # road -> PackedFloat32Array: s of intersections (junction boxes; downtown stop lines)
var inter_k := {}     # road -> Array[Vector2i]: vkey of each inter[] vertex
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
var _art_grid := {}                  # 256 m cell -> Array of [ri, s0, s1, mid_x, mid_z, seg_len]
const ART_CELL := 256.0
var art_m := 0.0                    # arterial length inside the ring at the last census (m)
var _voices := []                   # [roll, hum] AudioStreamPlayer3D pairs, moved onto the nearest cars
var _audio_t := 0.0
var _now := 0.0
var _pos := Vector2.ZERO
var lanes := {}       # two slots per road, symmetric on one-way freeways (see _lane_key)
var by_id := {}
var bins := {}        # CAR_BIN m cells -> cars, rebuilt every tick (the physical-proximity backstop)
var jl := {}          # junction vkey -> {g: group, c: [car ids]} (reservation)
var jq := {}          # junction vkey -> {g, id, t}: the longest waiting car, served next
var _kill := []
var stats := {"stall_kill": 0, "jam_kill": 0, "forced": 0, "holder_kill": 0, "spawn_refused": 0}

static func far_due(frame: int, phase: int, ticks: int, rate := FAR_HZ) -> bool:
	var hz := float(maxi(1, ticks))
	return floori(float(frame + phase) * rate / hz) > floori(float(frame - 1 + phase) * rate / hz)

static func scan_stride(ticks: int) -> int:
	return maxi(1, roundi(float(ticks) / 10.0))

static func vkey(p: Vector2) -> Vector2i:
	return Vector2i(roundi(p.x * 10.0), roundi(p.y * 10.0))

# Keep queues clear of every arm of a widened intersection. At a
# shallow Y even the two narrower arms can converge before the curb.
static func _wide_reach(graph: Array, wide: Dictionary, arms: Array, ri: int, vi: int) -> float:
	var reach := 0.0
	for arm in arms:
		reach = maxf(reach, wide.get(arm[0], 0.0))
	if reach == 0.0 or wide.has(ri): return reach
	var pts: PackedVector2Array = graph[ri].line.pts
	if vi != 0 and vi != pts.size() - 1: return reach
	var a := (pts[1 if vi == 0 else -2] - pts[vi]).normalized()
	for arm in arms:
		if arm[0] == ri or wide.has(arm[0]): continue
		var road: Dictionary = graph[arm[0]]
		var other: PackedVector2Array = road.line.pts
		if arm[1] != 0 and arm[1] != other.size() - 1: continue
		var b := (other[1 if arm[1] == 0 else -2] - other[arm[1]]).normalized()
		if a.dot(b) <= 0.5: continue
		# Offset between each lane and its road axis, plus a car width.
		# Limit extrapolation beyond the first straight segment.
		var span: float = (ROAD_W[graph[ri].cls] + ROAD_W[road.cls]) * .25 + 2.0 * CAR_HALF.x
		reach = maxf(reach, span / maxf(.4, absf(a.cross(b))))
	return reach

static func build_road_graph(raw_roads: Array, ms: Vector3, index_fn: Callable,
		spans: Dictionary = ROAD_SPANS.survey().get("spans", {})) -> Dictionary:
	var out_roads := []
	var out_adj := {}
	var out_inter := {}
	var out_inter_k := {}
	var out_art_roads := PackedInt32Array()
	var out_art_grid := {}
	var ms2 := Vector2(ms.x, ms.z)
	var survey := ARTERIAL_SECTION.survey()
	var sections: Dictionary = survey.get("two_way", {})
	var paint: Dictionary = survey.get("ways", {})
	var one_way_hw: Dictionary = survey.get("one_way_hw", {})
	var lower := {}
	var fitted_lanes := {}
	var routes := ROAD_SPANS.ribbons(spans, true)
	for entry: Dictionary in spans.values():
		fitted_lanes.merge(entry.get("lanes", {}))
		for way: String in entry.under: lower[way] = true
	var wide := {}
	for r in raw_roads:
		if not V.has(r["class"]):
			continue  # no cars on cycleways or pedestrian streets
		var l := GEO.line(r.pts)
		var way := ROAD_SPANS.key(l.pts[0], l.pts[-1])
		if routes.has(way): l = GEO.line(routes[way])
		var nm: String = r.get("name", "")
		var is_main: bool = nm in MAIN and l.pts[0].distance_to(ms2) < 1500.0  # world_builder is_main
		var art: bool = r["class"] in ["motorway", "trunk"]
		if not art and r["class"] in ["primary", "secondary"]:
			for a_name in ARTERIALS:
				if nm.ends_with(a_name):
					art = true
					break
		out_roads.append({"line": l, "cls": r["class"], "main": is_main, "art": art,
			"divided": CHURCH.divided(nm,l.pts), "down": r["class"] != "motorway" and l.pts[l.pts.size() / 2].distance_to(ms2) < DOWNTOWN})
		var ri := out_roads.size() - 1
		var section := ARTERIAL_SECTION.find(sections, r, l.pts)
		if not section.is_empty():
			out_roads[ri].lane = ARTERIAL_SECTION.traffic_lane(section)
			wide[ri] = section[3] * 0.5
			if out_roads[ri].lane >= 2.8:
				if l.pts[0] in ARTERIAL_SECTION.TAPER_ENDS: out_roads[ri].taper = 0.0
				elif l.pts[-1] in ARTERIAL_SECTION.TAPER_ENDS: out_roads[ri].taper = l.len
		if out_roads[ri].divided: out_roads[ri].lane = CHURCH.OUTER_LANE
		if art:
			out_art_roads.append(ri)
			for i in l.pts.size() - 1:
				var p0: Vector2 = l.pts[i]
				var p1: Vector2 = l.pts[i + 1]
				var mx := (p0.x + p1.x) * 0.5
				var mz := (p0.y + p1.y) * 0.5
				var seg_len := p0.distance_to(p1)
				var cell := Vector2i(floori(mx / ART_CELL), floori(mz / ART_CELL))
				if not out_art_grid.has(cell): out_art_grid[cell] = []
				out_art_grid[cell].append([ri, l.cum[i], l.cum[i + 1], mx, mz, seg_len])
		# Numeric profiles are OSM oneway=yes in this exact vertex order.
		# Shared turn lanes and surveyed two-way streets remain reversible.
		if r["class"] in ["motorway", "trunk", "primary", "secondary"] and not OS.has_feature("web"):
			var key: String = r["class"] + "|" + way
			var profile = paint.get(key)
			var count := int(profile) if profile in [2.0, 3.0, 4.0] else 0
			if count > 0 or one_way_hw.has(key):
				var hw: float = one_way_hw.get(key, ROAD_W[r["class"]] * .5)
				if spans.has(way):
					hw = spans[way].hw
					count = int(spans[way].get("paint", 1)) - 4
				elif way in I85_SPANS: count = 3
				out_roads[ri].divided = true
				if r["class"] == "motorway" and hw >= 2.6: out_roads[ri].parallel = true
				out_roads[ri].lane = (hw - .3) * (1. - 1. / count) if count in [2, 3, 4] else hw * .5
		if lower.has(way): out_roads[ri].under_span = true
		if lower.has(way) or way == PARKINS_MILL: out_roads[ri].lower_key = way
		if spans.has(way):
			out_roads[ri].below = spans[way].under
			out_roads[ri].overpass = true
		elif way in I85_SPANS: out_roads[ri].below = [PARKINS_MILL]
		if fitted_lanes.has(way):
			var lane: Array = fitted_lanes[way]
			out_roads[ri].lane = lane[0]
			out_roads[ri].fitted_span = true
			if lane.size() > 1: out_roads[ri].narrow_at = l.len - lane[1]
		if way == ROAD_SPANS.HILLSIDE and spans.has(way):
			out_roads[ri].lane = 1.43  # clear the cycle buffer at 2.44 m
		var deck: bool = spans.has(way) or str(r.get("bridge", "")) in ["yes", "viaduct", "movable", "covered"]
		for vi in l.pts.size():
			if deck and vi > 0 and vi < l.pts.size() - 1: continue  # b38: a bridge deck joins the graph at its two ends only, never mid-deck (the street below shares no node with it)
			var k := vkey(l.pts[vi])
			if not out_adj.has(k): out_adj[k] = []
			out_adj[k].append([ri, vi])
	for ri in out_roads.size():
		var l: Dictionary = out_roads[ri].line
		var out := PackedFloat32Array()
		var keys := []
		for vi in l.pts.size():
			var e: Array = out_adj.get(vkey(l.pts[vi]), EMPTY)
			var interior: bool = vi > 0 and vi < l.pts.size() - 1
			if interior and out_roads[ri].get("overpass",false): continue
			# Continue through a change in width on the narrower offset.
			# Two freeway lanes feed one traffic stream at East North.
			if vi == l.pts.size() - 1 and e.size() == 2 and out_roads[ri].divided:
				var other: Array = e[1] if e[0][0] == ri else e[0]
				var road: Dictionary = out_roads[ri]
				var dest: Dictionary = out_roads[other[0]]
				if other[1] == 0 and dest.divided and road.has("lane") and dest.has("lane"):
					if road.has("parallel") and not dest.has("parallel"): road.merge_lane = dest.lane
					if road.lane > dest.lane: road.end_lane = dest.lane
					if road.lane < dest.lane: dest.start_lane = road.lane
			var is_inter := e.size() >= 3
			if not is_inter and e.size() == 2:
				if interior:
					is_inter = true
				else:
					for x in e:
						if x[1] > 0 and x[1] < out_roads[x[0]].line.pts.size() - 1:
							is_inter = true
							break
			if is_inter:
				var reach := _wide_reach(out_roads, wide, e, ri, vi)
				# At a skew T (Congaree at Haywood) the new outside lane
				# can clip the nose of a car waiting on the side street.
				if not interior and e.size() == 2:
					var arm: Array = e[1] if e[0][0] == ri else e[0]
					var through: Dictionary = out_roads[arm[0]]
					if through.divided and through.lane > ROAD_W[through.cls] * .25:
						var a := GEO.tangent(l, l.cum[vi])
						var b := GEO.tangent(through.line, through.line.cum[arm[1]])
						var side: float = ROAD_W[out_roads[ri].cls] * .25 + CAR_HALF.x
						var gap: float = (through.lane + CAR_HALF.x + side * absf(a.dot(b))) / maxf(.4, absf(a.cross(b)))
						if gap + CAR_HALF.y + 1.5 > DT_STOP: reach = maxf(reach, gap)
				if reach > 0.0:
					# Include the car nose and 1.5 m stop-line tolerance.
					var stops: Dictionary = out_roads[ri].get_or_add("stops", {})
					stops[out.size()] = reach + CAR_HALF.y + 1.5
				out.append(l.cum[vi])
				keys.append(vkey(l.pts[vi]))
		out_inter[ri] = out
		out_inter_k[ri] = keys
	_cluster_graph(out_roads, out_inter, out_inter_k)
	var road_lines := []
	road_lines.resize(out_roads.size())
	for ri in out_roads.size():
		road_lines[ri] = out_roads[ri].line
	var road_grid: Dictionary = index_fn.call(road_lines)
	var out_models := {}
	var cat = JSON.parse_string(FileAccess.get_file_as_string(CATALOG)) if FileAccess.file_exists(CATALOG) else {"modules": []}
	for m in cat.modules:
		var p: String = "res://" + m.path.trim_prefix("game/")
		if ResourceLoader.exists(p):
			var d: Array = m.metadata.get("paint_default_srgb", [190, 196, 202])
			out_models[m.name] = [p, "res://" + m.get("lod1", {}).get("asset", "").trim_prefix("game/"), float(m.metadata.get("wheel_radius_m", 0.34)), Color8(d[0], d[1], d[2])]
	return {
		"roads": out_roads, "adj": out_adj, "inter": out_inter, "inter_k": out_inter_k,
		"art_roads": out_art_roads, "art_grid": out_art_grid,
		"road_lines": road_lines, "road_grid": road_grid, "models": out_models,
	}

func _exit_tree():
	# These cars were taken out of the tree at distance. They belong to
	# this traffic simulation, never to another save slot.
	for available: Array in pool.values():
		for car in available:
			if is_instance_valid(car): car.free()
	pool.clear()

func setup(prebuilt: Dictionary = {}):
	rng.seed = 7
	var g: Dictionary = prebuilt
	if g.is_empty():
		var ms: Vector3 = crowd.main.lm.get("main_street", Vector3.ZERO)
		g = build_road_graph(crowd.main.wj.roads, ms, crowd._index)
	roads = g.roads
	adj = g.adj
	inter = g.inter
	inter_k = g.inter_k
	art_roads = g.art_roads
	_art_grid = g.art_grid
	crowd.lines.road = g.road_lines
	crowd.grid.road = g.road_grid
	models = g.models

# Junction vertices within CLUSTER_R of each other (transitively) get one reservation key: inter_k holds the cluster's key.
static func _cluster_graph(in_roads: Array, in_inter: Dictionary, in_inter_k: Dictionary):
	var pts := {}  # vkey -> xz
	for ri in in_roads.size():
		var l: Dictionary = in_roads[ri].line
		var ks: Array = in_inter_k[ri]
		for i in ks.size():
			if not pts.has(ks[i]):
				pts[ks[i]] = GEO.at(l, in_inter[ri][i])
	var grid := {}
	for k in pts:
		var c := Vector2i(floori(pts[k].x / CLUSTER_R), floori(pts[k].y / CLUSTER_R))
		if grid.has(c): grid[c].append(k)
		else: grid[c] = [k]
	var parent := {}
	for k in pts:
		parent[k] = k
	for k in pts:
		var c := Vector2i(floori(pts[k].x / CLUSTER_R), floori(pts[k].y / CLUSTER_R))
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				for o in grid.get(c + Vector2i(dx, dz), []):
					if o != k and pts[o].distance_squared_to(pts[k]) < CLUSTER_R * CLUSTER_R:
						var a: Vector2i = k
						while parent[a] != a: a = parent[a]
						var b: Vector2i = o
						while parent[b] != b: b = parent[b]
						if a != b:
							parent[a] = b
	for ri in in_inter_k:
		var ks: Array = in_inter_k[ri]
		for i in ks.size():
			var a: Vector2i = ks[i]
			while parent[a] != a: a = parent[a]
			ks[i] = a

func _cluster():
	_cluster_graph(roads, inter, inter_k)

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
	if UNITY_BRIDGES.is_willard_bridge(l.pts):
		_bad[ri] = false
		return false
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
		and Geometry2D.is_point_in_polygon(mid, crowd.ring_of(pk)))
	_bad[ri] = in_park or near > maxi(2, n / 4)
	return _bad[ri]

func tcross(ri: int) -> PackedFloat32Array:
	if _tcross.has(ri): return _tcross[ri]
	if roads[ri].get("overpass", false): return PackedFloat32Array()
	var l: Dictionary = roads[ri].line
	var out := PackedFloat32Array()
	for i in l.pts.size() - 1:
		var e: PackedInt32Array = crowd.grid.trail.get(crowd._cell(l.pts[i]), PackedInt32Array())
		for k in range(0, e.size(), 2):
			var tl: Dictionary = crowd.lines.trail[e[k]]
			var x = Geometry2D.segment_intersects_segment(l.pts[i], l.pts[i + 1], tl.pts[e[k + 1]], tl.pts[e[k + 1] + 1])
			if x != null and x.distance_to(SRT_UNDERPASS) > 15.0:  # grade-separated SRT crossings: no stop
				if I85_UNDERPASS.has_point(x) and roads[ri].cls == "motorway": continue
				if preload("res://world/laurens_trail.gd").above_road(x): continue
				if preload("res://world/woodruff_trail.gd").above_road(x): continue
				if preload("res://world/verdae_trail.gd").above_road(x): continue
				if preload("res://world/verdae_trail.gd").under_i85(x) and roads[ri].cls == "motorway": continue
				out.append(l.cum[i] + l.pts[i].distance_to(x))
	out.sort()
	_tcross[ri] = out
	return out

func _closed(p: Vector2) -> bool:  # Festival streets and pedestrian-only districts.
	if crowd and not crowd._zones.is_empty() and crowd.in_exclusion(p, 8.0): return true  # b36: crowd exclusion zones (DISTRICT)
	var w := _site_world()
	if w and w.district_hidden("roads", p): return true  # b36: streets the Conference District absorbed (world_builder)
	var ev := get_node_or_null("/root/Events")
	return ev != null and ev.has_method("road_closed") and ev.road_closed(p)

# The absorbed streets of the Conference District are closed on every single day, so "is anything closed" is always true.
# Boxes round everything that is closed right now, with room for the farthest look ahead, tell the few cars near one from all
# the others, which need no closer look (that look was a quarter of the whole traffic cost).
const SHUT_LOOK := 30.0
var _shut: Array[Rect2] = []

func _find_closures():
	_shut.clear()
	_parked_open.clear()
	if crowd:
		for z in crowd._zones.values():
			_shut.append(Rect2(z.center, Vector2.ZERO).grow(float(z.radius) + 8.0 + SHUT_LOOK))
	var w := _site_world()
	if w:
		for ring: PackedVector2Array in w._district_rings["roads"]: _shut.append(_box(ring).grow(SHUT_LOOK))
	var ev := _events()
	if ev != null and "closed" in ev:
		for path: PackedVector2Array in ev.closed: _shut.append(_box(path).grow(10.0 + SHUT_LOOK))  # events.gd CLOSE_MARGIN

static func _box(points: PackedVector2Array) -> Rect2:
	var r := Rect2(points[0], Vector2.ZERO)
	for q in points: r = r.expand(q)
	return r

func _near_closure(p: Vector2) -> bool:
	for r in _shut:
		if r.has_point(p): return true
	return false

func _site_world() -> Node:  # the world, when the Conference District has absorbed streets (set_district_cleared "roads")
	var m = crowd.get("main") if is_instance_valid(crowd) else null
	var w = m.get_node_or_null("World") if is_instance_valid(m) else null
	return w if w and w.has_method("district_hidden") and (w.get("_district_rings") as Dictionary).has("roads") else null

# Festival and pedestrian closures have no visible-car exception. Cars already inside
# leave the ambient pool immediately; approaching cars stop before their next movement.
const SEE_NEAR := 45.0   # m: a car this close to the player counts as seen
var _ev_hooked := false

func _events() -> Node:
	return get_node_or_null("/root/Events")

func _closure_any() -> bool:
	if crowd and not crowd._zones.is_empty(): return true
	if _site_world(): return true
	var ev := _events()
	return ev != null and "closed" in ev and not ev.closed.is_empty()

func _on_closure_changed(_paths := []):
	_find_closures()
	_closure_sweep(_pos)
	_census_t = 0.0

func _seen(xz: Vector2, pos: Vector2) -> bool:
	var d := xz.distance_to(pos)
	if d < SEE_NEAR:
		return true
	if d > 220.0 or not is_inside_tree():
		return false
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return false
	return cam.is_position_in_frustum(Vector3(xz.x, cam.global_position.y - 1.0 if d < 60.0 else crowd.main.ground(xz).y + 1.0, xz.y))

func _closure_sweep(_player_pos: Vector2):
	if not _closure_any():
		return
	for car in cars.duplicate():
		if _closed(car.xz): _drop(car)

func census(fill: bool, pos: Vector2):
	_closure_sweep(pos)
	var rmin := FILL_MIN if fill else SPAWN_MIN
	var c: Dictionary = crowd.clock()
	var ms: Vector3 = crowd.main.lm.get("main_street", Vector3.ZERO)
	var downtown := pos.distance_to(Vector2(ms.x, ms.z)) < 1200.0
	var area := 1.0 if downtown else (0.6 if not crowd.hood(pos).is_empty() else 0.8)
	var want := roundi(BUDGET[crowd.quality] * crowd.MOBILE_SCALE * busy(c.hour, downtown) * area)
	# the arterials' own cars: their length inside the ring x ART_PER_KM x how busy the hour is
	art_m = 0.0
	var art_segs := []  # [road, s0, s1] of the arterial pieces inside the ring
	var ring_sq := RING * RING
	var cx0 := floori((pos.x - RING) / ART_CELL)
	var cx1 := floori((pos.x + RING) / ART_CELL)
	var cz0 := floori((pos.y - RING) / ART_CELL)
	var cz1 := floori((pos.y + RING) / ART_CELL)
	for cx in range(cx0, cx1 + 1):
		for cz in range(cz0, cz1 + 1):
			var bucket: Array = _art_grid.get(Vector2i(cx, cz), EMPTY)
			for seg in bucket:
				var dx: float = seg[3] - pos.x
				var dz: float = seg[4] - pos.y
				if dx * dx + dz * dz < ring_sq:
					art_m += float(seg[5])
					art_segs.append(seg)
	var want_art := mini(roundi(ART_CAP[crowd.quality] * crowd.MOBILE_SCALE), roundi(art_m / 1000.0 * ART_PER_KM * busy(c.hour, true)))
	var n_art := 0
	for o in cars:
		if roads[o.ri].art: n_art += 1
	for car in cars.duplicate():
		var is_art: bool = roads[car.ri].art
		var over: bool = (n_art > want_art) if is_art else (cars.size() - n_art > want)
		if car.xz.distance_to(pos) > RING + 30.0 or (over and (fill or car.xz.distance_to(pos) > 80.0)):
			if is_art:
				n_art -= 1
			_drop(car)
	var art_tries := 800 if fill else 30  # spawns keep SPAWN_GAP clear, so more tries fit the same count
	var art_total := 0.0
	for e in art_segs:
		art_total += float(e[2]) - float(e[1])
	while n_art < want_art and art_tries > 0 and not art_segs.is_empty():
		art_tries -= 1
		var pick := rng.randf() * art_total  # uniform along the arterial length in the ring
		var e: Array = art_segs[0]
		for sg in art_segs:
			e = sg
			pick -= float(sg[2]) - float(sg[1])
			if pick <= 0.0:
				break
		var ri: int = e[0]
		var l: Dictionary = roads[ri].line
		var s: float = rng.randf_range(e[1], e[2])
		var xz := GEO.at(l, s)
		var dd := xz.distance_to(pos)
		if dd > RING or dd < rmin or _closed(xz) or bad(ri):
			continue
		var crowded := false
		for o in cars:
			if o.xz.distance_squared_to(xz) < 100.0:
				crowded = true
				break
		if crowded: continue
		var near_tc := false
		for sx in tcross(ri):
			if absf(sx - s) < 8.0:
				near_tc = true
				break
		if near_tc: continue
		if _spawn(ri, s, xz):
			n_art += 1
	var cells: Array = crowd._cells("road", pos, rmin)
	var main_cells := cells.filter(_has_main)
	var tries := 240 if fill else 8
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
		if xz.distance_to(pos) > RING or xz.distance_to(pos) < rmin or _closed(xz): continue
		var crowded := false
		for o in cars:
			if o.xz.distance_squared_to(xz) < 144.0:
				crowded = true
				break
		if crowded: continue
		var near_tc := false
		for sx in tcross(ri):
			if absf(sx - s) < 8.0:
				near_tc = true
				break
		if near_tc: continue
		if r.art:
			continue  # the arterials have their own budget above
		_spawn(ri, s, xz)

func _narrow_busy(ri: int, _dir: int) -> bool:
	if roads[ri].cls != "living_street": return false
	if not lanes.get(ri * 2, EMPTY).is_empty() or not lanes.get(ri * 2 + 1, EMPTY).is_empty(): return true
	for o in cars:
		if o.ri == ri and not o.dead: return true
	return false

# On surveyed freeways both streams run forward. Reuse the old reverse
# slot for the left lane (negative offset) and track its own leaders.
static func _lane_key(ri: int, dir: int, inner: bool) -> int:
	return ri * 2 + int(dir > 0 and not inner)

# A spawn needs SPAWN_GAP m of clear lane both ways (same road and direction), room to the end of the road, and to be clear
# of every junction box of its road. Returns false (no car made) when it does not fit.
func _spawn(ri: int, s: float, xz: Vector2) -> bool:
	var l: Dictionary = roads[ri].line
	var dir := 1 if roads[ri].get("divided",false) or rng.randf() < 0.5 else -1
	var inner: bool = roads[ri].get("parallel", false) and rng.randf() < .5
	if _narrow_busy(ri, dir):
		stats.spawn_refused += 1
		return false
	var gap: float = ART_GAP if roads[ri].art else SPAWN_GAP
	if ((l.len - s) if dir > 0 else s) < gap:
		stats.spawn_refused += 1
		return false
	for o in cars:
		if o.ri == ri and o.dir == dir and absf(o.s - s) < gap:
			if (o.lane < 0.) != inner and not (roads[ri].has("merge_lane") and l.len - s < LOOK): continue
			stats.spawn_refused += 1
			return false
	var stops = roads[ri].get("stops")
	for k in inter[ri].size():
		var sx: float = inter[ri][k]
		var clearance := JOUT + 4.0
		if stops != null: clearance = maxf(clearance, stops.get(k, 0.0))
		if absf(sx - s) < clearance:
			stats.spawn_refused += 1
			return false
	var names := models.keys()
	var car := {"ri": ri, "s": s, "dir": dir, "v": 0.0, "tstop_k": NOJ, "tstop_xz": Vector2.INF, "tc_hold": false, "tc_yield_t": 0.0,
		"pause": 0.0, "xz": xz, "yaw": 0.0,
		"model": names[rng.randi() % names.size()] if not names.is_empty() else "", "paint": PAINTS[rng.randi() % PAINTS.size()],
		"node": null, "blocked": 0.0, "honked": false, "wheel": 0.0, "target": 0.0, "id": rng.randi(),
		"jsig": -1, "ji": 0, "holds": [], "jdone": NOJ, "jwait": 0.0, "nxt": null,
		"stall": 0.0, "obsb": false, "prox": null, "dead": false, "force": false, "room": INF, "far_dt": 0.0, "nscan": 0}
	_enter(car, ri, inner)
	car.v = car.v0
	var f0: Vector2 = GEO.tangent(l, s) * dir  # in its lane and heading at once (a far car is next driven up to 0.1 s later)
	car.xz = GEO.at(l, s) + GEO.right(f0) * _lane_at(car, s)
	car.yaw = GEO.yaw(f0)
	cars.append(car)
	return true

func _has_main(cl: Vector2i) -> bool:
	var e: PackedInt32Array = crowd.grid.road[cl]
	for k in range(0, e.size(), 2):
		if roads[e[k]].main: return true
	return false

func _enter(car: Dictionary, ri: int, inner := false):
	var r: Dictionary = roads[ri]
	car.ri = ri
	car.v0 = rng.randf_range(6.0, 8.0) if r.main else minf(13.0, V[r.cls]) * rng.randf_range(0.85, 1.0)
	car.lane = r.get("lane", 1.8 if r.main else ROAD_W[r.cls] / 4.0)
	if inner: car.lane = -car.lane
	car.target = car.v0

func _lane_at(car: Dictionary, s: float) -> float:
	var road: Dictionary = roads[car.ri]
	if road.has("narrow_at"):
		return car.lane * (.5 + .5 * smoothstep(0., ARTERIAL_SECTION.TAPER_M, road.narrow_at - s))
	if road.has("merge_lane") and car.lane < 0.:
		# Allow 25 m of shared leader lookahead before moving across.
		return lerpf(road.merge_lane, car.lane, smoothstep(0., LOOK - 25., road.line.len - s))
	if road.has("start_lane") or road.has("end_lane"):
		var run := minf(ARTERIAL_SECTION.TAPER_M, road.line.len * .5)
		var start := s < run
		var joint: float = road.get("start_lane" if start else "end_lane", absf(car.lane))
		return lerpf(signf(car.lane) * joint, car.lane, smoothstep(0., run, s if start else road.line.len - s))
	if not road.has("taper"): return car.lane
	return car.lane * (.5 + .5 * smoothstep(0.0, ARTERIAL_SECTION.TAPER_M, absf(s - road.taper)))

func _drop(car: Dictionary):
	_release(car)
	if car.node:
		remove_child(car.node)
		if not pool.has(car.model): pool[car.model] = []
		pool[car.model].append(car.node)
	cars.erase(car)

# b36 (b35 open item: a car could pass behind the cutscene crew in a wide shot): while a cutscene plays (main.cutscenes,
# or any node in group "cutscene" whose active() is true) every car holds still (no driving, no census, no spawns, no
# engine voices) and the ones within CUT_R of the cutscene camera or CUT_RIDER_R of the rider are hidden, re-checked
# every rendered frame so a camera cut never shows a car for a frame. When the scene ends they show and drive on.
const CUT_R := 170.0
const CUT_RIDER_R := 70.0
var cut_hold := false
var cut_hidden := 0
var _cut_cam := Vector3.INF

func cutscene_playing() -> bool:
	var m = crowd.get("main") if is_instance_valid(crowd) else null
	var cs = m.get("cutscenes") if is_instance_valid(m) else null
	if cs is Node and is_instance_valid(cs) and cs.has_method("active") and cs.active():
		return true
	if is_inside_tree():
		for n in get_tree().get_nodes_in_group("cutscene"):
			if is_instance_valid(n) and n.has_method("active") and n.active():
				return true
	return false

func _process(_dt: float):
	var on := cutscene_playing()
	if crowd and not crowd._zones.is_empty():  # b36: no car shows inside a crowd exclusion zone (they leave as from a closed street)
		for car in cars:
			if car.node != null and not car.dead and car.node.visible == crowd.in_exclusion(car.xz, 4.0): car.node.visible = not crowd.in_exclusion(car.xz, 4.0)
	if not on:
		if cut_hold: _cut_end()
		return
	cut_hold = true
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	_cut_cam = cam.global_position if cam else Vector3.INF
	var rider: Vector2 = crowd.player_xz() if crowd and crowd.has_method("player_xz") else Vector2.INF
	cut_hidden = 0
	for car in cars:
		if car.dead or car.node == null: continue
		var hide := _cut_near(car.xz, rider)
		if car.node.visible == hide: car.node.visible = not hide
		cut_hidden += int(hide)
	for pair in _voices:
		for pl: AudioStreamPlayer3D in pair:
			if not pl.stream_paused: pl.stream_paused = true
	var tr = crowd.get("trolley") if crowd else null  # the trolley too, unless the player rides it
	if tr and tr.t is Dictionary and tr.t.get("node") is Node3D and not tr.riding_me():
		var tn: Node3D = tr.t.node
		var hide_t := _cut_near(tr.t.get("xz", Vector2(tn.global_position.x, tn.global_position.z)), rider)
		if hide_t and tn.visible: tn.visible = false

func _cut_near(xz: Vector2, rider: Vector2) -> bool:
	if _cut_cam.is_finite() and Vector2(_cut_cam.x, _cut_cam.z).distance_to(xz) < CUT_R: return true
	return rider.is_finite() and rider.distance_to(xz) < CUT_RIDER_R

func _cut_end():
	cut_hold = false
	cut_hidden = 0
	_cut_cam = Vector3.INF
	for car in cars:
		if car.node != null and not car.dead: car.node.visible = true
	for pair in _voices:
		for pl: AudioStreamPlayer3D in pair:
			pl.stream_paused = false
	_mm_t = 0.0  # the far instances redraw at once

func tick(dt: float, pos: Vector2):
	if cut_hold:
		_far_mm(dt)  # frozen; the far boxes near the cutscene camera are left out (_far_mm)
		return
	_now += dt
	_down_t = maxf(0.0, _down_t - dt)
	_pos = pos
	if not _ev_hooked:
		var ev := _events()
		if ev != null and ev.has_signal("closure_changed"):
			_ev_hooked = true
			ev.closure_changed.connect(_on_closure_changed)
	_census_t -= dt
	var _t0 := Time.get_ticks_usec()
	if _census_t <= 0.0:
		_census_t = 1.0
		_find_closures()
		census(false, pos)
		_purge()
	var _t1 := Time.get_ticks_usec()
	_frame += 1
	var every := 2 if Engine.physics_ticks_per_second <= 30 or PerfTelemetry.b39_off else 3  # b39: 20 Hz at 60 ticks (scans run at 10 Hz)
	if _frame % every == 0 or lanes.is_empty():  # membership lists every 2nd frame (cars re-file themselves on a road change)
		_rebuild(pos)
	if _frame % (every * 3) == 1:
		_file_people()
	var _t2 := Time.get_ticks_usec()
	if not Engine.is_editor_hint():
		_audio(dt, pos)
	var _t3 := Time.get_ticks_usec()
	PerfTelemetry.add(&"tr_census", _t1 - _t0)
	PerfTelemetry.add(&"tr_rebuild", _t2 - _t1)
	PerfTelemetry.add(&"tr_audio", _t3 - _t2)
	var hz := Engine.physics_ticks_per_second
	# The same player sets the visual LOD for every car in this tick.
	var viewer: Vector2 = crowd.player_xz() if not cars.is_empty() else Vector2.INF
	for car in cars:  # cars out of sight update at FAR_HZ, accumulating their actual elapsed time
		if car.dead:
			continue
		var xz: Vector2 = car.xz
		var d2 := xz.distance_squared_to(pos)
		var rate := 0.0  # 0 = every frame (within MID_R, or anyone with a node inside the detail radius)
		if car.node == null and d2 > FAR_R * FAR_R:
			rate = FAR_HZ
		elif d2 > MID_R * MID_R:
			rate = MID_HZ
		elif d2 > NEAR_R * NEAR_R and not PerfTelemetry.b39_off:
			rate = NEAR_HZ  # b39: 30-60 m at 30 Hz (every tick on the 30 Hz tiers); within 30 m every tick
		if rate > 0.0:
			car.far_dt += dt
			if far_due(_frame, int(car.id) % 6, hz, rate):
				# b39: its obstacle scan stays at 10 Hz (every third 30 Hz step, every second 20 Hz step)
				car.nscan = (car.nscan + 1) % (3 if rate == NEAR_HZ else (2 if rate == MID_HZ else 1))
				_drive(car, car.far_dt, car.nscan == 0, viewer)
				car.far_dt = 0.0
		else:
			var elapsed: float = dt + car.far_dt
			car.far_dt = 0.0
			_drive(car, elapsed, false, viewer)
	if not _kill.is_empty():
		for c in _kill:
			_drop(c)
		_kill.clear()
	var _t4 := Time.get_ticks_usec()
	PerfTelemetry.add(&"tr_drive", _t4 - _t3)
	_far_mm(dt)
	PerfTelemetry.add(&"tr_farmm", Time.get_ticks_usec() - _t4)

# People and bikes by cell, 5 times a second: they move by a hand's breadth in between.
func _file_people():
	obs_grid.clear()
	for a in crowd.agents:
		if a.kind == "sidewalk" or a.kind == "bike":
			var at: Vector2 = a.xz
			var cell := Vector2i(floori(at.x / OBS_CELL), floori(at.y / OBS_CELL))
			var o := [at, false, float(a.get("gy", NAN)), 1.8]
			if obs_grid.has(cell): obs_grid[cell].append(o)
			else: obs_grid[cell] = [o]

func _rebuild(pos: Vector2):
	_movers.clear()  # whoever is quick or matters most, looked at by every scan: [xz, is_player, world base height, body height]
	if not (crowd.get("player") and crowd.player.get("on_roof")):  # a rider on a roof is not in the lane
		_movers.append([pos, true, crowd.player.global_position.y if crowd.player else NAN, 1.8])
	if crowd.main and crowd.main.has_method("local_riders"):
		for rider: Node3D in crowd.main.local_riders():  # the second rider on a shared screen
			if rider != crowd.player and not rider.get("on_roof"):
				_movers.append([Vector2(rider.global_position.x, rider.global_position.z), true, rider.global_position.y, 1.8])
	var ride: Node = crowd.player.get("river_ride") if crowd.get("player") else null
	if ride:
		var companion: Vector3 = ride.guide.global_position
		_movers.append([Vector2(companion.x,companion.z),false,companion.y,1.8])
	if crowd.trolley and crowd.trolley.t.has("xz") and crowd.trolley.t.node.visible: _movers.append([crowd.trolley.t.xz, false, crowd.trolley.t.node.global_position.y, 3.0])
	for cab in crowd.pedicab.cabs:
		_movers.append([cab.xz, false, cab.node.global_position.y if is_instance_valid(cab.get("node")) else NAN, 1.8])
	# Lane lists for the leader search, including both forward freeway lanes.
	lanes = {}
	bins = {}
	by_id.clear()
	for c in cars:
		var at: Vector2 = c.xz
		var cell := Vector2i(floori(at.x / CAR_BIN), floori(at.y / CAR_BIN))
		if bins.has(cell): bins[cell].append(c)
		else: bins[cell] = [c]
		var key := _lane_key(c.ri, c.dir, c.lane < 0.)
		if lanes.has(key): lanes[key].append(c)
		else: lanes[key] = [c]
		by_id[c.id] = c

# Intelligent Driver Model braking term: A * (s* / gap)^2 with s* = s0 + v T + v dv / (2 sqrt(A B)).
static func idm_int(v: float, gap: float, dv: float, s0: float, headway: float) -> float:
	var ss := s0 + maxf(0.0, v * headway + v * dv / (2.0 * sqrt(IDM_A * IDM_B)))
	var q := ss / maxf(gap, 0.1)
	return IDM_A * q * q

# b35 (Bennett: "moving cars must not clip through parked cars"): world_builder places parked cars clear of every lane
# (_parked_cars), and as a backstop each OBS_CELL cell lists the parked cars' centres (read once the world is up from
# world_builder._parked, tile -> cell -> kind -> transforms, which the build cache holds): a car slows/stops behind one inside
# PARKED_LAT of its line as behind a person. Bays emptied by a festival closure (world_builder._parked_shut) are skipped.
const PARKED_LAT := 2.0          # m: moving half width 0.95 + parked half width 0.95 + 0.1
var _parked_grid := {}           # OBS_CELL cell -> PackedVector2Array of parked-car centres
var _parked_world: Node = null
var _parked_ready := false
var _parked_open := {}           # cell -> the parked cars that are not cleared away by a closure (made anew every second)
func _parked_near(oc: Vector2i) -> PackedVector2Array:
	if _parked_open.has(oc): return _parked_open[oc]
	if not _parked_ready:
		_parked_index()
	var open := _parked_standing(oc)
	_parked_open[oc] = open
	return open

func _parked_standing(oc: Vector2i) -> PackedVector2Array:
	var cell: PackedVector2Array = _parked_grid.get(oc, PackedVector2Array())
	if cell.is_empty() or _parked_world == null or not _parked_world.has_method("_parked_shut"):
		return cell
	var site: bool = not (_parked_world.get("_district_rings") as Dictionary).is_empty() if _parked_world.get("_district_rings") is Dictionary else false
	if not site and (_parked_world._parked_events() == null or _closure_any() == false):
		return cell  # b36: the Conference District's cleared lot (world_builder.set_district_cleared) is filtered too
	var out := PackedVector2Array()
	for q in cell:
		if not _parked_world._parked_shut(q):
			out.append(q)
	return out

var _parked_try := 0.0
func _parked_index():
	if _now < _parked_try:
		return
	_parked_try = _now + 2.0
	var w: Node = crowd.main.get_node_or_null("World") if crowd and crowd.main else null
	if w == null or not "_parked" in w or w._parked.is_empty():
		return  # not built yet: try again in 2 s
	_parked_ready = true
	_parked_world = w
	for tk in w._parked:  # tile -> 64 m cell -> kind -> [transforms, colours] (the build cache holds it)
		for cell in w._parked[tk]:
			for kind in w._parked[tk][cell]:
				for xf: Transform3D in w._parked[tk][cell][kind][0]:
					var q := Vector2(xf.origin.x, xf.origin.z)
					var oc := Vector2i(floori(q.x / OBS_CELL), floori(q.y / OBS_CELL))
					var a: PackedVector2Array = _parked_grid.get(oc, PackedVector2Array())
					a.append(q)
					_parked_grid[oc] = a

var _movers := []   # the riders, the trolley, the cabs and whoever rides along
var obs_grid := {}  # OBS_CELL m cells -> people and bikes, same rows as _movers
# b37 MOVE: a rider knocked down by a vehicle (player/vehicle_contact.gd) holds every car within DOWN_R of her still
# for `secs` (they never drive through a downed rider); no honk, no penalty beyond the wait.
const DOWN_R := 9.0
var _down_t := 0.0
var _down_xz := Vector2.INF
var _down_y := NAN
func player_down(xz: Vector2, secs: float, y := NAN):
	_down_t = maxf(_down_t, secs)
	_down_xz = xz
	_down_y = y
	for c in cars:
		if c.xz.distance_squared_to(xz) < DOWN_R * DOWN_R and _body_level(c, y, 1.8):
			c.v = 0.0
			c.target = 0.0

func _body_level(car: Dictionary, y: float, height: float) -> bool:
	return not is_finite(y) or preload("res://player/vehicle_contact.gd").overlaps_height(y, _gy(car, 1.0), 1.55, height)

func _stop_for_closure(car: Dictionary, dt: float) -> bool:
	if not _near_closure(car.xz): return false
	if _closed(car.xz):
		car.v = 0.0
		car.target = 0.0
		if not car.dead:
			car.dead = true
			_kill.append(car)
		return true
	var path: Dictionary = roads[car.ri].line
	# Far traffic advances in larger steps. Sample the actual curved lane, including
	# the front bumper, so an entire closure cannot be skipped by one update.
	var reach: float = maxf(0.0, car.v) * dt + 0.5 * IDM_A * dt * dt + CAR_LEN * 0.5 + 1.0
	var steps := maxi(1, ceili(reach / 2.0))
	for i in range(1, steps + 1):
		var at_s := clampf(float(car.s) + int(car.dir) * reach * i / steps, 0.0, float(path.len))
		var forward: Vector2 = GEO.tangent(path, at_s) * int(car.dir)
		var point: Vector2 = GEO.at(path, at_s) + GEO.right(forward) * _lane_at(car, at_s)
		if _closed(point):
			car.v = 0.0
			car.target = 0.0
			car.stall = 0.0
			car.nxt = null
			return true
	return false

func _drive(car: Dictionary, dt: float, scan := false, viewer := Vector2.INF):
	if _stop_for_closure(car, dt): return
	if _down_t > 0.0 and car.xz.distance_squared_to(_down_xz) < DOWN_R * DOWN_R and _body_level(car, _down_y, 1.8):
		car.v = 0.0
		car.target = 0.0
		car.stall = 0.0
		return
	var r: Dictionary = roads[car.ri]
	var l: Dictionary = r.line
	var dir: int = car.dir
	var sig := _lane_key(car.ri, dir, car.lane < 0.)
	var sig0 := sig
	if scan or (_frame + car.id) % scan_stride(Engine.physics_ticks_per_second) == 0:  # obstacle scan at 10 Hz per near car
		var here: Vector2 = car.xz
		var f: Vector2 = GEO.tangent(l, car.s) * dir
		var side := GEO.right(f)
		var pace: float = car.v0
		var target := pace
		var by_player := false
		# Obstacles within 14 m ahead: the riders and cabs, and the people of the cells which that strip touches.
		var tip := here + f * 14.0
		var wide := side.abs() * PARKED_LAT
		var lo := (here.min(tip) - wide) / OBS_CELL
		var hi := (here.max(tip) + wide) / OBS_CELL
		var lists := [_movers]
		for ox in range(floori(lo.x), floori(hi.x) + 1):
			for oz in range(floori(lo.y), floori(hi.y) + 1):
				var cell := Vector2i(ox, oz)
				if obs_grid.has(cell): lists.append(obs_grid[cell])
				for q: Vector2 in _parked_near(cell):  # b35 backstop: a parked car in the lane is an obstacle too
					var d := q - here
					var fwd := d.dot(f)
					if fwd > 0.5 and fwd < 14.0 and absf(d.dot(side)) < PARKED_LAT:
						target = minf(target, 0.0 if fwd < 7.0 else pace * (fwd - 7.0) / 7.0)
		for list: Array in lists:
			for o: Array in list:
				var d: Vector2 = o[0] - here
				var fwd := d.dot(f)
				if fwd > 0.5 and fwd < 14.0 and absf(d.dot(side)) < 1.7 and _body_level(car, o[2], o[3]):
					var lim := 0.0 if fwd < 6.0 else pace * (fwd - 6.0) / 8.0
					if lim < target:
						target = lim
						by_player = o[1]
		car.target = target
		car.prox = _proximity(car, f) if PROX else null
		car.obsb = target < 0.5
		car.blocked = car.blocked + dt * 6.0 if by_player and target == 0.0 else 0.0
		if car.blocked > 3.0 and not car.honked:
			car.honked = true
			honks += 1
			honk.emit(car)
		if _near_closure(here) and _closed(here + f * 10.0):  # closed street ahead: turn back, or hold at its edge
			if not r.get("divided",false) and _lane_clear(car.ri * 2 + (0 if dir > 0 else 1), car.s):
				car.dir = -dir
				dir = car.dir
				sig = car.ri * 2 + (1 if dir > 0 else 0)
				car.nxt = null
			else:
				car.target = 0.0
				car.obsb = true
	var v: float = car.v
	var s: float = car.s
	var rem: float = (l.len - s) if dir > 0 else s
	if car.nxt == null and rem < LOOK:
		_plan(car)
	# --- leader: nearest car ahead in this lane, else in the lane of the road we turn onto
	var lead = null
	var lead_d := INF  # centre to centre along the path
	for o in lanes.get(sig, EMPTY):
		if o.id == car.id:
			continue
		var d: float = (o.s - s) * dir
		if (d > 0.0 or (d == 0.0 and o.id < car.id)) and d < lead_d:
			lead_d = d
			lead = o
	# Stagger both lanes before their paths converge, including far updates.
	if rem < LOOK and r.has("merge_lane"):
		for o in lanes.get(sig ^ 1, EMPTY):
			var d: float = o.s - s
			if (d > 0. or (d == 0. and o.id < car.id)) and d < lead_d:
				lead_d = d
				lead = o
	var nx = car.nxt
	if lead == null and nx != null and nx.ri >= 0 and rem < LOOK:
		for o in lanes.get(_lane_key(nx.ri, nx.dir, nx.inner), EMPTY):
			var d: float = (o.s - nx.s0) * nx.dir
			if d > -CAR_LEN * 0.5 and rem + maxf(d, 0.0) < lead_d:
				lead_d = rem + maxf(d, 0.0)
				lead = o
	var px = car.prox  # the nearest car physically in front (any lane or road), found at 10 Hz: roads meeting at an angle, hairpins
	if px != null and not px.dead:
		var dd: Vector2 = px.xz - car.xz
		var fwx: Vector2 = GEO.tangent(l, s) * dir
		var pf := dd.dot(fwx)
		if pf > 0.3 and pf < lead_d and pf < CAR_BIN + 2.0 and absf(dd.dot(GEO.right(fwx))) < 2.4:
			lead_d = pf
			lead = px
	# --- junction reservation and stop lines
	var stop_gap := INF  # centre distance to the point this car must stop at
	var inter_r: PackedFloat32Array = inter[car.ri]
	var n := inter_r.size()
	if car.jsig != sig:
		car.jsig = sig
		car.ji = inter_r.bsearch(s - JOUT) if dir > 0 else inter_r.bsearch(s + JOUT, false) - 1
	var ji: int = car.ji
	if dir > 0:
		while ji < n and inter_r[ji] < s - JOUT: ji += 1
	else:
		while ji >= 0 and inter_r[ji] > s + JOUT: ji -= 1
	car.ji = ji
	var waiting := false
	var holds: Array = car.holds
	for i in range(holds.size() - 1, -1, -1):  # release the boxes this car has cleared
		var h: Dictionary = holds[i]
		var past: bool = ((h.sx - s) * dir < -JOUT) if h.ri == car.ri else car.xz.distance_squared_to(h.xz) > JOUT * JOUT
		if past:
			_release(car, i)
	var k := ji
	while k >= 0 and k < n:  # boxes behind/at the car (hold them), then the first one ahead (stop line, reservation)
		var sx: float = inter_r[k]
		var ahead: float = (sx - s) * dir
		var jk: Vector2i = inter_k[car.ri][k]
		if _holds(car, jk):
			if ahead > 0.0 and ahead < 30.0:  # a close neighbour in the same cluster: keep the reservation through it
				for h in holds:
					if h.k == jk:
						h.ri = car.ri
						h.sx = sx
						h.xz = GEO.at(l, sx)
			k += dir
			continue
		var group: int = car.ri  # through traffic of one road shares its junction, either way
		if sx <= 0.05 or sx >= l.len - 0.05:  # the end of the road: straight on into the next way (and back) shares, a turn is alone
			var ng = car.nxt
			group = 1000000 + mini(car.ri, ng.ri) * 5000 + maxi(car.ri, ng.ri) if ng != null and ng.ri >= 0 and ng.straight else -1 - (int(car.id) & 0x3fffffff)
		if ahead <= 0.0:  # behind or at the centre and not held: it has cleared this box (spawns keep out of them)
			k += dir
			continue
		var stop: float = r.stops.get(k, DT_STOP) if r.has("stops") else DT_STOP
		var line_gap := ahead - stop
		var need_pause: bool = r.down and car.jdone != jk
		if need_pause:  # downtown: a full stop behind the crosswalk, 2-4 s (more while people wait), then ask for the box
			stop_gap = line_gap
			if line_gap < 1.2 and v < 1.0 and car.pause <= 0.0:
				car.jdone = jk
				car.pause = rng.randf_range(2.0, 4.0) + (2.0 if _waiting(GEO.at(l, sx)) else 0.0)
		elif ahead < stop + v * v / 10.0 + 1.5:  # decide while a firm stop (5 m/s2) is still possible
			var exit_ok: bool = lead == null or lead.v > 3.0 or lead_d - CAR_LEN > ahead + JOUT + 1.0
			# Two queued approaches can time out together. At a wide
			# junction still acquire the box before forcing a turn.
			var forced: bool = car.force and stop == DT_STOP
			if forced or _try_lock(car, jk, group, exit_ok or car.force, l, sx):
				car.jwait = 0.0
			else:
				stop_gap = line_gap
				waiting = true
				var jh = jl.get(jk)
				if jh != null and _now - jh.t < JAM_MAX * 0.5:  # the box is still turning over: a queue, not a jam
					car.jwait = 0.0
				elif v < 0.5:
					car.jwait += dt
					if car.jwait > JAM_MAX:
						_jam(car, jk)
		break
	if not waiting:
		car.jwait = 0.0
	# Clear remembered trail crossing once well past it (so a car looping back stops again).
	if car.tstop_k != NOJ and not car.tc_hold and car.xz.distance_squared_to(car.tstop_xz) > 25.0 * 25.0:
		car.tstop_k = NOJ
	# Extend trail-crossing pause while a pedestrian, cyclist, or rider is within 7 m of the crossing.
	if car.tc_hold and car.pause <= maxf(0.25, dt):
		if _crossing_busy(car.tstop_xz) and car.tc_yield_t < TC_YIELD_MAX:
			var add := maxf(0.0, 0.5 - car.pause)
			car.pause = 0.5
			car.tc_yield_t += add
		else:
			car.tc_hold = false
	# trail crossings: stop TC_STOP m short of the crossing (current road + next road lookahead), 2 s, then go
	if car.pause <= 0.0:
		var best_ahead := INF
		var best_k := NOJ
		var best_xz := Vector2.ZERO
		for sx in tcross(car.ri):
			var ahead: float = (sx - s) * dir
			if ahead > 0.0 and ahead < 60.0 and ahead < best_ahead:
				var cxz := GEO.at(l, sx)
				var ck := vkey(cxz)
				if ck != car.tstop_k:
					best_ahead = ahead
					best_k = ck
					best_xz = cxz
		if nx != null and nx.ri >= 0 and rem < 60.0:
			var nl: Dictionary = roads[nx.ri].line
			for sx in tcross(nx.ri):
				var ahead: float = rem + (sx - nx.s0) * nx.dir
				if ahead > 0.0 and ahead < 60.0 and ahead < best_ahead:
					var cxz := GEO.at(nl, sx)
					var ck := vkey(cxz)
					if ck != car.tstop_k:
						best_ahead = ahead
						best_k = ck
						best_xz = cxz
		if best_ahead < INF:
			var tg := best_ahead - TC_STOP
			if tg < 1.2 and v < 1.0:
				car.tstop_k = best_k
				car.tstop_xz = best_xz
				car.tc_hold = true
				car.tc_yield_t = 0.0
				car.pause = 2.0
			elif tg < stop_gap:
				stop_gap = tg
	# b40 ROBUST: the room this car has ahead (leader's bumper or its stop line): a holder that is about to stop with its tail in
	# a junction box is not "clearing" it (_clearing; check_traffic's overlaps at E McBee Ave / the living street off it)
	car.room = 0.0 if car.pause > 0.0 or car.obsb else minf(lead_d - CAR_LEN if lead != null else INF, stop_gap)  # obsb: a parked car / person ahead
	# --- longitudinal control (IDM), then the hard limits
	var vt: float = car.target
	if nx != null and nx.ri >= 0 and nx.slow and rem < 60.0:  # ease off for the turn
		vt = minf(vt, sqrt(36.0 + 4.0 * maxf(0.0, rem - 2.0)))
	var paused := false
	var acc: float
	if car.pause > 0.0:
		car.pause -= dt
		paused = true
		acc = -6.0 if v > 0.0 else 0.0
	elif vt < 0.3:
		acc = -6.0 if v > 0.0 else 0.0
	else:
		acc = maxf(-6.0, IDM_A * (1.0 - pow(v / vt, 4.0)))
	var brake := 0.0
	if lead != null:
		brake = idm_int(v, lead_d - CAR_LEN, v - lead.v, IDM_S0, IDM_T)
	if stop_gap < INF:
		brake = maxf(brake, idm_int(v, stop_gap, v, 0.3, 0.0))
	acc = clampf(acc - brake, -9.0, IDM_A)
	var vn := maxf(0.0, v + acc * dt)
	var ds := 0.5 * (v + vn) * dt
	if lead != null:  # never closer than MIN_GAP bumper to bumper, whatever the model asked for
		var room := maxf(0.0, lead_d - CAR_LEN - MIN_GAP)
		if ds > room:
			ds = room
			vn = minf(vn, ds / dt)
	if stop_gap < INF and ds > stop_gap + 1.5:
		ds = maxf(0.0, stop_gap + 1.5)
		vn = minf(vn, ds / dt)
	car.v = vn
	# --- stalled cars: never for ever (b35: held by a person standing in a living street or by a parked car counts too; only
	# the player holding it up is exempt: check_traffic's 110 s stand-still behind a browser on a living street)
	if vn < 0.3 and not paused and not (car.obsb and car.blocked > 0.0):
		car.stall += dt
		if car.stall > STALL_KILL and not car.dead and (car.stall > STALL_HARD or car.xz.distance_squared_to(_pos) > KEEP_R * KEEP_R):
			car.dead = true
			stats.stall_kill += 1
			_kill.append(car)
	else:
		car.stall = 0.0
	car.s += ds * dir
	if car.s < 0.0 or car.s > l.len:
		_next_road(car)
		r = roads[car.ri]
		l = r.line
	var moved := ds != 0.0 or sig != sig0
	if moved:
		var path := GEO.frame(l, car.s)
		var f2: Vector2 = path.x * car.dir
		car.xz = path.origin + GEO.right(f2) * _lane_at(car, car.s)
		car.yaw = GEO.yaw(f2)
	var at: Vector2 = car.xz
	if viewer == Vector2.INF: viewer = crowd.player_xz()
	var dpl := at.distance_squared_to(viewer)
	if car.node and dpl > NODE_FREE_R * NODE_FREE_R and not PerfTelemetry.deckcpu_off:
		_unnode(car)  # b40 DECKCPU: far again: back to the pool, an instanced model (_far_mm) as for any car this far
	elif car.node == null and dpl < NODE_R * NODE_R or car.node and moved:  # a car that stands still costs nothing to draw
		_visual(car, ds, viewer)

# b40 DECKCPU (Deck Ultra CPU): a car keeps its model node only while it is near; a node used to stay with its car until the
# car left the 330 m ring, so a ride through town left dozens of full models (two glbs, skeletons) moving at 20 Hz far
# behind. Beyond NODE_FREE_R (hysteresis over NODE_R) the node goes back to the pool and _far_mm draws the distant model,
# as it already does for every car spawned out there.
const NODE_R := 160.0
const NODE_FREE_R := 200.0
func _unnode(car: Dictionary):
	remove_child(car.node)
	if not pool.has(car.model): pool[car.model] = []
	pool[car.model].append(car.node)
	car.node = null

func _proximity(car: Dictionary, f: Vector2):
	var c := Vector2i(floori(car.xz.x / CAR_BIN), floori(car.xz.y / CAR_BIN))
	var rt := GEO.right(f)
	var best := CAR_BIN + 2.0
	var hit = null
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var cell := c + Vector2i(dx, dz)
			if not bins.has(cell): continue
			for o in bins[cell]:
				if o.id == car.id:
					continue
				var dd: Vector2 = o.xz - car.xz
				var fwd := dd.dot(f)
				if fwd > 0.3 and fwd < best and absf(dd.dot(rt)) < 2.4:
					# Horizontal bins can see cars below the deck or its fitted approaches.
					var a: Dictionary = roads[car.ri]
					var b: Dictionary = roads[o.ri]
					if a.has("lower_key") and (b.has("fitted_span") or a.lower_key in b.get("below", EMPTY)): continue
					if b.has("lower_key") and (a.has("fitted_span") or b.lower_key in a.get("below", EMPTY)): continue
					best = fwd
					hit = o
	return hit

func _lane_clear(key: int, s: float) -> bool:
	for o in lanes.get(key, EMPTY):
		if absf(o.s - s) < 12.0:
			return false
	return true

# The junction box at vertex jk (centre l at sx): may this car have it? Cars of one road (either way) share it, a car that
# turns (or ends its road there) has it alone; the longest waiter is served before newcomers of another group.
func _try_lock(car: Dictionary, jk: Vector2i, group: int, exit_ok: bool, l: Dictionary, sx: float) -> bool:
	var q = jq.get(jk)
	if not exit_ok:  # no room beyond the box: not a reason to make others wait
		if q != null and q.id == car.id:
			jq.erase(jk)
		return false
	var h = jl.get(jk)
	var free: bool = h == null or h.c.is_empty() or (h.g == group and group >= 0)
	if not free and h != null and _clearing(h, jk):
		free = true
	var conflict := not free
	if free and q != null and q.id != car.id and q.g != group and _now - q.t > 1.5 and _now - q.t < 9.0 and by_id.has(q.id):
		free = false
	if free:
		# Transfer ownership only when the waiter actually enters.
		if h != null: h.g = group
		_grant(car, jk, group, l, sx)
		if q != null and q.id == car.id:
			jq.erase(jk)
	elif conflict and (q == null or q.id == car.id or _now - q.t >= 9.0 or not by_id.has(q.id)):
		jq[jk] = {"g": group, "id": car.id, "t": q.t if q != null and q.id == car.id else _now}
	return free

func _clearing(h: Dictionary, jk: Vector2i) -> bool:
	for id in h.c:
		var o = by_id.get(id)
		if o == null:
			continue
		var rec = null
		for x in o.holds:
			if x.k == jk:
				rec = x
		if rec == null:
			return false
		# A turn exposes a new lane and a fresh set of obstacles. A
		# prediction from the old lane can free the junction while the
		# turning car brakes for a parked car. Wait until its tail clears.
		if rec.ri != o.ri: return false
		var pastd: float = (o.s - rec.sx) * o.dir
		if pastd < 1.0 or (JOUT - pastd) / maxf(o.v, 0.5) > CLEAR_T:
			return false
		if o.get("room", INF) < JOUT - pastd + 1.0:  # b40: it stops before its tail is out of the box
			return false
		var ir: PackedFloat32Array = inter[o.ri]  # about to cross another box of this cluster: not leaving
		var ik: Array = inter_k[o.ri]
		for i in ir.size():
			if ik[i] == jk and (ir[i] - o.s) * o.dir > 0.5 and (ir[i] - o.s) * o.dir < 30.0:
				return false
	return true

func _holds(car: Dictionary, jk: Vector2i) -> bool:
	for h in car.holds:
		if h.k == jk:
			return true
	return false

func _grant(car: Dictionary, jk: Vector2i, group: int, l: Dictionary, sx: float):
	var h = jl.get(jk)
	if h == null:
		h = {"g": group, "c": [], "t": _now}
		jl[jk] = h
	elif h.c.is_empty():
		h.g = group
	h.t = _now
	h.c.append(car.id)
	car.holds.append({"k": jk, "ri": car.ri, "sx": sx, "xz": GEO.at(l, sx)})

# Give up one box (index i), or all of them.
func _release(car: Dictionary, i := -1):
	var hs: Array = car.holds
	for j in range(hs.size() - 1, -1, -1):
		if i < 0 or j == i:
			var h = jl.get(hs[j].k)
			if h != null:
				h.c.erase(car.id)
			hs.remove_at(j)

# A car has waited JAM_MAX s at a junction line: out of sight it just goes away (and takes a long-stalled holder with it);
# near the player it is let through after JAM_FORCE s.
func _jam(car: Dictionary, jk: Vector2i):
	var h = jl.get(jk)
	if h != null:
		for id in h.c.duplicate():
			var o = by_id.get(id)
			if o != null and not o.dead and o.v < 0.3 and o.stall > 3.0 and o.xz.distance_squared_to(_pos) > KEEP_R * KEEP_R:
				o.dead = true
				stats.holder_kill += 1
				_kill.append(o)
	if car.dead:
		return
	if car.xz.distance_squared_to(_pos) > KEEP_R * KEEP_R:
		car.dead = true
		stats.jam_kill += 1
		_kill.append(car)
	elif car.jwait > JAM_FORCE:
		car.force = true
		stats.forced += 1

func _purge():
	for k in jl.keys():
		if jl[k].c.is_empty():
			jl.erase(k)
	for k in jq.keys():
		if _now - jq[k].t > 9.0:
			jq.erase(k)

# Pick the road this car turns onto at the end of its own, ahead of time: its lane then has a leader across the joint.
func _plan(car: Dictionary):
	var l: Dictionary = roads[car.ri].line
	var end: Vector2 = l.pts[-1] if car.dir > 0 else l.pts[0]
	var opts: Array = adj.get(vkey(end), []).filter(func(x):
		if x[0] == car.ri: return false
		var dest: Dictionary = roads[x[0]]
		if dest.get("divided",false) and x[1]==dest.line.pts.size()-1: return false
		if bad(x[0]): return false
		if dest.cls == "living_street":
			var d := 1 if x[1] == 0 else (-1 if x[1] == dest.line.pts.size() - 1 else 0)
			if d != 0 and _narrow_busy(x[0], d): return false
		return true)
	if opts.is_empty() or _closed(end):  # A junction inside a closed street is a dead end.
		car.nxt = {"ri": -1}  # dead end: U-turn
		return
	var o: Array = opts[rng.randi() % opts.size()]
	var nl: Dictionary = roads[o[0]].line
	var ndir: int = 1 if o[1] == 0 or roads[o[0]].get("divided",false) else (-1 if o[1] == nl.pts.size() - 1 else (1 if rng.randf() < 0.5 else -1))
	var t_out: Vector2 = GEO.tangent(l, l.len if car.dir > 0 else 0.0) * car.dir
	var t_in: Vector2 = GEO.tangent(nl, nl.cum[o[1]]) * ndir
	var inner: bool = car.get("lane", 0.) < 0. and roads[o[0]].get("parallel", false)
	car.nxt = {"ri": o[0], "dir": ndir, "inner": inner, "s0": nl.cum[o[1]], "slow": t_out.dot(t_in) < 0.8, "straight": t_out.dot(t_in) > 0.94}

func _next_road(car: Dictionary):
	if car.nxt == null:
		_plan(car)
	var nx: Dictionary = car.nxt
	car.nxt = null
	if nx.ri >= 0 and _narrow_busy(nx.ri, nx.dir):
		_plan(car)
		nx = car.nxt
		car.nxt = null
	if nx.ri < 0:
		var l: Dictionary = roads[car.ri].line
		# A closure on a divided road has no reverse lane. Let the
		# normal ambient pool retire this car instead of a wrong-way trip.
		if roads[car.ri].get("divided",false):
			car.dead = true
			_kill.append(car)
		else:
			var old_k: int = car.ri * 2 + (1 if car.dir > 0 else 0)
			if lanes.has(old_k): lanes[old_k].erase(car)
			car.dir = -car.dir  # dead end: U-turn
			var new_k: int = car.ri * 2 + (1 if car.dir > 0 else 0)
			if lanes.has(new_k): lanes[new_k].append(car)
			else: lanes[new_k] = [car]
		car.s = clampf(car.s, 0.0, l.len)
		car.tstop_k = NOJ
		car.tc_hold = false
		return
	var okey := _lane_key(car.ri, car.dir, car.lane < 0.)
	if lanes.has(okey):
		lanes[okey].erase(car)
	_enter(car, nx.ri, nx.inner)
	car.dir = nx.dir
	var nkey := _lane_key(car.ri, car.dir, nx.inner)
	if lanes.has(nkey): lanes[nkey].append(car)
	else: lanes[nkey] = [car]
	car.s = nx.s0
	car.force = false
	car.stall = 0.0

func _visual(car: Dictionary, distance: float, viewer := Vector2.INF):
	var placed: bool = car.node == null
	if placed:
		if car.model == "": return
		var arr: Array = pool.get(car.model, [])
		car.node = arr.pop_back() if not arr.is_empty() else _build(car.model)
		add_child(car.node)
		for m in car.node.get_meta("mats"):
			m.set_shader_parameter("paint", car.paint)
	var n: Node3D = car.node
	var at: Vector2 = car.xz
	var dp := at.distance_to(crowd.player_xz() if viewer == Vector2.INF else viewer)
	# ground re-sampled every metre (perf round), every 3 m past MID_R (b40 DECKCPU: a far car's height error is sub-pixel)
	n.transform = Transform3D(Basis(Vector3.UP, car.yaw), Vector3(at.x, _gy(car, 1.0 if dp < MID_R or PerfTelemetry.deckcpu_off else 3.0), at.y))  # main.ground: the street surface (ribbon lift incl.)
	if placed:
		n.reset_physics_interpolation()  # a pooled car may have last been on another street
	car.wheel += distance
	var rad: float = models[car.model][2]
	if dp > 90.0:
		return  # wheels: not visible spinning this far
	var skels: Array = n.get_meta("skels")
	if skels.size() > 1:  # the LOD the player sees (LOD0 < 60 m)
		skels = [skels[0] if dp < 60.0 else skels[1]]
	for sk: Skeleton3D in skels:
		if not sk.has_meta("wheels"):  # bones and their rest rotation, looked up once per skeleton
			var wheels := []
			for b in ["wheel_front_L", "wheel_front_R", "wheel_rear_L", "wheel_rear_R"]:
				var i := sk.find_bone(b)
				if i >= 0: wheels.append([i, sk.get_bone_rest(i).basis.get_rotation_quaternion()])
			sk.set_meta("wheels", wheels)
		var turn := Quaternion(Vector3.UP, -car.wheel / rad)
		for w: Array in sk.get_meta("wheels"):
			sk.set_bone_pose_rotation(w[0], w[1] * turn)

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
		if (a.kind == "sidewalk" or a.kind == "") and a.xz.distance_squared_to(j) < 49.0:
			return true
	return j.distance_squared_to(crowd.player_xz()) < 49.0

# Someone on foot, on a bike, or a rider/mover within 7 m of a trail crossing: hold before entering.
func _crossing_busy(at: Vector2) -> bool:
	for o: Array in _movers:
		if o[0].distance_squared_to(at) < 49.0:
			return true
	if crowd:
		for a in crowd.agents:
			if a.kind in ["trail", "sidewalk", "bike"] and a.xz.distance_squared_to(at) < 49.0:
				return true
		if at.distance_squared_to(crowd.player_xz()) < 49.0:
			return true
	return false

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

# --- far LOD (build 3): cars with no node (beyond FAR_R) draw as one MultiMesh of a low-poly car, refreshed at MM_HZ ---
var _mms := {}  # kind -> MultiMeshInstance3D
var _mm_t := 0.0
var far_drawn := 0  # check_traffic: instances drawn at the last refresh

# One surface per distant body. Match the cabin, axles and paint across
# the hand-off from the parked GLB (35/70 m) and pooled traffic (160+ m).
# Half width/length, belt, roof, glass stations, rolling radius, axles.
const CAR_KINDS := {
	"sedan": [.91, 2.325, .88, 1.46, -1.28, -.54, .66, 1.49, .32, -1.36, 1.36],
	"suv": [.93, 2.175, 1.0, 1.72, -1.26, -.65, 1.47, 1.98, .36, -1.25, 1.27],
	"pickup": [.99, 2.64, 1.13, 1.80, -1.43, -.88, .42, .65, .39, -1.60, 1.56],
	"van": [.97, 2.5, 1.13, 2.35, -1.86, -1.25, 2.18, 2.35, .36, -1.54, 1.46],
}
static var _car_meshes := {}

static func car_mesh(kind: String) -> ArrayMesh:
	if _car_meshes.has(kind):
		return _car_meshes[kind]
	var spec: Array = CAR_KINDS.get(kind, CAR_KINDS.sedan)
	var w: float = spec[0]
	var z: float = spec[1]
	var h: float = spec[2]
	var roof: float = spec[3]
	var r: float = spec[8]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# RGB is a fixed linear pigment. Alpha selects paint (1) or a lamp (-1).
	var paint := Color(0,0,0,1)
	var glass := Color(.107,.214,.265,0)
	var tire := Color(.042,.035,.035,0)
	var cream := Color(.95,.81,.56,0)
	var quad := func(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, outside: Vector3):
		var normal := (b-a).cross(c-a).normalized()
		st.set_uv(Vector2(col.r, col.g))
		st.set_uv2(Vector2(col.b, col.a))
		var flip := normal.dot(outside) > 0.0
		st.set_normal(normal if flip else -normal)
		for v in ([a,c,b,a,d,c] if flip else [a,b,c,a,c,d]):
			st.add_vertex(v)
	var ring := func(width: float, y: float, front: float, back: float) -> Array:
		return [Vector3(-width,y,front), Vector3(width,y,front), Vector3(width,y,back), Vector3(-width,y,back)]
	var sides := func(lo: Array, hi: Array, col: Color):
		for i in 4:
			var j := (i+1)%4
			quad.call(lo[i],lo[j],hi[j],hi[i],col,[Vector3.FORWARD,Vector3.RIGHT,Vector3.BACK,Vector3.LEFT][i])
	var base: Array = ring.call(w-.045,.21,-z,z)
	var shoulder: Array = ring.call(w,h-.1,-z,z)
	var belt: Array = ring.call(w-.084,h,-z+.11,z-.11)
	var sill: Array = ring.call(w-.084,h,spec[4],spec[7])
	var cap: Array = ring.call(w-.17,roof-.088,spec[5],spec[6])
	var top: Array = ring.call(w-.20,roof,spec[5]+.05,spec[6]-.05)
	sides.call(base, shoulder, paint)
	sides.call(shoulder, belt, paint)
	quad.call(base[0],base[1],base[2],base[3],tire,Vector3.DOWN)
	quad.call(belt[0],belt[1],sill[1],sill[0],paint,Vector3.UP)
	quad.call(sill[3],sill[2],belt[2],belt[3],tire if kind=="pickup" else paint,Vector3.UP)
	sides.call(sill,cap,glass)
	var roof_color := paint if kind=="sedan" else cream
	sides.call(cap,top,roof_color)
	quad.call(top[0],top[1],top[2],top[3],roof_color,Vector3.UP)
	for s in [-1.0, 1.0]:
		var side := Vector3(s,0,0)
		if kind != "pickup":
			var a: Vector3 = side*(w-.078) + Vector3.UP*h
			var b: Vector3 = side*(w-.164) + Vector3.UP*(roof-.088)
			quad.call(a+Vector3.FORWARD*.12,b+Vector3.FORWARD*.12,b,a,paint,side)
			if kind=="van":
				quad.call(a,b,b+Vector3.BACK*2.08,a+Vector3.BACK*2.26,cream,side)
		for end in [-1.0, 1.0]:
			var normal := Vector3(0,0,end)
			var lamp := Color(1,.82,.49,-1) if end < 0 else Color(.86,.058,.028,-1)
			var center := Vector3(s*(w-.32),h-.24,end*(z+.028))
			var u := Vector3.RIGHT*.15
			var v := Vector3.UP*.086
			quad.call(center-u-v,center+u-v,center+u+v,center-u+v,lamp,normal)
		for axle: float in [spec[9], spec[10]]:
			var center := Vector3(s*(w+.03),r,axle)
			var u := Vector3.BACK*r
			var v := Vector3.UP*r
			var lower := center-v
			quad.call(center-u*.52-v,center+u*.52-v,center+u*.52+v,center-u*.52+v,tire,side)
			for t in [-1.,1.]:
				var a: Vector3 = lower+u*.52*t
				var b: Vector3 = center+u*t-v*.24
				quad.call(a,b,center+u*t+v*.5,center+u*.52*t+v,tire,side)
				quad.call(a,b,b-side*.21,a-side*.21,tire,Vector3(0,-1,t))
			center += side*.016
			u *= .405
			v *= .405
			quad.call(center-u-v,center+u-v,center+u+v,center-u+v,cream,side)
	var front := Vector3(0,h-.26,-z-.025)
	var span := Vector3.RIGHT*.37
	var rise := Vector3.UP*.11
	quad.call(front-span-rise,front+span-rise,front+span+rise,front-span+rise,tire,Vector3.FORWARD)
	st.index()
	var mesh := st.commit()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/v2/vehicles/ambient_vehicle_far.gdshader")
	mesh.surface_set_material(0, mat)
	_car_meshes[kind] = mesh
	return mesh

func _gy(car: Dictionary, thresh: float) -> float:  # the road surface under a car, re-sampled once it has moved `thresh` m
	if car.xz.distance_squared_to(car.get("gxz", Vector2.INF)) > thresh * thresh:
		car.gxz = car.xz
		var base_y: float = crowd.main.ground(car.xz, false, false).y
		var world: Node = crowd.main.get_node_or_null("World")
		# A horizontal deck probe can also hit the interstate from the street below.
		var below: bool = car.has("ri") and (
			(I85_UNDERPASS.has_point(car.xz) and roads[car.ri].cls == "tertiary") or
			roads[car.ri].get("under_span", false))
		var bridge_y: float = world.bridge_road_y(car.xz, false) if world and not below else -INF
		# The road ribbon sits at world.Y.roads (4.5 cm above grade), with +1.3 cm on Main.
		var main_st: bool = car.has("ri") and roads[car.ri].get("main", false)
		var road_y: float = float(world.Y.roads) if world and world.get("Y") != null else 0.045
		var main_lift: float = float(world.MAIN_ST_LIFT) if world and world.get("MAIN_ST_LIFT") != null else 0.013
		car.gy = maxf(base_y, bridge_y) + (road_y + main_lift if main_st else road_y)
	return car.gy

const MM_KIND := {"sedan": "sedan", "small_suv": "suv", "pickup": "pickup", "delivery_van": "van"}

func _far_mm(dt: float):
	_mm_t -= dt
	if _mm_t > 0.0:
		return
	_mm_t = 1.0 / MM_HZ
	if _mms.is_empty():
		for kind in CAR_KINDS:
			var mi := MultiMeshInstance3D.new()
			mi.name = "far_cars_" + kind
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = car_mesh(kind)
			mm.instance_count = MM_MAX
			mm.visible_instance_count = 0
			mi.multimesh = mm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.custom_aabb = AABB(Vector3(-30000, -500, -30000), Vector3(60000, 1000, 60000))  # instances move; no per-refresh AABB
			add_child(mi)
			_mms[kind] = mi
	var n := {}
	for kind in _mms:
		n[kind] = 0
	var rider: Vector2 = crowd.player_xz() if cut_hold and crowd and crowd.has_method("player_xz") else Vector2.INF
	for car in cars:
		if car.node != null or car.dead:
			continue
		if cut_hold and _cut_near(car.xz, rider):
			continue
		if not crowd._zones.is_empty() and crowd.in_exclusion(car.xz, 4.0):
			continue
		var kind: String = MM_KIND.get(car.model, "sedan")
		var i: int = n[kind]
		if i >= MM_MAX:
			continue
		var mm: MultiMesh = _mms[kind].multimesh
		var facing := Basis(Vector3.UP, car.yaw)
		mm.set_instance_transform(i, Transform3D(facing, Vector3(car.xz.x, _gy(car, 6.0), car.xz.y) - facing.z * (car.v * car.far_dt)))
		mm.set_instance_color(i, car.paint)
		n[kind] = i + 1
	far_drawn = 0
	for kind in _mms:
		_mms[kind].multimesh.visible_instance_count = n[kind]
		far_drawn += n[kind]
