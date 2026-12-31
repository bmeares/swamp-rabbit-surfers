extends Node3D
# b36 DISTRICT: the Falls Park Conference District (docs/CHECKPOINT-b36-district.md). One node under Main ("District",
# groups "district" + "collection_provider"). It owns:
#   the site       the real six-acre surface lot behind the Grand Bohemian (Falls / Vivian / Calvin / E Camperdown),
#                  fitted by assets-src/district/fit_site.py into district_site.json; the massing in district.json
#   the world      before: the lot as it is today (the world's own cars, lamps and buildings) plus pay kiosks and a
#                  "Future home of the Falls Park Conference District" sign; mid-build: the lot closed and empty (no
#                  cars: drivers use the nearby garages), fenced, with a "Lot closed for construction" sign, what is
#                  left of the lot (asphalt, poles, kiosks, old buildings) and what is built; after: the finished district and the Falls Park expansion,
#                  permanently (save.district.built). World parts are hidden through FIXES's World.set_district_cleared.
#   the work       b93: Knox's finale plays the build as jobs in the world (district/jobs/: the wrecking ball, the
#                  bulldozer, the excavator, the tower crane, turf, trees, paths); district/jobs/finale.gd also runs the
#                  plaque's rebuild and a free-play build. Every job saves into save.district as it happens.
# State: save.district {v, unlocked, stage, done {id: true}, dig {id: 0..1}, placed {id: {u, v, rot, fit, iou, medal}},
#                       paths {id: n}, drawn {id: [[x, z]...]}, stars, clear_secs, built, started, best_medal}.
#
# API (content wiring calls these defensively through the "district" group):
#   start_build(opts := {}) -> bool   b93: hands over to the finale's jobs (opts.replay rebuilds a built district)
#   is_built() / stage() / stage_done(id) / progress() -> Dictionary / summary() -> Dictionary
#   unlock()                          shows the "Build the District" prompt at the sign (old saves, free play)
#   mark_built(auto_layout := true)   finishes the district on the planners' pads (old saves that finished Knox)
#   reset(), active() -> bool, quotes() -> {knox, shannon}
signal finished(summary: Dictionary)

const DATA := "res://district/district.json"
const SITE := "res://district/district_site.json"
const VIEW = preload("res://district/district_view.gd")
const RULES = preload("res://district/jobs/rules.gd")
var STAGES := ["clear", "dig", "conference", "hotel", "offices", "homes", "park", "done"]  # from district.json "stages" + "done"
const PROMPT_R := 9.0

var main: Node
var data: Dictionary = {}
var site: Dictionary = {}
var origin := Vector2.ZERO
var U := Vector2.RIGHT
var N := Vector2.DOWN
var frame := Transform3D.IDENTITY     # site frame (u = local X, v = local Z) at y 0
var ring := PackedVector2Array()      # world xz
var ring_local := PackedVector2Array()
var lots: Array = []                  # PackedVector2Array world rings
var poles: Array = []                 # {id, xz}
var kiosks: Array = []
var olds: Array = []                  # {id, pts PackedVector2Array, h, xz}
var patches: Array = []               # {id, rect [u0, v0, u1, v1], xz, y, below: the patch downhill of it ("" at the low end)}
var zones: Array = []                 # b37: asphalt zones {id, patches [ids], xz, y, below}
var pole_groups: Array = []           # b37: light-pole stands {id, members [pole ids], xz}
var _site_built := false
var view: Node3D
var _ready_world := false
var _tick := 0.0
var _host_parts := {}                 # part -> bool (what we asked World to hide)
var _toasted := false

func _ready():
	name = "District"
	add_to_group("district")
	add_to_group("collection_provider")
	if main == null: main = get_parent()
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	site = JSON.parse_string(FileAccess.get_file_as_string(SITE))
	STAGES = []
	for sg in data.stages: STAGES.append(str(sg.id))
	STAGES.append("done")
	origin = _v2(data.frame.origin)
	U = _v2(data.frame.u).normalized()
	N = Vector2(-U.y, U.x)
	frame = Transform3D(Basis(Vector3(U.x, 0, U.y), Vector3.UP, Vector3(N.x, 0, N.y)), Vector3(origin.x, 0, origin.y))
	for p in site.site_ring:
		ring.append(_v2(p))
		ring_local.append(to_local_uv(_v2(p)))
	for l in site.lots:
		var r := PackedVector2Array()
		for q in l.ring: r.append(_v2(q))
		if r.size() > 1 and r[0] == r[-1]: r.remove_at(r.size() - 1)
		lots.append(r)
	for i in site.lamps.size():
		poles.append({"id": "pole_%d" % i, "xz": _v2(site.lamps[i])})
	for i in data.before.kiosks.size():
		kiosks.append({"id": "kiosk_%d" % i, "xz": to_world_uv(_v2(data.before.kiosks[i]))})
	for o in site.old_buildings:
		var pts := PackedVector2Array()
		for q in o.pts: pts.append(_v2(q))
		if pts.size() > 1 and pts[0] == pts[-1]: pts.remove_at(pts.size() - 1)
		var c := Vector2.ZERO
		for q in pts: c += q
		olds.append({"id": str(o.id), "pts": pts, "h": float(o.height_m), "xz": c / maxf(1.0, pts.size())})

