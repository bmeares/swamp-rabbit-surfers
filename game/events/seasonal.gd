extends Node3D
# b36 SEASONS: seasonal events with limited collectibles (docs/CHECKPOINT-b36-seasons.md). Built on the Events
# autoload's calendar (events.gd: match_when, date(), set_date; its festivals, props and street closures stay its own)
# and lives under ExploreSecrets (secrets.gd adds it) for the save and toast helpers. Data: events/seasonal.json.
# Each event: cheap in-world decorations (one MultiMesh per look), one or two activities (visit, visit_props, collect,
# nights), a yearly stamp, a badge once every activity is done, and a decor item for HOME
# (call_group("home", "grant_item", id)). Nothing is lost by missing a year: progress carries over and every
# collectible comes back next season.
# Testing: SRS_SEASON_DATE=YYYY-MM-DD[@HH] or SRS_SEASON_EVENT=<id> jumps the calendar once the world is up;
# force_event(id) / force_date(y, m, d, h) do the same from a check.
# State: save.seasonal {stamps: {eid: [years]}, done: {"eid/aid": true}, found: {"eid/aid": [idx]},
#   year_found: {"eid/aid@year": [idx]}, nights: {"eid/aid": [days]}, badges: [eid], decor: [item ids], seen: {eid: year}}
const NOMA = preload("res://events/noma_concert.gd")
const TONIGHT = preload("res://events/tonight.gd")
const PARTY = preload("res://explore/party_pickup.gd")
var concert: NOMA
const DATA := "res://events/seasonal.json"
const GLINT = preload("res://explore/glint.gd")
const FP = preload("res://events/festival_props.gd")
const GREEN := preload("res://events/evergreen.gd")
const REEDY = preload("res://world/reedy_field.gd")
const PICK_R := 320.0         # collectibles are drawn within this many metres
const NUDGE_R := 110.0        # within this the colliders round a collectible have streamed: it is moved onto open ground

var sec: Node
var main: Node
var data: Dictionary = {}
var defs: Dictionary = {}
var order: Array = []
var active: Array = []
var decor: Dictionary = {}    # eid -> Node3D (its MultiMeshes)
var picks: Dictionary = {}    # "eid/aid" -> {idx: Node3D}
var _spots: Dictionary = {}   # "eid/aid" -> Array[Vector3] resolved item positions
var _nudged: Dictionary = {}  # "eid/aid" -> {idx: checked distance tier} spots checked with nearby collision loaded
var _visit_day: Dictionary = {}  # never carry part of a show into the next evening
var _visit: Dictionary = {}   # "eid/aid" -> seconds accumulated
var _prop_t: Dictionary = {}  # "eid/aid/propkey" -> seconds
var _tick := 0.0
var _t := 0.0
var _forced := false
var _drift_at := Vector2.INF
var _drift: MultiMeshInstance3D
var _ducks: MultiMeshInstance3D
var _duck_path: Array = []    # [Vector3, metres of water to each side] every 2 m along the Reedy from above the falls
var _duck_t := 0.0
var _fw_next := 0.0
var _river: PackedVector2Array

func _ready():
	name = "Seasonal"
	add_to_group("seasonal_events")
	add_to_group("collection_provider")
	if main == null and sec: main = sec.main
	data = JSON.parse_string(FileAccess.get_file_as_string(DATA))
	for e in data.events:
		defs[e.id] = e
		order.append(e.id)

func ev() -> Node:
	return get_node_or_null("/root/Events")

# --- save ------------------------------------------------------------------------------------------------

func st() -> Dictionary:
	return sec.st() if sec else main.save

func state() -> Dictionary:
	var s := st()
	if not s.get("seasonal") is Dictionary: s.seasonal = {}
	var g: Dictionary = s.seasonal
	for k in ["stamps", "done", "found", "year_found", "nights", "seen"]:
		if not g.get(k) is Dictionary: g[k] = {}
	for k in ["badges", "decor"]:
		if not g.get(k) is Array: g[k] = []
	return g

func _commit(text := ""):
	if sec: sec.commit(st(), text)

func season_year() -> int:  # an event over New Year counts for the year it began
	var e := ev()
	if e == null: return 0
	var d: Dictionary = e.date()
	return int(d.year) - (1 if int(d.month) == 1 else 0)

# --- calendar ----------------------------------------------------------------------------------------------

func _match(rules, d: int, h: float) -> bool:
	var e := ev()
	if e == null: return false
	if rules is Dictionary: rules = [rules]
	for r in rules:
		if e.match_when(r, d, h): return true
	return false

func is_active(eid: String) -> bool:
	return eid in active

func active_now() -> Array:
	var e := ev()
	if e == null: return []
	var d: int = e.now_day()
	var held: Array = e.story_held() if e.has_method("story_held") else []  # b40 FINALE: the festival Knox opened
	return order.filter(func(id): return id in held or _match(defs[id].when, d, 12.0))

# The next game day (from today) the event runs, as {day, date, in_days}; empty when never within 400 days.
func next_window(eid: String) -> Dictionary:
	var e := ev()
	if e == null: return {}
	var d0: int = e.now_day()
	for k in 400:
		if _match(defs[eid].when, d0 + k, 12.0):
			return {"day": d0 + k, "date": e.date(d0 + k), "in_days": k}
	return {}

func force_date(y: int, m: int, d: int, h: float):
	var e := ev()
	if e: e.set_date(y, m, d, h)
	_tick = 0.0
	_refresh()

# Jump the calendar to the next day the event runs (at its sample hour). Returns that date.
func force_event(eid: String) -> Dictionary:
	if not defs.has(eid): return {}
	var w := next_window(eid)
	if w.is_empty(): return {}
	var dt: Dictionary = w.date
	force_date(int(dt.year), int(dt.month), int(dt.day), float(defs[eid].get("sample_hour", 12.0)))
	return dt

func _apply_env_override():
	_forced = true
	var ds := OS.get_environment("SRS_SEASON_DATE")
	var es := OS.get_environment("SRS_SEASON_EVENT")
	if ds != "":
		var parts := ds.split("@")
		var ymd := parts[0].split("-")
		if ymd.size() == 3:
			force_date(int(ymd[0]), int(ymd[1]), int(ymd[2]), float(parts[1]) if parts.size() > 1 else 12.0)
	elif es != "":
		force_event(es)

# --- per frame -----------------------------------------------------------------------------------------------

func _process(dt: float):
	_t += dt
	var p: Node3D = main.me() if main else null
	if p == null or main.get_node_or_null("World") == null or ev() == null: return
	if not _forced: _apply_env_override()
	_tick -= dt
	if _tick <= 0.0:
		_tick = 0.5
		_refresh()
		_stream_picks()
		_stream_drift(p)
		if sec and not main.begin_pending and not main.travel_pending:
			TONIGHT.award(self)
			TONIGHT.follow(self, p)
	var ok: bool = sec != null and sec.can_collect(p)
	for eid in active:
		_activities(eid, p, dt, ok)
	_animate(dt, p)

func _refresh():
	var now := active_now()
	if now != active:
		_change_events(now)
	if concert and main.me():
		concert.listen(_in_when(act_def("noma_concerts","catch_shows")),main.me().global_position)

func _change_events(now: Array):
	for eid in active:
		if not eid in now: _end(eid)
	var fresh := now.filter(func(x): return not x in active)
	active = now
	for eid in fresh: _start(eid)

func _start(eid: String):
	var n := Node3D.new()
	n.name = "Decor_" + eid
	add_child(n)
	decor[eid] = n
	for dd in defs[eid].get("decor", []):
		_place_decor(n, eid, dd)
	if defs[eid].has("race"): _build_ducks(n)
	var g := state()
	var y := season_year()
	if int(g.seen.get(eid, 0)) != y and sec:
		g.seen[eid] = y
		var back := "Welcome back! " if g.stamps.has(eid) else ""
		sec.toast("Seasonal event", defs[eid].name, back + str(defs[eid].blurb), 6.0)