static func _v2(a) -> Vector2:
	return Vector2(float(a[0]), float(a[1]))

func to_world_uv(l: Vector2) -> Vector2:
	return origin + U * l.x + N * l.y

func to_local_uv(w: Vector2) -> Vector2:
	var d := w - origin
	return Vector2(d.dot(U), d.dot(N))

func gy(xz: Vector2) -> float:
	if main and main.has_method("ground"):
		return float(main.ground(xz, false, false).y)
	return 0.0

func spec(id: String) -> Dictionary:
	for b in data.buildings:
		if str(b.id) == id: return b
	return {}

func quotes() -> Dictionary:
	return data.quotes

# --- save --------------------------------------------------------------------------------------------------------------
func st() -> Dictionary:
	return main.econ.get(multiplayer.get_unique_id(), main.save) if main and "econ" in main else {}

func state() -> Dictionary:
	var s := st()
	if not s.get("district") is Dictionary:
		# let content repair this save first (it flags 2.14 saves that finished Knox before the district existed)
		var c = main.get("content") if main else null
		if c and c.has_method("st"): c.st()
		s = st()
	if not s.get("district") is Dictionary: s.district = {}
	var d: Dictionary = s.district
	if not d.has("v"): d.v = 1
	if not STAGES.has(str(d.get("stage", ""))): d.stage = "clear"
	for k in ["done", "dig", "placed", "paths"]:
		if not d.get(k) is Dictionary: d[k] = {}
	if not d.has("stars"): d.stars = 0
	if not d.has("built"): d.built = false
	return d

func commit(text := ""):
	if main == null: return
	var s := st()
	var uid := multiplayer.get_unique_id()
	if "econ" in main and main.econ.has(uid) and main.has_method("set_save"):
		main.set_save.rpc_id(uid, s, text if text != "" else main.msg)
	else:
		main.save = s
		if text != "": main.msg = text
		if "SAVE" in main:
			preload("res://save_file.gd").write(main.SAVE, main.save)

func is_built() -> bool:
	return bool(state().get("built", false))

func stage() -> String:
	return str(state().stage)

func stage_done(id: String) -> bool:
	if is_built(): return true
	return STAGES.find(stage()) > STAGES.find(id)

func finale() -> Node:
	var c = main.get("content") if main else null
	return c.get("district_finale") if c else null

# A rebuild or free-play build is running (its scratch state is what the world shows).
func active() -> bool:
	var f := finale()
	return f != null and f.free_active() and not f.free_run.tasks.has("lap")

func unlock():
	var d := state()
	if bool(d.get("unlocked", false)): return
	d.unlocked = true
	commit("")

func reset():
	var s := st()
	s.district = {}
	state()
	commit("")
	refresh_world()

# --- the site's task lists ---------------------------------------------------------------------------------------------
func _ensure_site():
	if _site_built or not _ready_world: return
	_site_built = true
	# asphalt patches: 22 m cells of the site frame whose centre is on a lot, off Webster St
	var b := _local_bounds()
	var cell := 22.0
	var u := floorf(b.position.x / cell) * cell
	while u < b.end.x:
		var v := floorf(b.position.y / cell) * cell
		while v < b.end.y:
			var cl := Vector2(u + cell * 0.5, v + cell * 0.5)
			var cw := to_world_uv(cl)
			if absf(cl.y) > 9.0 and _on_lot(cw) and Geometry2D.is_point_in_polygon(cw, ring):
				var r := [u, v, u + cell, v + cell]
				if cl.y > 0.0: r[1] = maxf(r[1], 8.0)
				else: r[3] = minf(r[3], -8.0)
				var cell_i := Vector2i(roundi(u / cell), roundi(v / cell))
				patches.append({"id": "asp_%d_%d" % [cell_i.x, cell_i.y], "cell": cell_i, "rect": r, "xz": cw, "y": gy(cw), "below": ""})
			v += cell
		u += cell
	_drainage()
	_make_zones()
	_make_pole_groups()

# b37: fewer, bigger jobs. The 22 m asphalt patches group into zones of about 2 x 2 (a bulldozer pushes a zone into a pile),
# and the light poles into stands about 70 m across (a wrecking ball takes a stand). The drainage order is kept between
# zones: a zone is free once the lower zone it drains to is up (strictly ordered, so the lowest zone left is always free).
func _make_zones():
	zones.clear()
	var by_key := {}
	for pa in patches:
		var k := Vector2i(floori(pa.cell.x / 2.0), floori(pa.cell.y / 2.0))
		if not by_key.has(k): by_key[k] = []
		by_key[k].append(pa)
	var keys: Array = by_key.keys()
	keys.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for k in keys:
		var xz := Vector2.ZERO
		var y := 0.0
		var ids := []
		for pa in by_key[k]:
			xz += pa.xz
			y += float(pa.y)
			ids.append(str(pa.id))
		var n := float(by_key[k].size())
		zones.append({"id": "zone_%d_%d" % [k.x, k.y], "key": k, "patches": ids, "xz": xz / n, "y": y / n, "below": "", "north": float(by_key[k][0].rect[1]) < 0.0})
	var zk := {}
	for z in zones: zk[z.key] = z
	for z in zones:
		var best := ""
		var best_k := _zone_key(z)
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0: continue
				var nb = zk.get(z.key + Vector2i(dx, dy))
				if nb == null or nb.north != z.north: continue  # Webster St splits them
				if _zone_key(nb) < best_k:
					best_k = _zone_key(nb)
					best = str(nb.id)
		z.below = best

func _zone_key(z: Dictionary) -> Array:
	return [snappedf(float(z.y), 0.01), str(z.id)]

func _make_pole_groups():
	pole_groups.clear()
	var by_key := {}
	for p in poles:
		var l := to_local_uv(p.xz)
		var k := Vector2i(floori(l.x / 70.0), floori(l.y / 70.0))
		if not by_key.has(k): by_key[k] = []
		by_key[k].append(p)
	var keys: Array = by_key.keys()
	keys.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for k in keys:
		var xz := Vector2.ZERO
		var ids := []
		for p in by_key[k]:
			xz += p.xz
			ids.append(str(p.id))
		pole_groups.append({"id": "poles_%d_%d" % [k.x, k.y], "members": ids, "xz": xz / float(by_key[k].size())})

func zone_by_id(id: String) -> Dictionary:
	for z in zones:
		if z.id == id: return z
	return {}

func patch_by_id(id: String) -> Dictionary:
	for pa in patches:
		if pa.id == id: return pa
	return {}

# Drainage order (Bennett: no towing; the clear-out is tearing up asphalt in drainage order). Each patch drains to its
# lowest lower neighbour (8-way, same side of Webster St); that one has to come up first. Heights are strictly ordered
# (ties broken by id), so the lowest patch left is always free: no deadlock.
func _drainage():
	var by_cell := {}
	for pa in patches: by_cell[pa.cell] = pa
	for pa in patches:
		var best := ""
		var best_k := _drain_key(pa)
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				if dx == 0 and dy == 0: continue
				var nb = by_cell.get(pa.cell + Vector2i(dx, dy))
				if nb == null or signf(float(nb.rect[1]) + 1.0) != signf(float(pa.rect[1]) + 1.0): continue  # Webster St splits them
				if _drain_key(nb) < best_k:
					best_k = _drain_key(nb)
					best = str(nb.id)
		pa.below = best

func _drain_key(pa: Dictionary) -> Array:
	return [snappedf(float(pa.y), 0.01), str(pa.id)]

func patch_below(id: String) -> String:
	for pa in patches:
		if pa.id == id: return str(pa.below)
	return ""

func _local_bounds() -> Rect2:
	var r := Rect2(ring_local[0], Vector2.ZERO)
	for p in ring_local: r = r.expand(p)
	return r

func _on_lot(w: Vector2) -> bool:
	for r in lots:
		if Geometry2D.is_point_in_polygon(w, r): return true
	return false