func _end(eid: String):
	if eid == "noma_concerts" and concert:
		concert.listen(false, Vector3.ZERO)
		concert = null
		_visit.erase("noma_concerts/catch_shows")
	if is_instance_valid(decor.get(eid)): decor[eid].queue_free()
	decor.erase(eid)
	for k in picks.keys():
		if str(k).begins_with(eid + "/"):
			for n in picks[k].values():
				if is_instance_valid(n): n.queue_free()
			picks.erase(k)
	if _ducks and not is_instance_valid(_ducks): _ducks = null
	if eid == "trail_leaves" and is_instance_valid(_drift):
		_drift.queue_free()
		_drift = null
		_drift_at = Vector2.INF

# --- activities ----------------------------------------------------------------------------------------------

func akey(eid: String, aid: String) -> String:
	return eid + "/" + aid

func act_def(eid: String, aid: String) -> Dictionary:
	for a in defs[eid].get("activities", []):
		if a.id == aid: return a
	return {}

func is_done(eid: String, aid: String) -> bool:
	return bool(state().done.get(akey(eid, aid), false))

func _in_when(a: Dictionary) -> bool:
	if not a.has("when"): return true
	var e := ev()
	return _match(a.when, e.now_day(), e.now_hour())

func _activities(eid: String, p: Node3D, dt: float, ok: bool):
	if not ok: return
	for a in defs[eid].get("activities", []):
		var k := akey(eid, a.id)
		match a.type:
			"visit":
				if not _in_when(a) or _year_done(k): continue
				var at := Vector2(float(a.at[0]), float(a.at[1]))
				var here := Vector2(p.global_position.x, p.global_position.z)
				var inside: bool = here.distance_to(at) < float(a.radius_m) and p.global_position.y >= float(a.get("min_y", -INF))
				_visit[k] = float(_visit.get(k, 0.0)) + dt if inside else 0.0
				if float(_visit[k]) >= float(a.secs):
					_visit[k] = 0.0
					if a.has("card"):
						var e := ev()
						if e: e.show_big(str(a.card[0]), str(a.card[1]))
					complete(eid, a.id)
			"nights":
				if not _in_when(a):
					_visit[k]=0.0
					continue
				var at := Vector2(float(a.at[0]), float(a.at[1]))
				var here := Vector2(p.global_position.x, p.global_position.z)
				var day: int = ev().now_day()
				if _visit_day.get(k)!=day:
					_visit_day[k]=day
					_visit[k]=0.
				var nights: Array = state().nights.get(k, [])
				if day in nights: continue
				_visit[k] = float(_visit.get(k, 0.0)) + dt if here.distance_to(at) < float(a.radius_m) else 0.0
				if float(_visit[k]) >= float(a.secs):
					_visit[k] = 0.0
					nights.append(day)
					state().nights[k] = nights
					var need := int(a.get("count", 1))
					if nights.size() >= need: complete(eid, a.id)
					else:
						_commit()
						if sec and eid=="noma_concerts" and nights.size()==1:
							sec.toast("NOMA Square  ·  Show 1 of 3", "Under the Dogwoods", "You got the trio’s record. Play it at home on the record player.", 6.0)
						elif sec:
							sec.toast(defs[eid].name, "Show %d of %d" % [nights.size(), need], "Come back another evening for the next show.", 4.0)
			"visit_props":
				var e := ev()
				var seen: Array = state().found.get(k, [])
				if seen.size() >= int(a.count) and _year_done(k): continue
				for n in e.props.get(eid, []):
					if not is_instance_valid(n) or str(n.get_meta("kind", "")) != str(a.kind) or not n.visible: continue
					var pk := "%d,%d" % [roundi(n.global_position.x), roundi(n.global_position.z)]
					var yk := k + "@" + str(season_year())
					var yseen: Array = state().year_found.get(yk, [])
					if pk in yseen: continue
					var d := Vector2(p.global_position.x - n.global_position.x, p.global_position.z - n.global_position.z).length()
					var tk := k + "/" + pk
					_prop_t[tk] = float(_prop_t.get(tk, 0.0)) + dt if d < float(a.radius_m) else 0.0
					if float(_prop_t[tk]) >= float(a.secs):
						_prop_t[tk] = 0.0
						yseen.append(pk)
						state().year_found[yk] = yseen
						if not pk in seen: seen.append(pk)
						state().found[k] = seen
						if yseen.size() >= int(a.count): complete(eid, a.id)
						else:
							_commit()
							if sec: sec.toast(defs[eid].name, "%s %d / %d" % [a.name, yseen.size(), int(a.count)], "", 2.6)
			"collect":
				if not _in_when(a): continue
				var riders := PARTY.riders(main)
				var cur: Dictionary = picks.get(k, {})
				for idx in cur.keys():
					var n: Node3D = cur[idx]
					if not is_instance_valid(n): continue
					var at: Vector3 = n.get_meta("at")
					for rider: Node3D in riders:
						var diff := rider.global_position - at
						if absf(diff.y) >= 2.4 or Vector2(diff.x, diff.z).length() >= float(a.radius_m): continue
						_pick(eid, a, int(idx))
						break # one pickup and one reward, even riding side by side

func _year_done(k: String) -> bool:
	return bool(state().year_found.get(k + "@" + str(season_year()) + ":done", false))

func _pick(eid: String, a: Dictionary, idx: int):
	var k := akey(eid, a.id)
	var g := state()
	var yk := k + "@" + str(season_year())
	var yf: Array = g.year_found.get(yk, [])
	if idx in yf: return
	yf.append(idx)
	g.year_found[yk] = yf
	var ever: Array = g.found.get(k, [])
	var fresh := not idx in ever
	if fresh: ever.append(idx)
	g.found[k] = ever
	var n = picks.get(k, {}).get(idx)
	if is_instance_valid(n):
		if a.get("keep", false): _puff(n)
		else: n.queue_free()
	if not a.get("keep", false): picks[k].erase(idx)
	var total := _spots_for(eid, a).size()
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"):
		au.play_event("leaves_rustle_fall" if a.look in ["leaf_pile", "golden_leaf"] else "coin_pickup", null, -4.0, 1.05)
	var bucks := int(a.get("each_bucks", 0))
	if bucks > 0 and sec: sec.pay(bucks, "")
	if ever.size() >= total or yf.size() >= total:
		complete(eid, a.id)
	else:
		_commit()
		if sec: sec.toast(defs[eid].name, "%s  %d / %d" % [a.name, ever.size(), total], "" if fresh else "Found again this year.", 2.6)

# One activity done: this year's stamp, rewards, the HOME decor item with the first stamp, the badge with the last activity.
func complete(eid: String, aid: String):
	var g := state()
	var k := akey(eid, aid)
	var a := act_def(eid, aid)
	var first: bool = not bool(g.done.get(k, false))
	g.done[k] = true
	g.year_found[k + "@" + str(season_year()) + ":done"] = true
	var y := season_year()
	var stamps: Array = g.stamps.get(eid, [])
	var new_stamp: bool = not y in stamps
	if new_stamp: stamps.append(y)
	g.stamps[eid] = stamps
	var d: Dictionary = defs[eid]
	var item: String = d.get("decor_item", "")
	var decor_new := false
	if item != "" and not item in g.decor:
		g.decor.append(item)
		decor_new = true
		get_tree().call_group("home", "grant_item", item, {"id": item, "name": str(d.get("decor_name", item)), "desc": "From %s, %d." % [d.name, y],
			"kind": str(d.get("decor_place", "shelf")), "color": "c8a060"})
	var badge_new := false
	if not eid in g.badges and d.get("activities", []).all(func(x): return bool(g.done.get(akey(eid, x.id), false))):
		g.badges.append(eid)
		badge_new = true
	var bucks := int(a.get("bucks", 0)) if first else int(a.get("bucks", 0)) / 4
	if a.has("gift"):  # b40: the Saturday Market basket is a gift for a friend (content/friends.gd gift bag)
		get_tree().call_group("friends", "add_gift", str(a.gift), 1)
	if sec:
		sec.pay(bucks, "%s! +%d Rabbit Bucks" % [a.get("text", a.get("name", "")), bucks])
		var line := "Stamp: %s %d." % [d.name, y] if new_stamp else ""
		if decor_new: line += " New for your home: %s." % d.get("decor_name", item)
		if badge_new: line += " Badge: %s!" % d.get("badge", "")
		if a.has("gift_line"): line += " " + str(a.gift_line)
		sec.toast(d.name, str(a.get("text", a.name)), line.strip_edges(), 5.5)
	else:
		_commit()
	var au := get_node_or_null("/root/Audio")
	if au and au.has_method("play_event"): au.play_event("quest_complete", null, -6.0, 1.0)