# The steepest grade along a path leg (site-frame ends), sampled every 2 m on the ground.
func path_grade(a: Vector2, b: Vector2) -> float:
	var wa := to_world_uv(a)
	var wb := to_world_uv(b)
	var n := maxi(1, ceili(wa.distance_to(wb) / 2.0))
	var worst := 0.0
	var prev := gy(wa)
	for i in range(1, n + 1):
		var q := wa.lerp(wb, float(i) / n)
		var y := gy(q)
		worst = maxf(worst, absf(y - prev) / (wa.distance_to(wb) / n))
		prev = y
	return worst

# Footprint overlap with the planners' pad (jobs/rules.gd): area(intersection) / area(union).
func fit_iou(id: String, u: float, v: float, rot: float) -> float:
	return RULES.fit_iou(spec(id), u, v, rot)

func fit_medal(iou: float) -> String:
	var m: Dictionary = data.meter.medals.fit
	if iou >= float(m.gold): return "gold"
	if iou >= float(m.silver): return "silver"
	if iou >= float(m.bronze): return "bronze"
	return ""

static func medal_stars(medal: String) -> int:
	return {"gold": 3, "silver": 2, "bronze": 1}.get(medal, 0)

func clear_medal(secs: float) -> String:
	var m: Dictionary = data.meter.medals.clear_secs
	if secs <= float(m.gold): return "gold"
	if secs <= float(m.silver): return "silver"
	return "bronze"

func district_medal(s := {}) -> Dictionary:
	var d: Dictionary = s if not s.is_empty() else state()
	var p := progress(d)
	var stars := int(d.get("stars", 0))
	var cm := clear_medal(float(d.get("clear_secs", 0.0)))
	var g: Dictionary = data.meter.medals.district.gold
	var medal := "bronze"
	if stars >= int(data.meter.medals.district.silver.stars): medal = "silver"
	if stars >= int(g.stars) and medal_stars(cm) >= medal_stars(str(g.clear)) and int(p.people) >= int(g.people): medal = "gold"
	return {"medal": medal, "stars": stars, "max_stars": 3 * data.buildings.size(), "clear": cm, "clear_secs": float(d.get("clear_secs", 0.0)), "people": int(p.people), "people_gold": int(g.people)}

func recompute_stars(d: Dictionary):
	var n := 0
	for id in d.placed: n += medal_stars(str(d.placed[id].get("medal", "")))
	d.stars = n

# --- the meter ---------------------------------------------------------------------------------------------------------
func surface_spaces() -> int:
	return int(roundf(float(site.lot_area_m2) / float(data.before.stall_m2) / 10.0) * 10.0)

func lawn_poly(l: Dictionary) -> PackedVector2Array:
	var p := PackedVector2Array()
	for q in l.pts: p.append(_v2(q))
	return p

func lawn_centre(l: Dictionary) -> Vector2:
	var c := Vector2.ZERO
	for q in l.pts: c += _v2(q)
	return c / maxf(1.0, l.pts.size())

func park_acres_total() -> float:
	var a := 0.0
	for l in data.park.lawns:
		a += _poly_area(lawn_poly(l))
	var pl := PackedVector2Array()
	for q in data.park.plaza: pl.append(_v2(q))
	a += _poly_area(pl)
	return a / 4046.86

static func _poly_area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[i]
		var r := p[(i + 1) % p.size()]
		a += q.x * r.y - r.x * q.y
	return absf(a) * 0.5

func progress(s := {}) -> Dictionary:
	var d: Dictionary = s if not s.is_empty() else state()
	var spaces := surface_spaces()
	var left := 0
	for pa in patches:
		if not d.done.has(pa.id): left += 1
	var surface := spaces if patches.is_empty() else int(roundf(float(spaces) * left / patches.size()))
	if STAGES.find(str(d.stage)) > 0 or bool(d.get("built", false)): surface = 0
	var dug := 0.0
	for g in data.garage.sections: dug += clampf(float(d.dig.get(g.id, 0.0)), 0.0, 1.0)
	dug /= maxf(1.0, data.garage.sections.size())
	var under := int(roundf(float(data.garage.spaces) * dug / 10.0) * 10.0)
	if dug >= 1.0: under = int(data.garage.spaces)
	var people := 0
	var fp := float(data.meter.get("fit_people", 0.0))
	for b in data.buildings:
		if d.placed.has(b.id):
			var pl: Dictionary = d.placed[b.id]
			var iou := float(pl.get("iou", 1.0 if pl.get("fit", false) else 0.6))
			people += int(float(b.people) * (1.0 - fp * (1.0 - iou)))
	var lawn_a := 0.0
	for l in data.park.lawns:
		if d.done.has(l.id):
			lawn_a += _poly_area(lawn_poly(l))
	var park_done := lawn_a > 0.0
	if lawn_a > 0.0:
		var pl := PackedVector2Array()
		for q in data.park.plaza: pl.append(_v2(q))
		lawn_a += _poly_area(pl)
	var acres := lawn_a / 4046.86
	if park_done: people += int(float(data.meter.park_visitors) * acres / maxf(0.01, park_acres_total()))
	return {"surface_spaces": surface, "underground": under,
		"people": people, "park_acres": snappedf(acres, 0.1), "park_acres_total": snappedf(park_acres_total(), 0.1),
		"stars": int(d.get("stars", 0)), "dug": dug}

func summary() -> Dictionary:
	var p := progress()
	p.built = is_built()
	p.stage = stage()
	p.placed = state().placed.duplicate(true)
	return p

# --- the world ---------------------------------------------------------------------------------------------------------
func _process(dt: float):
	_meet_t -= dt
	if _meet_t <= 0.0 and _ready_world:
		_meet_t = 0.2
		meeting_tick()
	_tick -= dt
	if _tick > 0.0: return
	_tick = 0.5
	if not _ready_world:
		if main and main.get("world_ready") and main.get_node_or_null("World") != null:
			_ready_world = true
			_ensure_site()
			refresh_world()
		return
	_legacy_tick()
	# Knox's Break ground act closes the lot before the first job (Bennett: no towing; the lot is already closed and
	# empty when the groundbreaking starts, fenced, with its "Lot closed for construction" sign)
	if view and not active() and presentation() != view.pres:
		refresh_world()

func host() -> Node:
	return main.get_node_or_null("World") if main else null

func _host_set(parts: Dictionary):
	var w := host()
	if w == null or not w.has_method("set_district_cleared"): return
	for part in ["cars", "lamps", "buildings", "roads", "lots"]:
		var want: bool = bool(parts.get(part, false))
		if bool(_host_parts.get(part, false)) == want and _host_parts.has(part): continue
		_host_parts[part] = want
		w.set_district_cleared(ring, want, [part])

func host_ok() -> bool:
	var w := host()
	return w != null and w.has_method("set_district_cleared")

# The presentation for the saved state: "before" (the real lot), "site" (construction: the lot closed, empty and
# fenced), "built". The lot closes as soon as the build is under way: a build started, any job done, or Knox's
# Break ground step is the current one (the groundbreaking scene plays in front of the closed lot).
func presentation(s := {}) -> String:
	var d: Dictionary = s if not s.is_empty() else state()
	if bool(d.get("built", false)): return "built"
	if not d.done.is_empty() or str(d.stage) != "clear" or active() or bool(d.get("started", false)): return "site"
	if (s.is_empty() or is_same(s, st().get("district"))) and story_step_active(): return "site"  # the live save, not a replay copy
	return "before"

func refresh_world(s := {}):
	if not _ready_world: return
	var d: Dictionary = s if not s.is_empty() else state()
	_ensure_site()
	var pres := presentation(d)
	# Old automatic completions only populated the buildings. Fill in the public
	# space on load, keeping custom routes and earned medals intact.
	if pres == "built":
		for l in data.park.lawns: d.done[l.id] = true
		for i in data.park.trees.size(): d.done["tree_%d" % i] = true
		for path in data.park.paths: d.paths[path.id] = path.nodes.size() - 1
		d.done.overlook = true
		for bay in data.garage.sections: d.dig[bay.id] = 1.0
	if pres == "before":
		_host_set({})
	else:
		# Webster St (inside the block) and Calvin St's stub south of it close once the conference center goes up
		var roads := pres == "built" or STAGES.find(str(d.stage)) >= STAGES.find("conference")
		# the parking asphalt goes when the whole site turns to dirt (view._lot_remains)
		_host_set({"cars": true, "lamps": true, "buildings": true, "roads": roads, "lots": pres == "built" or STAGES.find(str(d.stage)) >= 1})
	if view == null:
		view = VIEW.new()
		view.district = self
		add_child(view)
	view.build(pres, d, active())

# --- building (b93: the finale's jobs, district/jobs/) ------------------------------------------------------------------
func can_start() -> String:
	if main == null or main.me() == null: return "No rider."
	if active(): return "Already building."
	if not _ready_world: return "The city is still loading."
	if main.lifestyle and main.lifestyle.inside: return "Head outside first."
	if finale() == null: return "The district crew isn't here."
	return ""