# --- collectibles ---------------------------------------------------------------------------------------------

func _river_line() -> PackedVector2Array:
	if _river.size() > 0: return _river
	var best := INF
	for r in main.wj.get("river", []):
		for q in r:
			var dd := Vector2(q[0], q[1]).distance_to(Vector2(21, 76))
			if dd < best:
				best = dd
				_river = PackedVector2Array(r.map(func(v): return Vector2(v[0], v[1])))
	return _river

func _water(q: Vector2) -> Dictionary:
	var ix := get_node_or_null("/root/Interact")
	if ix and ix.get("swim") and ix.swim.has_method("water_at"):
		return ix.swim.water_at(q)
	return {"kind": "none", "depth": 0.0, "surface": -INF}

func _spots_for(eid: String, a: Dictionary) -> Array:
	var k := akey(eid, a.id)
	if _spots.has(k): return _spots[k]
	var out := []
	var e := ev()
	if a.has("items"):
		for q in a.items: out.append(Vector2(float(q[0]), float(q[1])))
	elif a.has("main_st") and e:
		var path: PackedVector2Array = e.main_st_path(a.main_st)
		var L: float = e.path_len(path)
		var n := int(a.get("count", 8))
		for i in n:
			var s: Array = e.path_at(path, (i + 0.5) * L / n)
			var side := 1.0 if i % 2 == 0 else -1.0
			var got := false
			for sg in [side, -side]:  # where the kerb point lands in a side street, try a little further in, then the other side
				for extra in [0.0, 1.5, 3.0]:
					var q := _kerb(s[0], s[1], sg, float(a.get("kerb_m", 2.0)) + extra)
					if q.is_finite() and _open_at(main.ground(q)):
						out.append(q)
						got = true
						break
				if got: break
			if not got:  # a busy stretch (benches, planters, a side street both sides): the nearest open spot off the kerb
				for sg in [side, -side]:
					var q0: Vector2 = s[0] + (s[1] as Vector2).orthogonal() * sg * 10.0
					var q := _nudge(q0)
					if _fit(q):
						out.append(q)
						got = true
						break
			if not got: out.append(_nudge(s[0] + (s[1] as Vector2).orthogonal() * side * 10.0, false))  # never fewer than the count
	elif a.has("river_banks"):
		var r := _river_line()
		var i0 := int(a.river_banks[0])
		var i1 := mini(int(a.river_banks[1]), r.size() - 2)
		var n := int(a.get("count", 8))
		for i in n:
			var j := i0 + int(float(i) / n * (i1 - i0))
			var c := r[j].lerp(r[j + 1], 0.5)
			var f := (r[j + 1] - r[j]).normalized()
			for sgn in [1.0 if i % 2 == 0 else -1.0, -1.0 if i % 2 == 0 else 1.0]:
				var got := false
				for off in [8.5, 10.0, 12.0]:
					var q: Vector2 = c + f.orthogonal() * sgn * off
					var w := _water(q)
					if (w.kind == "none" or float(w.depth) < 0.25) and _open_at(main.ground(q)):
						out.append(q)
						got = true
						break
				if got: break
	var pts := []
	for q in out:
		pts.append(main.ground(q))
	_spots[k] = pts
	return pts

# A spot fit for a pickup or a decoration: dry, off the carriageway, room to stand once colliders have streamed.
func _fit(q: Vector2, check_open := true) -> bool:
	var w := main.get_node_or_null("World")
	if w and w.has_method("in_carriageway") and w.in_carriageway(q, 0.5): return false
	var wt := _water(q)
	if wt.kind != "none" and float(wt.depth) >= 0.3: return false
	return not check_open or _open_at(main.ground(q))

# The nearest fit point to q (q itself when it already is), searched in rings out to 14 m; q when none is found.
func _nudge(q: Vector2, check_open := true) -> Vector2:
	if _fit(q, check_open): return q
	var g0: float = main.ground(q).y
	for r in [1.5, 2.5, 3.5, 5.0, 7.0, 9.0, 11.5, 14.0]:
		for k in 12:
			var c: Vector2 = q + Vector2.from_angle(TAU * k / 12.0 + 0.26) * r
			if absf(main.ground(c).y - g0) > 2.5: continue  # not up on a roof / deck or down a bank
			if _fit(c, check_open): return c
	return q

func _open_at(at: Vector3) -> bool:  # room to stand (no wall, bench, lamp) once colliders have streamed
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.3
	cap.height = 1.6
	q.shape = cap
	q.transform = Transform3D(Basis(), at + Vector3.UP * 0.95)
	var me = main.me()
	if me: q.exclude = [me.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

func _kerb(c: Vector2, dir: Vector2, side: float, kerb_m: float) -> Vector2:
	var w := main.get_node_or_null("World")
	var hw: float = w.main_hw_at(c) if w and w.has_method("main_hw_at") else 0.0
	if hw <= 0.0: hw = 7.5
	var q := c + dir.orthogonal() * side * (hw + kerb_m)
	if w and w.has_method("in_carriageway") and w.in_carriageway(q, 0.3): return Vector2.INF
	return q

func _stream_picks():
	var riders := PARTY.riders(main)
	var y := season_year()
	for eid in active:
		for a in defs[eid].get("activities", []):
			if a.type != "collect": continue
			var k := akey(eid, a.id)
			var cur: Dictionary = picks.get_or_add(k, {})
			var yf: Array = state().year_found.get(k + "@" + str(y), [])
			var spots := _spots_for(eid, a)
			var show := _in_when(a)
			var fixed: Dictionary = _nudged.get_or_add(k, {})
			for i in spots.size():
				var at: Vector3 = spots[i]
				# The first pass can precede the terrain collider, especially after fast travel.
				# Confirm once on approach, including a change in elevation at the same XZ.
				var distance := INF
				for rider: Node3D in riders:
					var diff := rider.global_position - at
					distance = minf(distance, Vector2(diff.x, diff.z).length())
				var tier := 2 if distance < 18.0 else (1 if distance < NUDGE_R else 0)
				if tier > int(fixed.get(i, 0)):
					fixed[i] = tier
					var settled: Vector3 = main.ground(_nudge(Vector2(at.x, at.z)))
					if not settled.is_equal_approx(at):
						at = settled
						spots[i] = at
						if is_instance_valid(cur.get(i)):
							cur[i].position = at + Vector3.UP * float(a.get("hover_m", 0.0))
							cur[i].set_meta("at", at)
				var near := distance < PICK_R and show
				var want: bool = near and (not i in yf or a.get("keep", false))
				if want and not is_instance_valid(cur.get(i)):
					var n := _pickup(str(a.look), at + Vector3.UP * float(a.get("hover_m", 0.0)))
					n.set_meta("at", at)
					add_child(n)
					cur[i] = n
				elif not want and is_instance_valid(cur.get(i)):
					cur[i].queue_free()
					cur.erase(i)

func _pickup(look: String, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "Pick_" + look
	n.position = at
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = look_mesh(look)
	mi.visibility_range_end = 260.0
	n.add_child(mi)
	if look in ["golden_leaf", "ornament", "rubber_duck", "jack_o_lantern"]:
		GLINT.star(n, Vector3.UP * (1.0 if look != "golden_leaf" else 0.4), Color(1.0, 0.85, 0.45), 200.0, 0.45)
	return n

func _puff(n: Node3D):  # a leaf pile squashes and springs back
	var tw := create_tween()
	var b: Node3D = n.get_node_or_null("Body")
	if b == null: return
	tw.tween_property(b, "scale", Vector3(1.25, 0.45, 1.25), 0.12)
	tw.tween_property(b, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)

# --- decorations -------------------------------------------------------------------------------------------------

func _place_decor(parent: Node3D, eid: String, dd: Dictionary):
	if dd.look == "noma_bandstand":
		concert = NOMA.new()
		parent.add_child(concert)
		concert.setup(main.get_node("World"))
		return
	var xfs := []
	var e := ev()
	if dd.has("main_st") and e:
		var path: PackedVector2Array = e.main_st_path(dd.main_st)
		var L: float = e.path_len(path)
		var sp := float(dd.get("spacing_m", 30.0))
		var s := sp * float(dd.get("phase", 0.5))
		var i := 0
		while s < L:
			var a: Array = e.path_at(path, s)
			for side in [1.0, -1.0]:
				var q := _kerb(a[0], a[1], side, float(dd.get("kerb_m", 1.4)))
				if q.is_finite():
					var face: Vector2 = -a[1].orthogonal() * side  # toward the street
					xfs.append(Transform3D(Basis(Vector3.UP, atan2(-face.x, -face.y) + 0.3 * sin(i * 1.7)), main.ground(q)))
			s += sp
			i += 1
	elif dd.has("at"):
		for q in dd.at:
			var face: Array = dd.get("face", [0.0, -1.0])
			var at := _nudge(Vector2(float(q[0]), float(q[1])), false)  # off the lanes and out of the water (colliders may be far)
			xfs.append(Transform3D(Basis(Vector3.UP, atan2(-float(face[0]), -float(face[1]))), main.ground(at)))
	elif dd.has("around"):
		var c := Vector2(float(dd.around[0]), float(dd.around[1]))
		var n := int(dd.get("count", 6))
		for i in n:
			var d := Vector2.from_angle(TAU * i / n + 0.3)
			var q := c + d * float(dd.get("radius_m", 8.0)) * (1.0 + 0.18 * sin(i * 2.3))  # a loose ring, not a drawn circle
			q = _nudge(q, false)
			xfs.append(Transform3D(Basis(Vector3.UP, atan2(d.x, d.y) + 0.25 * sin(i * 1.3)), main.ground(q)))
	elif dd.has("scatter"):  # a deterministic loose fill of a rectangle (crowds, chairs, blankets); face_to turns them toward a point
		var sc := Vector2(float(dd.scatter[0]), float(dd.scatter[1]))
		var hf: Array = dd.get("half", [10.0, 10.0])
		var rng := RandomNumberGenerator.new()
		rng.seed = int(dd.get("seed", 1))
		var ft = dd.get("face_to")
		for i in int(dd.get("count", 10)):
			var q := sc + Vector2(rng.randf_range(-1.0, 1.0) * float(hf[0]), rng.randf_range(-1.0, 1.0) * float(hf[1]))
			q = _nudge(q, false)
			var dirv := Vector2(0, -1)
			if ft != null: dirv = (Vector2(float(ft[0]), float(ft[1])) - q).normalized()
			else: dirv = Vector2.from_angle(rng.randf() * TAU)
			dirv = dirv.rotated(rng.randf_range(-0.35, 0.35))
			xfs.append(Transform3D(Basis(Vector3.UP, atan2(-dirv.x, -dirv.y)), main.ground(q)))
	elif dd.has("trail"):
		return  # trail drifts stream near the rider (_stream_drift)
	if dd.look == "string_lights_ring":
		_lights_ring(parent, dd)
		return
	var w := main.get_node_or_null("World")
	if w and w.has_method("in_carriageway"):  # never in a live lane
		xfs = xfs.filter(func(xf): return not w.in_carriageway(Vector2(xf.origin.x, xf.origin.z), 0.2))
	xfs = xfs.filter(func(xf):  # never in the water
		var wt := _water(Vector2(xf.origin.x, xf.origin.z))
		return wt.kind == "none" or float(wt.depth) < 0.3)
	if xfs.is_empty(): return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = look_mesh(dd.look)
	mm.instance_count = xfs.size()
	for i in xfs.size(): mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Decor_" + str(dd.look)
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if str(dd.look).begins_with("person_") or str(dd.look).begins_with("kid_") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	mmi.visibility_range_end = 420.0 if dd.look in ["christmas_tree", "stage", "duck_banner", "corn_stalks", "bunting", "bunting_derby"] else 240.0
	mmi.set_meta("xforms", xfs)
	parent.add_child(mmi)
	if dd.look == "christmas_tree":
		for xf in xfs:
			var body := StaticBody3D.new()
			body.name = "tree_trunk"
			var cs := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.5
			cyl.height = 3.0
			cs.shape = cyl
			cs.position.y = 1.5
			body.add_child(cs)
			body.transform = xf
			parent.add_child(body)
	if dd.look == "duck_banner":
		for xf in xfs:
			for face: float in [-1.0, 1.0]:    # painted on both sides of the banner, over its row of ducks
				var l := Label3D.new()
				l.text = "REEDY RIVER DUCK DERBY"
				l.font = preload("res://ui/ui_fonts.gd").bold()
				l.font_size = 64
				l.pixel_size = 4.4 / l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x
				l.outline_size = 0
				l.modulate = Color("ffd84a")
				l.double_sided = false
				l.transform = xf * Transform3D(Basis(Vector3.UP, PI if face < 0.0 else 0.0), Vector3(0, 3.2, .04 * face))
				l.visibility_range_end = 120.0
				parent.add_child(l)

func _lights_ring(parent: Node3D, dd: Dictionary):
	var c := Vector2(float(dd.at[0][0]), float(dd.at[0][1]))
	var n := int(dd.get("count", 6))
	var r := float(dd.get("radius_m", 10.0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tops := []
	for i in n:
		var q := c + Vector2.from_angle(TAU * i / n) * r
		var g: Vector3 = main.ground(q)
		FP._cylinder(st, g + Vector3.UP * 2.0, 0.07, 4.0, Vector3.UP, Color("3d4347"), 6)
		tops.append(g + Vector3.UP * 3.9)
	var bulbs := SurfaceTool.new()
	bulbs.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in n:
		var a: Vector3 = tops[i]
		var b: Vector3 = tops[(i + 1) % n]
		var ctr := Vector3(c.x, (a.y + b.y) * 0.5 + 1.0, c.y)
		for end in [a, b]:  # each span sags to a crown over the centre
			for k in 8:
				var u0 := float(k) / 8.0
				var u1 := float(k + 1) / 8.0
				var p0: Vector3 = end.lerp(ctr, u0) + Vector3.DOWN * 0.5 * sin(PI * u0)
				var p1: Vector3 = end.lerp(ctr, u1) + Vector3.DOWN * 0.5 * sin(PI * u1)
				FP._cylinder(st, (p0 + p1) * 0.5, 0.012, p0.distance_to(p1), p1 - p0, Color("3a332c"), 4)
				GREEN.ball(bulbs, p1 + Vector3.DOWN * 0.08, Vector3(0.05, 0.065, 0.05), Color("ffe1a0"))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = paint()
	mi.visibility_range_end = 300.0
	parent.add_child(mi)
	var mb := MeshInstance3D.new()
	mb.name = "Bulbs"
	mb.mesh = bulbs.commit()
	mb.material_override = glow()
	mb.visibility_range_end = 300.0
	parent.add_child(mb)

func _stream_drift(p: Node3D):
	if not "trail_leaves" in active: return
	var here := Vector2(p.global_position.x, p.global_position.z)
	if _drift_at.is_finite() and here.distance_to(_drift_at) < 110.0: return
	_drift_at = here
	var dd: Dictionary = {}
	for x in defs.trail_leaves.decor:
		if x.has("trail"): dd = x
	var near := float(dd.get("near_m", 260.0))
	var sp := float(dd.get("spacing_m", 9.0))
	var xfs := []
	var wj: Dictionary = main.wj
	for ti in wj.get("srt", []):
		var t: Array = wj.trail[int(ti)]
		for i in t.size() - 1:
			var a := Vector2(t[i][0], t[i][1])
			var b := Vector2(t[i + 1][0], t[i + 1][1])
			if Geometry2D.get_closest_point_to_segment(here, a, b).distance_to(here) > near: continue
			var L := a.distance_to(b)
			var f := (b - a).normalized()
			var s := fposmod(a.x * 0.37 + a.y * 0.11, sp)
			while s < L and xfs.size() < 360:
				var h := absi(hash(Vector2i(roundi(a.x + s), roundi(a.y + s))))
				var side := 1.0 if h % 2 == 0 else -1.0
				var q := a + f * s + f.orthogonal() * side * (1.7 + float(h % 7) * 0.15)
				if q.distance_to(here) < near:
					xfs.append(Transform3D(Basis(Vector3.UP, float(h % 628) / 100.0).scaled(Vector3.ONE * (0.8 + float(h % 5) * 0.12)), main.ground(q) + Vector3.UP * 0.02))
				s += sp * (0.7 + float(h % 6) * 0.1)
	if not is_instance_valid(_drift):
		_drift = MultiMeshInstance3D.new()
		_drift.name = "TrailLeafDrifts"
		_drift.visibility_range_end = 200.0
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = look_mesh("leaf_drift")
		_drift.multimesh = mm
		if is_instance_valid(decor.get("trail_leaves")): decor.trail_leaves.add_child(_drift)
		else: add_child(_drift)
	_drift.multimesh.instance_count = xfs.size()
	for i in xfs.size(): _drift.multimesh.set_instance_transform(i, xfs[i])

# --- the Duck Derby: a few hundred rubber ducks pour over the falls at 2:30 -----------------------------------------

# Their way through Falls Park: [x, z, metres of water to each side]. The river's line on the map runs over the dry rock
# between the chutes; the ducks take the main one, below the brick overlook, cross the pool and leave over its low rim.
const DERBY := [[21.3, 26.0, 3.2], [16.0, 33.0, 3.2], [9.5, 38.5, 3.0], [5.6, 42.4, 2.0], [4.65, 44.7, 1.1], [5.7, 46.9, 1.3],
	[7.3, 49.5, 1.7], [9.0, 52.4, 2.4], [10.1, 55.9, 2.9], [10.6, 60.1, 3.0], [11.0, 62.4, 3.0], [13.0, 67.0, 2.0], [20.0, 72.0, 3.2],
	[22.0, 77.0, 3.2], [18.0, 82.0, 2.6], [18.0, 84.6, 2.4], [14.0, 88.5, 3.2], [8.0, 93.0, 3.2]]

func _float_y(q: Vector2) -> float:  # the river's level, or the thin water on the stone where it slides and falls
	var w: Node3D = main.get_node("World")
	var level: float = REEDY.water(w._falls_at(q)) + w.falls.origin.y if w.falls != null else NAN
	if is_nan(level) and not w._in_falls(q): level = _water(q).surface
	return level if is_finite(level) else main.ground(q).y + 0.12

func _build_ducks(parent: Node3D):
	var r := _river_line()
	if r.size() < 2: return
	var start := 0
	var best := INF
	for i in r.size():
		var dd := r[i].distance_to(Vector2(4, -12))
		if dd < best:
			best = dd
			start = i
	var course := []
	for i in range(start, mini(start + 19, r.size())):
		if r[i].y < DERBY[0][1] or r[i].y > DERBY[-1][1]: course.append([r[i].x, r[i].y, 3.2])
		elif not course.has(DERBY[0]): course.append_array(DERBY)
	_duck_path = []
	for i in course.size() - 1:
		var a := Vector2(course[i][0], course[i][1])
		var b := Vector2(course[i + 1][0], course[i + 1][1])
		var L := a.distance_to(b)
		var s := 0.0
		while s < L:
			var q := a.lerp(b, s / L)
			_duck_path.append([Vector3(q.x, _float_y(q), q.y), lerpf(course[i][2], course[i + 1][2], s / L)])
			s += 2.0
	for j in range(_duck_path.size() - 2, -1, -1):  # water never runs uphill: over the brink they land on the pool, not under it
		_duck_path[j][0].y = maxf(_duck_path[j][0].y, _duck_path[j + 1][0].y)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = look_mesh("rubber_duck_small")
	mm.instance_count = int(defs.duck_derby.race.ducks)
	mm.visible_instance_count = 0
	_ducks = MultiMeshInstance3D.new()
	_ducks.name = "DerbyDucks"
	_ducks.multimesh = mm
	_ducks.visibility_range_end = 400.0
	parent.add_child(_ducks)
	# the pool before the race: ducks bobbing on the Reedy all through the derby day (cheap, one MultiMesh, no per-frame work)
	var idle := MultiMesh.new()
	idle.transform_format = MultiMesh.TRANSFORM_3D
	idle.mesh = look_mesh("rubber_duck")
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var ixf: Array = []
	for j in range(0, _duck_path.size(), 2):
		var a: Vector3 = _duck_path[j][0]
		var b: Vector3 = _duck_path[mini(j + 1, _duck_path.size() - 1)][0]
		var dir := b - a
		dir.y = 0.0
		var sdv := Vector3(-dir.z, 0, dir.x).normalized() if dir.length() > 0.01 else Vector3.RIGHT
		for m in 3:
			var q := a + sdv * rng.randf_range(-3.0, 3.0) + dir.normalized() * rng.randf_range(-1.0, 1.0)
			var wt := _water(Vector2(q.x, q.z))
			if wt.kind == "none" or float(wt.depth) < 0.2: continue
			ixf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), q + Vector3.UP * 0.05))
	idle.instance_count = ixf.size()
	for i in ixf.size(): idle.set_instance_transform(i, ixf[i])
	var idle_mi := MultiMeshInstance3D.new()
	idle_mi.name = "ReedyDucks"
	idle_mi.multimesh = idle
	idle_mi.visibility_range_end = 300.0
	parent.add_child(idle_mi)

func race_progress() -> float:  # 0..1 through the race window, -1 outside it
	if not "duck_derby" in active: return -1.0
	var hs: Array = defs.duck_derby.race.hours
	var h: float = ev().now_hour()
	if h < float(hs[0]) or h > float(hs[1]): return -1.0
	return (h - float(hs[0])) / (float(hs[1]) - float(hs[0]))

func _animate(dt: float, p: Node3D):
	# pickups bob and turn
	for k in picks:
		for n in picks[k].values():
			if not is_instance_valid(n): continue
			var b: Node3D = n.get_node_or_null("Body")
			if b and not str(n.name).ends_with("leaf_pile"):
				b.rotation.y += dt * 0.9
				b.position.y = 0.08 * sin(_t * 2.0 + n.position.x)
	# the duck race
	if is_instance_valid(_ducks) and _duck_path.size() > 2:
		_duck_t -= dt
		if _duck_t <= 0.0:
			_duck_t = 0.05
			var u := race_progress()
			var mm := _ducks.multimesh
			var near := p.global_position.distance_to(_duck_path[0][0]) < 450.0
			if u < 0.0 or not near:
				mm.visible_instance_count = 0
			else:
				var N := mm.instance_count
				var L := float(_duck_path.size() - 1) * 2.0
				for i in N:
					var h := absi(hash(i * 7919))
					var lead := 0.55 + float(h % 1000) / 1000.0 * 0.6   # some ducks are quicker
					var s := clampf(u * L * 1.35 * lead - float(i % 40) * 0.6, 0.0, L - 0.1)
					var f := s / 2.0
					var j := int(f)
					var a: Vector3 = _duck_path[j][0]
					var b: Vector3 = _duck_path[mini(j + 1, _duck_path.size() - 1)][0]
					var at := a.lerp(b, f - j)
					var dir := (b - a)
					dir.y = 0.0
					var side := Vector3(-dir.z, 0, dir.x).normalized() * (float((h / 1000) % 9) - 4.0) * 0.25 * float(_duck_path[j][1])
					var bob := 0.03 * sin(_t * 3.0 + i)
					var yaw := atan2(-dir.x, -dir.z) + sin(_t + i) * 0.4
					mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), at + side + Vector3.UP * (0.04 + bob)))
				mm.visible_instance_count = N
	# fireworks over Unity Park on the Fourth
	if "fourth_at_unity" in active:
		var fw: Dictionary = defs.fourth_at_unity.fireworks
		var e := ev()
		if e and _match(fw.when, e.now_day(), e.now_hour()) and _t >= _fw_next:
			_fw_next = _t + randf_range(0.9, 2.2)
			var c: Vector3 = main.ground(Vector2(float(fw.at[0]), float(fw.at[1])))
			e._burst(c + Vector3(randf_range(-35, 35), float(fw.height_m) + randf_range(-12, 18), randf_range(-35, 35)), "seasonal_fourth")