# Rebuild a built district for a better medal (the building acts on a scratch copy; the better layout is kept), or
# a free-play build of whatever is left. The story's own steps never come through here.
func start_build(opts := {}) -> bool:
	var why := can_start()
	if why != "":
		if main: main.msg = why
		return false
	_ensure_site()
	return finale().start_free({"replay": bool(opts.get("replay", false)) or is_built()})

# A stage's work is done (old tools still advance stages by hand).
func _stage_complete(id: String):
	var d := state()
	var i := STAGES.find(id)
	if i >= 0 and STAGES.find(str(d.stage)) <= i: d.stage = STAGES[i + 1]
	commit("")

# The district opens: built for good. A rebuild (`s` is its scratch copy) keeps its layout only when it earned more
# planner's stars, so a rebuild never costs a medal.
func _finish(s: Dictionary) -> Dictionary:
	var d := state()
	if not is_same(s, d) and int(s.get("stars", 0)) >= int(d.get("stars", 0)):
		d.placed = s.placed.duplicate(true)
		d.stars = int(s.stars)
		var a := float(d.get("clear_secs", 0.0)); var b := float(s.get("clear_secs", 0.0))
		d.clear_secs = b if a <= 0.0 else (minf(a, b) if b > 0.0 else a)
	d.stage = "done"
	d.built = true
	commit("")
	refresh_world()
	var sm := summary()
	finished.emit(sm)
	return sm

# Old saves that finished Knox before b36, or a scripted skip: the planners' layout, all at once.
func mark_built(auto_layout := true):
	_ensure_site()
	var d := state()
	if auto_layout:
		for b in data.buildings:
			if not d.placed.has(b.id):
				d.placed[b.id] = {"u": float(b.pad.u), "v": float(b.pad.v), "rot": float(b.pad.rot), "fit": true, "iou": 1.0, "medal": "gold"}
	d.stage = "done"
	d.built = true
	commit("")
	refresh_world()

# --- the sign prompt (main.gd: Use + prompt) ---------------------------------------------------------------------------
func sign_xz() -> Vector2:
	return to_world_uv(Vector2(float(data.before.sign.u), float(data.before.sign.v)))

func _near_sign(p: Node3D) -> bool:
	if p == null: return false
	return Vector2(p.global_position.x, p.global_position.z).distance_to(sign_xz()) < PROMPT_R

func _story_done() -> bool:
	var c = main.get("content") if main else null
	return c != null and c.has_method("story_complete") and c.story_complete()

func available() -> bool:
	return bool(state().get("unlocked", false)) or _story_done() or (main and main.has_method("free_play") and main.free_play())

# Knox's finale is at the lot (any act after the convoy): it owns the sign's prompt and Use, and the lot is closed.
func story_step_active() -> bool:
	var c = main.get("content") if main else null
	if c == null or not c.has_method("step"): return false
	var quests: Dictionary = c.st().get("quests", {})
	if not quests.has(RULES.QUEST) or not c.data.quests.has(RULES.QUEST): return false
	var sp: Dictionary = c.step(RULES.QUEST)
	return str(sp.get("type", "")) == RULES.STEP_TYPE and str(sp.get("task", "")) != "convoy"

func prompt(p: Node3D) -> String:
	if active() or not _ready_world or not _near_sign(p) or story_step_active(): return ""
	if is_built(): return "F: rebuild the district for a better medal" if available() else ""
	if not available(): return "Future home of the Falls Park Conference District"
	return "F: Build the District · %s" % _stage_name(stage())

func use(p: Node3D) -> bool:
	if active() or not _near_sign(p) or not available() or story_step_active(): return false
	return start_build({"replay": is_built()})

func _stage_name(id: String) -> String:
	for s in data.stages:
		if str(s.id) == id: return str(s.name)
	return "finished"

# --- music under a crew scene (Steve's background song at the groundbreaking: ambience, nobody performs) -------------
var _amb: AudioStreamPlayer
func play_ambience(path: String, db := -15.0):
	if not ResourceLoader.exists(path): return
	if _amb == null:
		_amb = AudioStreamPlayer.new()
		_amb.bus = "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
		add_child(_amb)
	_amb.stream = load(path)
	_amb.volume_db = -40.0
	_amb.play()
	create_tween().tween_property(_amb, "volume_db", db, 2.5)

func stop_ambience():
	if _amb == null or not _amb.playing: return
	var tw := create_tween()
	tw.tween_property(_amb, "volume_db", -40.0, 2.0)
	tw.tween_callback(_amb.stop)