# --- the look: vertex-coloured meshes, cached per look ------------------------------------------------------

static var _meshes := {}
static var _paint: StandardMaterial3D
static var _glow: StandardMaterial3D

static func paint() -> StandardMaterial3D:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.roughness = 0.82
	return _paint

static func glow() -> StandardMaterial3D:  # bulbs, lantern faces, the tree star: they read lit at night
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.vertex_color_use_as_albedo = true
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _glow

static func _cone(st: SurfaceTool, base: Vector3, r: float, h: float, col: Color, facets := 12):
	for i in facets:
		var a := TAU * i / facets
		var b := TAU * (i + 1) / facets
		var pa := base + Vector3(cos(a) * r, 0, sin(a) * r)
		var pb := base + Vector3(cos(b) * r, 0, sin(b) * r)
		FP._tri(st, pa, base + Vector3.UP * h, pb, col.lightened(0.04 * (i % 3)))
		FP._tri(st, pa, pb, base, col.darkened(0.2))

static func _pumpkin(st: SurfaceTool, at: Vector3, s: float, col := Color("e07a1f")):
	for k in 6:  # six lobes round the stem
		var a := TAU * k / 6.0
		FP._round(st, at + Vector3(cos(a) * 0.09 * s, 0.17 * s, sin(a) * 0.09 * s), Vector3(0.3, 0.34, 0.3) * s, col.darkened(0.06 * (k % 2)))
	FP._box(st, at + Vector3(0, 0.37 * s, 0), Vector3(0.05, 0.1, 0.05) * s, Color("5b4a2a"))