# --- old saves that finished Knox before b36 (2.14): the district stands, and Knox has one more thing to show you ------
const LEGACY_SCENE := "district:one_more"
func _legacy_tick():
	var c = main.get("content") if main else null
	if c == null or main.free_play(): return
	var sv := st()
	if bool(sv.get("district_autobuild", false)):  # content._repair_quests: the save was past the old Knox stages
		sv.erase("district_autobuild")
		if not is_built(): mark_built()
		commit("")
	if not bool(sv.get("district_legacy", false)): return
	var cs = main.get("cutscenes")
	if cs == null or not cs.scenes.has(LEGACY_SCENE) or cs.seen(LEGACY_SCENE):
		sv.erase("district_legacy")
		return
	if c.has_method("is_free_exploration") and c.is_free_exploration() and not cs.active():
		sv.erase("district_legacy")
		commit("")
		cs.play(LEGACY_SCENE)

# --- Knox's meeting stays clear (Bennett: "Keep NPCs from walking through the area during Knox White meeting") -------
# From the walk-up (the rider within WALKUP_R of Knox while his pre scene or final talk is due) through the pre and
# post scenes and the ribbon-cutting, and while a crew scene plays at the district sign: ambient walkers, cyclists and
# cars keep out of the zone (FIXES's Crowd.set_exclusion_zone, called defensively), and wandering residents in it are
# hidden (the crew stays). Re-checked every 0.2 s; everything is restored when the meeting ends.
const MEETING_R := 55.0
const SCENE_R := 45.0
const WALKUP_R := 90.0
const CREW := ["knox_white", "main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "ty_houck", "calin_owens"]
var meeting_zones := {}      # id -> {center: Vector2, radius: float} (checks read it)
var _meet_hidden: Array[Node3D] = []
var _meet_t := 0.0

func _knox_spot() -> Vector2:
	var c = main.get("content") if main else null
	if c and c.npcs.has("knox_white") and is_instance_valid(c.npcs.knox_white):
		var k: Vector3 = c.npcs.knox_white.global_position
		return Vector2(k.x, k.z)
	var at = c.place("story:conference_plan") if c else null
	return Vector2(at.x, at.z) if at is Vector3 else Vector2(119.87, 94.95)

func _knox_meeting_due() -> bool:
	var c = main.get("content") if main else null
	if c == null or main.free_play(): return false
	var cs = main.get("cutscenes")
	if c.st().quests.has("q_knox_district"):
		var sp: Dictionary = c.step("q_knox_district")
		return str(sp.get("type", "")) == "talk_to"  # the last talk: the card, the ribbon-cutting and the finale follow
	var q: Dictionary = c.data.quests.get("q_knox_district", {})
	return not q.is_empty() and c.quest_available(q) and cs != null and not cs.seen("pre:q_knox_district")

func meeting_tick():
	var want := {}
	var cs = main.get("cutscenes") if main else null
	var playing: String = str(cs.playing) if cs and cs.active() else ""
	var p: Node3D = main.me() if main else null
	if playing in ["pre:q_knox_district", "post:q_knox_district"]:
		want["knox_meeting"] = {"center": _knox_spot(), "radius": MEETING_R}
	elif playing.begins_with("district:") and not (cs.scenes.get(playing, {}) as Dictionary).has("tour"):
		want["district_scene"] = {"center": sign_xz(), "radius": SCENE_R}
	elif p and _knox_meeting_due():
		var k := _knox_spot()
		if Vector2(p.global_position.x, p.global_position.z).distance_to(k) < WALKUP_R:
			want["knox_meeting"] = {"center": k, "radius": MEETING_R}
	var c = main.get("content") if main else null
	if c and is_instance_valid(c.get("mission_complete")) and c.mission_complete.has_method("active") and c.mission_complete.active() and meeting_zones.has("knox_meeting"):
		want["knox_meeting"] = meeting_zones.knox_meeting  # the victory card between the talk and the ribbon-cutting
	var crowd := get_node_or_null("/root/Crowd")
	for id in meeting_zones.keys():
		if not want.has(id):
			if crowd and crowd.has_method("set_exclusion_zone"): crowd.set_exclusion_zone(id, meeting_zones[id].center, meeting_zones[id].radius, false)
			meeting_zones.erase(id)
	for id in want:
		if not meeting_zones.has(id) or meeting_zones[id].center.distance_to(want[id].center) > 2.0:
			if crowd and crowd.has_method("set_exclusion_zone"): crowd.set_exclusion_zone(id, want[id].center, want[id].radius, true)
		meeting_zones[id] = want[id]
	# residents: hide the non-crew ones inside any zone; show again the ones we hid once they are out of every zone
	var keep: Array[Node3D] = []
	if c and not meeting_zones.is_empty():
		for id in c.npcs:
			if id in CREW: continue
			var n: Node3D = c.npcs[id]
			if not is_instance_valid(n): continue
			var q := Vector2(n.global_position.x, n.global_position.z)
			for z in meeting_zones.values():
				if q.distance_to(z.center) < float(z.radius):
					if n.visible: n.visible = false
					keep.append(n)
					break
	for n in _meet_hidden:
		if is_instance_valid(n) and n not in keep and not (cs and cs.active()): n.visible = true
	_meet_hidden = keep if (cs == null or not cs.active()) else _merge_hidden(keep)

func _merge_hidden(keep: Array[Node3D]) -> Array[Node3D]:
	var out: Array[Node3D] = keep.duplicate()
	for n in _meet_hidden:
		if is_instance_valid(n) and n not in out: out.append(n)
	return out

# --- collection --------------------------------------------------------------------------------------------------------
func collection_tab_title() -> String:
	return "District"

func collection_sections() -> Array:
	var p := progress()
	var d := state()
	var rows := []
	for s in data.stages:
		rows.append({"label": str(s.name), "value": "done" if stage_done(str(s.id)) else ("in progress" if str(d.stage) == str(s.id) and bool(d.get("started", false)) else ""), "done": stage_done(str(s.id))})
	var built_rows := []
	for b in data.buildings:
		var pl = d.placed.get(b.id)
		var md: String = str(pl.get("medal", "")) if pl is Dictionary else ""
		built_rows.append({"label": str(b.name), "value": ((md.capitalize() + " fit") if md != "" else ("built" if pl != null else "")), "done": pl != null})
	var meter := [
		{"label": "Surface parking spaces", "value": "%d" % p.surface_spaces, "done": p.surface_spaces == 0},
		{"label": "Cars underground", "value": "%d" % p.underground, "done": p.underground >= int(data.garage.spaces)},
		{"label": "People a day (estimate)", "value": "%d" % p.people, "done": p.people > 0},
		{"label": "Park added", "value": "%.1f acres" % p.park_acres, "done": p.park_acres > 0.0},
		{"label": "Planner's stars", "value": "%d / %d" % [p.stars, 3 * data.buildings.size()], "done": p.stars >= 3 * data.buildings.size()},
		{"label": "District medal", "value": str(d.get("best_medal", "")).capitalize(), "done": str(d.get("best_medal", "")) == "gold"}]
	return [{"title": "Build the District", "rows": rows}, {"title": "The buildings", "rows": built_rows}, {"title": str(data.meter.title), "rows": meter}]

# --- b38: the site gate and where a crew scene stands ----------------------------------------------------------------
# The hoarding has an open gate beside the "Future home" sign (district_view.GATE_R each way). A crew scene (the
# groundbreaking, plan review, lunch, first trees) is played from the gate mouth: the rider just outside the opening,
# facing in, so the crew arc stands inside the lot on open ground with no fence, sign or colliders between anyone.
# Returns {xz, face}: the rider spot (world xz) and the facing (unit xz toward the lot); {} when the site is not fenced.
func scene_stage() -> Dictionary:
	if view == null or not view.gate_xz.is_finite(): return {}
	var at: Vector2 = view.gate_xz + view.gate_out * 3.0
	return {"xz": at, "face": -view.gate_out}

# Moves the rider to the gate mouth for a crew scene; main / world_missions calls it just before cutscenes.play(scene).
func stage_scene_rider() -> bool:
	var p: Node3D = main.me() if main else null
	var s := scene_stage()
	if p == null or s.is_empty(): return false
	var at: Vector2 = s.xz
	var g: Vector3 = main.ground(at)
	if not g.is_finite(): return false
	p.global_position = g + Vector3.UP * 0.1
	if p is CharacterBody3D: p.velocity = Vector3.ZERO
	var f: Vector2 = s.face
	p.rotation.y = atan2(-f.x, -f.y)
	return true

# True when the site hoarding or a district sign stands between a and b (content/framing.gd asks it for every shot).
func sight_blocked(a: Vector3, b: Vector3) -> bool:
	return view != null and view.has_method("fence_between") and view.fence_between(a, b)