static func look_mesh(look: String) -> Mesh:
	if _meshes.has(look): return _meshes[look]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lit := SurfaceTool.new()  # second surface: unshaded "lit" parts
	lit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_lit := false
	match look:
		"pumpkin":
			_pumpkin(st, Vector3.ZERO, 1.5)
			_pumpkin(st, Vector3(0.38, 0, 0.12), 1.0, Color("d9892e"))
		"jack_o_lantern":
			_pumpkin(st, Vector3.ZERO, 1.6, Color("dd6f17"))
			for e in [-0.09, 0.09]:  # eyes, then a grin, glowing
				FP._box(lit, Vector3(e, 0.32, -0.235), Vector3(0.07, 0.06, 0.03), Color("ffcf5a"))
			FP._box(lit, Vector3(0, 0.2, -0.235), Vector3(0.2, 0.05, 0.03), Color("ffb43c"))
			has_lit = true
		"hay_bale":
			FP._box(st, Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.62), Color("d7b765"))
			for x in [-0.28, 0.28]: FP._box(st, Vector3(x, 0.3, 0), Vector3(0.04, 0.62, 0.64), Color("8a6b35"))
		"mums":
			FP._cylinder(st, Vector3(0, 0.15, 0), 0.22, 0.3, Vector3.UP, Color("6e4a35"), 8)
			FP._round(st, Vector3(0, 0.42, 0), Vector3(0.62, 0.4, 0.62), Color("c9762b"))
			FP._round(st, Vector3(0.1, 0.5, 0.05), Vector3(0.4, 0.28, 0.4), Color("e0a83a"))
		"leaf_drift":
			for i in 14:
				var a := float(i) * 2.399
				var r := 0.12 + 0.07 * i
				var col: Color = [Color("c4532a"), Color("e09a2c"), Color("b8792e"), Color("d9b23c"), Color("8f3a22")][i % 5]
				FP._box(st, Vector3(cos(a) * r, 0.01 + i * 0.002, sin(a) * r), Vector3(0.2, 0.012, 0.13), col)
		"leaf_pile":
			FP._round(st, Vector3(0, 0.25, 0), Vector3(1.8, 0.8, 1.6), Color("b5652a"))
			for i in 22:
				var a := float(i) * 2.399
				var r := 0.15 + 0.035 * i
				var col: Color = [Color("c4532a"), Color("e09a2c"), Color("d9b23c"), Color("8f3a22")][i % 4]
				FP._box(st, Vector3(cos(a) * r, 0.62 - r * 0.45, sin(a) * r * 0.85), Vector3(0.22, 0.03, 0.15), col)
		"golden_leaf":
			var gold := Color("f2c446")
			FP._tri(lit, Vector3(0, 0.0, 0), Vector3(-0.16, 0.2, 0), Vector3(0, 0.48, 0), gold)
			FP._tri(lit, Vector3(0, 0.0, 0), Vector3(0, 0.48, 0), Vector3(0.16, 0.2, 0), gold.darkened(0.1))
			FP._tri(lit, Vector3(0, 0.0, 0), Vector3(0, 0.48, 0), Vector3(-0.16, 0.2, 0), gold)
			FP._tri(lit, Vector3(0, 0.0, 0), Vector3(0.16, 0.2, 0), Vector3(0, 0.48, 0), gold.darkened(0.1))
			FP._box(lit, Vector3(0, -0.06, 0), Vector3(0.02, 0.14, 0.02), Color("a77a1e"))
			has_lit = true
		"christmas_tree":  # Main Street's, about 30 feet tall
			FP._cylinder(st, Vector3(0, 0.75, 0), 0.26, 1.5, Vector3.UP, Color("5a3d28"), 12)
			GREEN.pot(st, Vector3.ZERO, 0.95, 1.1, 0.75, Color("8c2f2a"), 28)
			var tips: PackedVector3Array = GREEN.fir(st, Vector3(0, 1.15, 0), 8.6, 2.75, 8)
			for i in tips.size():
				GREEN.ball(lit, tips[i] + Vector3(0, 0.05, 0), Vector3.ONE * 0.075, GREEN.MIXED[(i * 3) % 5])
				var inner := tips[i] * Vector3(0.74, 1, 0.74) + Vector3(0, 0.34, 0)
				if i % 2 == 0: GREEN.ball(st, inner, Vector3.ONE * 0.12, [GREEN.RED, GREEN.GOLD, Color("e9e4d6")][(i / 2) % 3])
				else: GREEN.ball(lit, inner, Vector3.ONE * 0.05, GREEN.WARM)
			GREEN.star(lit, Vector3(0, 10.0, 0), 0.52, Color("ffd77a"))
			has_lit = true
		"ornament":
			FP._round(st, Vector3(0, 0.3, 0), Vector3(0.42, 0.42, 0.42), Color("c8323a"))
			FP._round(st, Vector3(0, 0.3, 0), Vector3(0.44, 0.08, 0.44), Color("e8c45a"))
			FP._box(st, Vector3(0, 0.54, 0), Vector3(0.1, 0.08, 0.1), Color("d8c27a"))
		"rubber_duck", "rubber_duck_small":
			var s := 1.0 if look == "rubber_duck" else 0.7
			FP._round(st, Vector3(0, 0.12, 0) * s, Vector3(0.34, 0.24, 0.42) * s, Color("ffd21f"))
			FP._round(st, Vector3(0, 0.3, -0.12) * s, Vector3(0.2, 0.2, 0.2) * s, Color("ffd21f"))
			FP._box(st, Vector3(0, 0.29, -0.24) * s, Vector3(0.1, 0.04, 0.09) * s, Color("ff8a1e"))
			for e in [-0.05, 0.05]: FP._box(st, Vector3(e, 0.34, -0.2) * s, Vector3(0.025, 0.03, 0.02) * s, Color("1d1d1d"))
		"person_0", "person_1", "person_2", "person_3", "person_4", "person_5", "kid_0", "kid_1":
			_meshes[look] = load("res://events/live/%s.res"%look)
			return _meshes[look]
		"duck_banner":
			for x in [-2.4, 2.4]: FP._cylinder(st, Vector3(x, 1.9, 0), 0.07, 3.8, Vector3.UP, Color("3d5a6b"), 6)
			FP._box(st, Vector3(0, 3.1, 0), Vector3(4.8, 1.2, 0.06), Color("1d4a6b"))
			for i in 9:
				var x := -2.0 + i * 0.5
				FP._round(st, Vector3(x, 2.35, -0.06), Vector3(0.24, 0.18, 0.12), Color("ffd21f"))
		"booth_tent":
			var art := FP.build("booth_tent", Vector3(3, 2.8, 3))
			if art and art.get_child(0) is MeshInstance3D:
				_meshes[look] = (art.get_child(0) as MeshInstance3D).mesh
				art.free()
				return _meshes[look]
		"stage":
			var art2 := FP.build("stage", Vector3(9, 1.0, 6))
			if art2 and art2.get_child(0) is MeshInstance3D:
				_meshes[look] = (art2.get_child(0) as MeshInstance3D).mesh
				art2.free()
				return _meshes[look]
		"easel":
			for x in [-0.32, 0.32]: FP._cylinder(st, Vector3(x, 0.8, 0.1), 0.03, 1.65, Vector3(-x * 0.25, 1, 0.12), Color("8a6440"), 5)
			FP._cylinder(st, Vector3(0, 0.75, -0.25), 0.03, 1.55, Vector3(0, 1, -0.25), Color("8a6440"), 5)
			FP._box(st, Vector3(0, 1.15, 0.13), Vector3(0.8, 0.62, 0.04), Color("f3eee2"))
			FP._box(st, Vector3(-0.12, 1.2, 0.105), Vector3(0.36, 0.3, 0.01), Color("3f7fb0"))
			FP._box(st, Vector3(0.16, 1.08, 0.105), Vector3(0.3, 0.22, 0.01), Color("e0884a"))
			FP._box(st, Vector3(0, 0.82, 0.14), Vector3(0.9, 0.04, 0.1), Color("8a6440"))
		"cafe_table":
			FP._cylinder(st, Vector3(0, 0.37, 0), 0.04, 0.74, Vector3.UP, Color("39434a"), 6)
			FP._cylinder(st, Vector3(0, 0.75, 0), 0.38, 0.04, Vector3.UP, Color("5d6b70"), 12)
			for a in [0.0, PI]:
				var c := Vector3(cos(a) * 0.65, 0, sin(a) * 0.65)
				FP._box(st, c + Vector3(0, 0.45, 0), Vector3(0.42, 0.05, 0.42), Color("c2523a"))
				FP._box(st, c + Vector3(cos(a) * 0.19, 0.7, sin(a) * 0.19), Vector3(0.05 if a == 0.0 else 0.42, 0.5, 0.42 if a == 0.0 else 0.05), Color("c2523a"))
				for dx in [-0.17, 0.17]:
					for dz in [-0.17, 0.17]: FP._box(st, c + Vector3(dx, 0.22, dz), Vector3(0.04, 0.44, 0.04), Color("39434a"))
		"bunting":
			FP._cylinder(st, Vector3(0, 1.7, 0), 0.06, 3.4, Vector3.UP, Color("e9e4d5"), 6)
			var cols2 := [Color("b8322f"), Color("f1ede2"), Color("2d4f8a")]
			for i in 9:  # a short run of pennants off the pole toward the next one
				var x := 0.3 + i * 0.5
				var y := 3.2 - 0.3 * sin(PI * float(i) / 8.0)
				FP._tri(st, Vector3(x - 0.2, y, 0), Vector3(x + 0.2, y, 0), Vector3(x, y - 0.42, 0), cols2[i % 3])
				FP._tri(st, Vector3(x + 0.2, y, 0), Vector3(x - 0.2, y, 0), Vector3(x, y - 0.42, 0), cols2[i % 3])
			FP._cylinder(st, Vector3(2.4, 3.15, 0), 0.01, 4.6, Vector3.RIGHT, Color("6a6a6a"), 4)
		"harvest_display":  # a kerbside harvest stand: a hay bale with pumpkins on it, mums and gourds at its feet
			FP._box(st, Vector3(0, 0.3, 0), Vector3(1.1, 0.6, 0.62), Color("d7b765"))
			for x in [-0.28, 0.28]: FP._box(st, Vector3(x, 0.3, 0), Vector3(0.04, 0.62, 0.64), Color("8a6b35"))
			_pumpkin(st, Vector3(-0.22, 0.6, 0.02), 1.35)
			_pumpkin(st, Vector3(0.26, 0.6, -0.05), 0.95, Color("efe3c4"))  # a white pumpkin
			for m in [[-0.75, 0.15, Color("c9762b")], [0.78, -0.1, Color("b8384a")], [0.0, 0.62, Color("e0a83a")]]:
				var c := Vector3(float(m[0]), 0, float(m[1]))
				FP._cylinder(st, c + Vector3(0, 0.12, 0), 0.18, 0.24, Vector3.UP, Color("6e4a35"), 8)
				FP._round(st, c + Vector3(0, 0.36, 0), Vector3(0.5, 0.34, 0.5), m[2])
			for g in [[0.45, 0.45, Color("e8c33a")], [0.62, 0.32, Color("6f8a3a")], [-0.45, 0.48, Color("d9892e")]]:
				FP._round(st, Vector3(float(g[0]), 0.08, float(g[1])), Vector3(0.16, 0.14, 0.2), g[2])
		"corn_stalks":  # a tied shock of dried corn stalks
			for i in 11:
				var a := float(i) * 2.399
				var r := 0.05 + 0.02 * i
				var tip := Vector3(cos(a) * (r + 0.25), 1.9 + 0.12 * sin(i), sin(a) * (r + 0.25))
				var base := Vector3(cos(a) * r, 0.0, sin(a) * r)
				FP._cylinder(st, (base + tip) * 0.5, 0.03, base.distance_to(tip), tip - base, Color("c8a868").darkened(0.05 * (i % 3)), 4)
				FP._tri(st, tip, tip + Vector3(cos(a) * 0.35, -0.5, sin(a) * 0.35), tip + Vector3(cos(a + 0.4) * 0.1, -0.35, sin(a + 0.4) * 0.1), Color("d6b978"))
			FP._cylinder(st, Vector3(0, 0.75, 0), 0.24, 0.12, Vector3.UP, Color("8a6b35"), 10)  # the twine band
		"jack_trio":  # three glowing jack-o'-lanterns stepped on a crate and the ground
			FP._box(st, Vector3(0.1, 0.22, 0), Vector3(0.6, 0.44, 0.5), Color("7a5a3c"))
			var spots := [[Vector3(0.1, 0.44, 0), 1.5], [Vector3(-0.5, 0, -0.05), 1.7], [Vector3(0.6, 0, 0.15), 1.2]]
			for sp in spots:
				var c: Vector3 = sp[0]
				var k: float = sp[1]
				_pumpkin(st, c, k, Color("dd6f17"))
				for e in [-0.055, 0.055]: FP._box(lit, c + Vector3(e * k, 0.2 * k, -0.148 * k), Vector3(0.045, 0.04, 0.02) * k, Color("ffcf5a"))
				FP._box(lit, c + Vector3(0, 0.12 * k, -0.148 * k), Vector3(0.13, 0.03, 0.02) * k, Color("ffb43c"))
			has_lit = true
		"lit_planter_tree":  # a planter evergreen wrapped in warm white lights (Main Street at the holidays)
			GREEN.pot(st, Vector3.ZERO, 0.36, 0.44, 0.55, Color("6b5f55"))
			FP._cylinder(st, Vector3(0, 0.62, 0), 0.06, 0.3, Vector3.UP, Color("5a3d28"), 8)
			var tips: PackedVector3Array = GREEN.fir(st, Vector3(0, 0.74, 0), 1.95, 0.66, 5)
			for i in tips.size():
				GREEN.ball(lit, tips[i] + Vector3(0, 0.02, 0), Vector3.ONE * 0.026, GREEN.WARM)
			GREEN.star(lit, Vector3(0, 2.74, 0), 0.13, Color("ffd77a"))
			GREEN.bow(st, Vector3(0, 0.44, -0.47), 0.17)
			has_lit = true
		"gift_pile":
			var gifts := [[Vector3(0, 0.2, 0), Vector3(0.5, 0.4, 0.5), Color("b8322f"), Color("e8c45a")],
				[Vector3(0.5, 0.15, 0.2), Vector3(0.4, 0.3, 0.36), Color("2d6a4a"), Color("f1ede2")],
				[Vector3(-0.42, 0.13, 0.25), Vector3(0.34, 0.26, 0.34), Color("2d4f8a"), Color("e8c45a")],
				[Vector3(0.05, 0.52, 0.03), Vector3(0.3, 0.24, 0.3), Color("e8c45a"), Color("b8322f")]]
			for gft in gifts:
				var c: Vector3 = gft[0]
				var sz: Vector3 = gft[1]
				FP._box(st, c, sz, gft[2])
				FP._box(st, c, Vector3(sz.x + 0.01, sz.y + 0.01, 0.06), gft[3])
				FP._box(st, c, Vector3(0.06, sz.y + 0.01, sz.z + 0.01), gft[3])
		"art_rack":  # a gallery rack of framed canvases at an artist's booth
			for x in [-0.9, 0.9]: FP._box(st, Vector3(x, 0.95, 0), Vector3(0.06, 1.9, 0.06), Color("39434a"))
			FP._box(st, Vector3(0, 1.85, 0), Vector3(1.9, 0.06, 0.06), Color("39434a"))
			var arts := [[Vector3(-0.5, 1.35, 0), Vector2(0.7, 0.55), Color("e0884a")], [Vector3(0.45, 1.4, 0), Vector2(0.6, 0.7), Color("3f7fb0")],
				[Vector3(-0.45, 0.65, 0), Vector2(0.6, 0.5), Color("6aa36f")], [Vector3(0.45, 0.65, 0), Vector2(0.7, 0.55), Color("c8a0d0")]]
			for ar in arts:
				var c: Vector3 = ar[0]
				var sz: Vector2 = ar[1]
				FP._box(st, c, Vector3(sz.x + 0.08, sz.y + 0.08, 0.05), Color("2b2622"))
				FP._box(st, c + Vector3(0, 0, -0.03), Vector3(sz.x, sz.y, 0.02), ar[2])
				FP._box(st, c + Vector3(sz.x * 0.15, -sz.y * 0.1, -0.045), Vector3(sz.x * 0.4, sz.y * 0.35, 0.01), (ar[2] as Color).lightened(0.35))
		"lawn_chair":  # a folding lawn chair, as people bring to Downtown Alive
			var cc: Color = Color("2f7fa8")
			for x in [-0.25, 0.25]:
				FP._cylinder(st, Vector3(x, 0.2, -0.05), 0.02, 0.5, Vector3(0, 1, 0.6), Color("c8ccd0"), 4)
				FP._cylinder(st, Vector3(x, 0.2, 0.05), 0.02, 0.5, Vector3(0, 1, -0.6), Color("c8ccd0"), 4)
				FP._box(st, Vector3(x, 0.42, 0.05), Vector3(0.05, 0.04, 0.45), Color("c8ccd0"))
			FP._box(st, Vector3(0, 0.36, 0.02), Vector3(0.5, 0.04, 0.42), cc)
			FP._box(st, Vector3(0, 0.62, 0.26), Vector3(0.5, 0.5, 0.04), cc.lightened(0.1))
		"picnic_blanket":  # a gingham blanket with a basket and a cooler, staked out for the fireworks
			for i in 4:
				for j in 4:
					FP._box(st, Vector3(-0.66 + i * 0.44, 0.015, -0.66 + j * 0.44), Vector3(0.44, 0.02, 0.44), Color("b8322f") if (i + j) % 2 == 0 else Color("f1ede2"))
			FP._box(st, Vector3(0.45, 0.17, 0.4), Vector3(0.42, 0.3, 0.28), Color("a4783e"))
			FP._box(st, Vector3(-0.5, 0.17, -0.45), Vector3(0.45, 0.32, 0.3), Color("2d4f8a"))
			FP._box(st, Vector3(-0.5, 0.35, -0.45), Vector3(0.47, 0.05, 0.32), Color("f1ede2"))
		"bunting_derby":  # yellow and blue Duck Derby pennants
			FP._cylinder(st, Vector3(0, 1.7, 0), 0.06, 3.4, Vector3.UP, Color("e9e4d5"), 6)
			var cols3 := [Color("ffd21f"), Color("1d4a6b"), Color("f1ede2")]
			for i in 9:
				var x := 0.3 + i * 0.5
				var y := 3.2 - 0.3 * sin(PI * float(i) / 8.0)
				FP._tri(st, Vector3(x - 0.2, y, 0), Vector3(x + 0.2, y, 0), Vector3(x, y - 0.42, 0), cols3[i % 3])
				FP._tri(st, Vector3(x + 0.2, y, 0), Vector3(x - 0.2, y, 0), Vector3(x, y - 0.42, 0), cols3[i % 3])
			FP._cylinder(st, Vector3(2.4, 3.15, 0), 0.01, 4.6, Vector3.RIGHT, Color("6a6a6a"), 4)
		_:
			FP._box(st, Vector3(0, 0.5, 0), Vector3(0.6, 1.0, 0.6), Color("c0c0c0"))
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count()>0: mesh.surface_set_material(0, paint())
	if has_lit:
		lit.commit(mesh)
		mesh.surface_set_material(mesh.get_surface_count() - 1, glow())
	_meshes[look] = mesh
	return mesh

# --- collection + summaries -----------------------------------------------------------------------------------

func when_text(eid: String) -> String:
	var d: Dictionary = defs[eid]
	if is_active(eid): return "On now (%s)" % d.dates_text
	var w := next_window(eid)
	if w.is_empty(): return str(d.dates_text)
	var mo: String = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][int(w.date.month) - 1]
	return "Next: %s %d (%s)" % [mo, int(w.date.day), d.dates_text]

func entries() -> Array:
	var g := state()
	var out := []
	for eid in order:
		var d: Dictionary = defs[eid]
		var acts := []
		for a in d.get("activities", []):
			var k := akey(eid, a.id)
			var need := int(a.get("count", 0))
			if a.type == "collect":
				need = a.items.size() if a.has("items") else int(a.get("count", 0))
				if main and main.get_node_or_null("World"): need = _spots_for(eid, a).size()
			var have := 0
			match a.type:
				"collect", "visit_props": have = (g.found.get(k, []) as Array).size()
				"nights": have = (g.nights.get(k, []) as Array).size()
				_: have = 1 if g.done.get(k, false) else 0
			acts.append({"id": a.id, "name": a.name, "done": bool(g.done.get(k, false)), "have": have, "need": maxi(need, 1)})
		out.append({"id": eid, "name": d.name, "active": is_active(eid), "when": when_text(eid), "stamps": g.stamps.get(eid, []),
			"badge": d.get("badge", ""), "badge_done": eid in g.badges, "decor_item": d.get("decor_item", ""),
			"decor_name": d.get("decor_name", ""), "decor_done": d.get("decor_item", "") in g.decor, "activities": acts})
	return out

func granted_decor() -> Array:  # HOME can sync from this (every decor item a seasonal event has handed over)
	return state().decor.duplicate()

# FIXES renders every "collection_provider": [{title, rows: [{label, value, done}]}]
func collection_sections() -> Array:
	var rows := []
	var badges := 0
	for e in entries():
		if e.badge_done: badges += 1
		var stamp_txt := ("Stamps: " + ", ".join(e.stamps.map(func(y): return str(y)))) if not e.stamps.is_empty() else "No stamp yet"
		rows.append({"label": e.name, "value": "%s · %s" % [e.when, stamp_txt], "done": e.badge_done})
		for a in e.activities:
			rows.append({"label": "   " + a.name, "value": "Done" if a.done else ("%d / %d" % [a.have, a.need] if a.need > 1 else "Not yet"), "done": a.done})
		var reward: String = "Badge earned" if e.badge_done else "Join the event"
		if e.decor_name != "": reward = ("Earned · " if e.badge_done else "") + "Home decor: " + e.decor_name + (" (yours)" if e.decor_done else "")
		rows.append({"label": "   Badge: " + e.badge, "value": reward, "done": e.badge_done})
	return [{"title": "Seasonal events  %d / %d badges" % [badges, order.size()], "rows": rows}]
