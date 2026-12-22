# b36 SOCIAL: photo requests and the photo album (data/content/photo_requests.json; source data/activities/).
# A child of content/content.gd. Residents ask for a photo of a real Greenville place or thing; a few requests are open
# at a time (open_slots, pool order, residents who are in town), and an untouched one rotates out after rotate_days so
# new asks turn up. They are light quests: no timer, no fail, they never block free exploration (info cards, lore and
# secrets keep running while you take them).
#   framing   ui/photo_mode.gd asks matching(cam) when a postcard is saved: forgiving. The target point only has to be in
#             the frame (with an 8% margin past the edges), within max_m of the camera (and past min_m), under the
#             optional time of day ("sunset", "night", "morning", "day") and "below" (camera under the target by
#             below_m). No occlusion test. objective(cam) is the live hint line in photo mode.
#   deliver   talk to the resident: "Here's your photo" pays bucks and friendship (friends.gd), the photo stays in the
#             album (save.photo_album) and a card shows it.
# Save: save.photo_req {open, since {id: day}, taken, delivered, rested {id: day}, heard, tracked, day}, save.photo_album.
# Groups: "photo_requests" (this API, map_markers() / tracked_summary() for the map), "photo_album" (photos() for HOME:
# a home wall can hang them), "collection_provider".
extends Node

const DATA := "res://data/content/photo_requests.json"
const MARGIN := 1.08
var content: Node
var data: Dictionary = {}
var by_id: Dictionary = {}
var _day_t := 0.0
var last_match: Array = []        # checks: the requests the last postcard met
var last_reason := ""             # checks: why the last match failed for the tracked / first open request

func _ready():
	name = "PhotoRequests"
	add_to_group("photo_requests")
	add_to_group("photo_album")
	add_to_group("collection_provider")
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else {}
	data = d if d is Dictionary else {}
	for r in data.get("requests", []): by_id[r.id] = r

func main() -> Node:
	return content.main if content else null

func friends() -> Node:
	return content.get_node_or_null("Friends") if content else null

func st() -> Dictionary:
	return content.st()

func today() -> int:
	var m := main()
	return int(m.env.day) if m and m.get("env") else 0

func state() -> Dictionary:
	var s := st()
	if not s.get("photo_req") is Dictionary: s.photo_req = {}
	var g: Dictionary = s.photo_req
	for k in ["open", "taken", "delivered", "heard"]:
		if not g.get(k) is Array: g[k] = []
	for k in ["since", "rested"]:
		if not g.get(k) is Dictionary: g[k] = {}
	if not g.has("tracked"): g.tracked = ""
	return g

func album() -> Array:
	var s := st()
	if not s.get("photo_album") is Array: s.photo_album = []
	return s.photo_album

func req(id: String) -> Dictionary:
	return by_id.get(id, {})

func npc_name(id: String) -> String:
	return str(content.npc(id).get("name", id)) if content else id

# --- the open set ------------------------------------------------------------------------------------------------------
func _npc_ok(npc_id: String) -> bool:
	if content == null: return true
	var n: Dictionary = content.npc(npc_id)
	return not n.is_empty() and content.npc_available(n)

func refresh():
	var g := state()
	var before: Array = g.open.duplicate()
	g.open = g.open.filter(func(id): return by_id.has(id) and id not in g.delivered)
	_fill(g)
	if g.open != before and content and content.has_method("refresh_npc_tags"): content.refresh_npc_tags()

func _fill(g: Dictionary):
	var slots := int(data.get("open_slots", 3))
	for pass_ in 2:  # resting requests come back only if nothing else can open
		for r in data.get("requests", []):
			if g.open.size() >= slots: return
			if r.id in g.open or r.id in g.delivered or not _npc_ok(r.npc): continue
			if pass_ == 0 and g.rested.has(r.id) and today() - int(g.rested[r.id]) < int(data.get("rotate_days", 2)) * 3: continue
			if g.open.any(func(o): return req(o).get("npc", "") == r.npc): continue  # one ask per resident at a time
			g.open.append(r.id)
			g.since[r.id] = today()
			g.rested.erase(r.id)

# Once a game day: an open request nobody has started (not taken, not tracked, not just heard about) for rotate_days
# rests, and the next one in the pool opens.
func rotate():
	var g := state()
	if int(g.get("day", -1)) == today(): return
	g.day = today()
	for id in g.open.duplicate():
		if id in g.taken or id == g.tracked: continue
		if today() - int(g.since.get(id, today())) >= int(data.get("rotate_days", 2)):
			g.open.erase(id)
			g.rested[id] = today()
	refresh()

func open_requests() -> Array:
	return state().open.map(func(id): return req(id)).filter(func(r): return not r.is_empty())

func is_open(id: String) -> bool: return id in state().open
func is_taken(id: String) -> bool: return id in state().taken
func is_delivered(id: String) -> bool: return id in state().delivered

func for_npc(npc_id: String) -> Dictionary:
	for id in state().open:
		if req(id).get("npc", "") == npc_id: return req(id)
	return {}

func track(id: String):
	state().tracked = id if state().tracked != id else ""
	content.commit("")

# --- framing -----------------------------------------------------------------------------------------------------------
func target_pos(r: Dictionary, cam_pos := Vector3.INF) -> Vector3:
	var t: Dictionary = r.get("target", {})
	var m := main()
	if m == null: return Vector3.INF
	if t.has("landmark"):
		var at: Vector3 = m.lm.get(str(t.landmark), Vector3.INF)
		if not at.is_finite(): return at
		return at + Vector3.UP * float(t.get("dy", 0.0 if r.get("below", false) else 2.0))
	if t.get("mice", false):
		var ix = get_node_or_null("/root/Interact")
		var games = ix.explore.minigames if ix and ix.get("explore") and ix.explore.get("minigames") else null
		var pts: Array = games.mice if games and games.get("mice") else []
		var best := Vector3.INF
		for q in pts:
			var at: Vector3 = m.ground(q) + Vector3.UP * 0.3
			if not best.is_finite() or (cam_pos.is_finite() and at.distance_to(cam_pos) < best.distance_to(cam_pos)): best = at
		return best
	if t.has("group"):  # b36: a world node with photo_spot() (the UNITY sign: world/unity_sign.gd), else the fixed xz
		var n: Node = get_tree().get_first_node_in_group(str(t.group)) if is_inside_tree() else null
		if n and n.has_method("photo_spot"):
			var ps: Dictionary = n.photo_spot()
			if ps.get("look") is Vector3: return ps.look
		if t.has("xz"):
			return m.ground(Vector2(float(t.xz[0]), float(t.xz[1]))) + Vector3.UP * float(t.get("dy", 1.3))
		return Vector3.INF
	if t.has("rider"):
		var p: Node3D = m.me()
		return p.global_position + Vector3.UP * 1.0 if p else Vector3.INF
	return Vector3.INF

func on_trail(pos: Vector3, r := 8.0) -> bool:
	var w = main().get_node_or_null("World") if main() else null
	if w == null or not w.has_method("_sg"): return false
	var xz := Vector2(pos.x, pos.z)
	if w._on_street(xz):   # South Main crosses above the trail: up there she is on the street
		var below: float = w.ground_y(xz, true)
		if pos.y > below + 2.2 and w.ground_y(xz) > below + 2.2: return false
	var c := Vector2i(floori(pos.x / 32.0), floori(pos.z / 32.0))
	for dx in [-1, 0, 1]:
		for dz in [-1, 0, 1]:
			for sg in w._sg(c + Vector2i(dx, dz)):
				if sg[3] and xz.distance_to(Geometry2D.get_closest_point_to_segment(xz, sg[0], sg[1])) < r: return true
	return false

# Everything a match needs, from a camera (the photo camera, or any camera in checks).
func context(cam: Camera3D, hidden := false) -> Dictionary:
	var m := main()
	var vp := cam.get_viewport().get_visible_rect().size if cam.is_inside_tree() else Vector2(16, 9)
	var p: Node3D = m.me() if m else null
	var env = m.env if m else null
	var h: float = float(env.hour) if env else 12.0
	return {"cam": cam.global_position, "basis": cam.global_basis, "fov": cam.fov, "aspect": vp.x / maxf(vp.y, 1.0),
		"hour": h, "elev": float(env.solar(h).x) if env else 45.0, "band": str(env.band(h)) if env else "day",
		"rider_mode": str(p.get("mode")) if p else "", "rider_hidden": hidden, "rider_pos": p.global_position if p else Vector3.INF,
		"on_trail": on_trail(p.global_position) if p and open_requests().any(func(r): return r.get("target", {}).has("rider")) else false}

static func time_ok(want: String, hour: float, elev: float, band: String) -> bool:
	match want:
		"sunset": return band == "dusk" or (hour >= 15.0 and hour <= 21.5 and elev < 16.0 and elev > -8.0)
		"night": return band == "night" or elev < 0.0
		"morning": return (hour >= 5.0 and hour <= 10.5) or band == "dawn"
		"day": return elev > 4.0
	return true

# "" when the request is met, else a reason code: far, near, behind, out, time, below, mode, hidden, trail, missing.
func check(r: Dictionary, ctx: Dictionary) -> String:
	if r.is_empty(): return "missing"
	var t: Dictionary = r.get("target", {})
	if t.has("rider"):
		if str(ctx.get("rider_mode", "")) not in ["bike", "ebike", "cargo_bike"]: return "mode"
		if ctx.get("rider_hidden", false): return "hidden"
		if t.get("trail", false) and not ctx.get("on_trail", false): return "trail"
	var at: Vector3 = ctx.get("target", Vector3.INF) if ctx.has("target") else target_pos(r, ctx.cam)
	if not at.is_finite(): return "missing"
	var d: Vector3 = at - Vector3(ctx.cam)
	var dist := d.length()
	if dist > float(r.get("max_m", 120.0)): return "far"
	if dist < float(r.get("min_m", 0.0)): return "near"
	var b: Basis = ctx.basis
	var z := d.dot(-b.z)
	if z <= 0.05: return "behind"
	var half_v := deg_to_rad(float(ctx.fov)) * 0.5
	var half_h := atan(tan(half_v) * float(ctx.get("aspect", 16.0 / 9.0)))
	if atan2(absf(d.dot(b.x)), z) > half_h * MARGIN or atan2(absf(d.dot(b.y)), z) > half_v * MARGIN: return "out"
	if r.get("below", false) and Vector3(ctx.cam).y > at.y - float(r.get("below_m", 3.0)): return "below"
	if str(r.get("time", "")) != "" and not time_ok(str(r.time), float(ctx.hour), float(ctx.elev), str(ctx.band)): return "time"
	return ""

func reason_text(code: String, r: Dictionary, ctx: Dictionary) -> String:
	var U := preload("res://ui/units.gd")
	match code:
		"far":
			var at := target_pos(r, ctx.cam)
			return "Move closer · " + U.distance(maxf(0.0, at.distance_to(ctx.cam) - float(r.get("max_m", 120.0)))) if at.is_finite() else "Move closer"
		"near": return "Step back a little"
		"behind", "out": return "Turn the camera to frame it"
		"below": return "Get down below it and look up"
		"time": return {"sunset": "Come back when the sun is low in the evening", "night": "Come back after dark", "morning": "Come back in the morning", "day": "Come back in the daytime"}.get(str(r.get("time", "")), "Wrong time of day")
		"mode": return "Ride a bike for this one"
		"hidden": return "Show yourself in the photo"
		"trail": return "Get onto the Swamp Rabbit Trail"
		"missing": return str(r.get("hint", ""))
	return ""

# The open, not yet delivered requests this camera would meet now.
func matching(cam: Camera3D, hidden := false) -> Array:
	var ctx := context(cam, hidden)
	var out: Array = []
	last_reason = ""
	for r in open_requests():
		if is_delivered(r.id): continue
		var why := check(r, ctx)
		if why == "": out.append(r.id)
		elif last_reason == "" or r.id == state().tracked: last_reason = why
	return out

# A saved postcard met these requests: they are taken and the photo goes in the album.
func record(ids: Array, meta: Dictionary):
	last_match = ids.duplicate()
	if ids.is_empty(): return
	var g := state()
	for id in ids:
		var r := req(id)
		if id not in g.taken: g.taken.append(id)
		var entry := {"id": "%s_%d" % [id, Time.get_ticks_msec()], "req": id, "title": str(r.title), "npc": str(r.npc), "npc_name": npc_name(r.npc),
			"file": str(meta.get("file", "")), "thumb": str(meta.get("thumb", "")), "date": str(meta.get("date", "")), "clock": str(meta.get("clock", "")),
			"place": str(meta.get("place", "")), "delivered": false}
		var a := album()
		var i := _album_index(id)
		if i >= 0 and not a[i].get("delivered", false): a[i] = entry  # a newer shot replaces one not handed over yet
		elif i < 0: a.append(entry)
	content.refresh_npc_tags()

func _album_index(req_id: String) -> int:
	var a := album()
	for i in a.size():
		if str(a[i].get("req", "")) == req_id: return i
	return -1

# The live line under the photo-mode objective (tracked request first, else the nearest open one): "" when none.
var _obj_cache := ["", 0]
func objective(cam: Camera3D, hidden := false) -> String:
	if Time.get_ticks_msec() - int(_obj_cache[1]) < 200: return _obj_cache[0]  # photo mode asks every frame
	_obj_cache = [_objective(cam, hidden), Time.get_ticks_msec()]
	return _obj_cache[0]

func _objective(cam: Camera3D, hidden := false) -> String:
	var open := open_requests().filter(func(r): return not is_delivered(r.id) and not is_taken(r.id))
	if open.is_empty(): return ""
	var ctx := context(cam, hidden)
	var pick: Dictionary = {}
	for r in open:
		if r.id == state().tracked: pick = r
	if pick.is_empty():
		var best := INF
		for r in open:
			if check(r, ctx) == "": return "Photo request · %s for %s\nIn frame · Save your postcard" % [r.title, npc_name(r.npc)]
			var at := target_pos(r, ctx.cam)
			var d := at.distance_to(ctx.cam) if at.is_finite() else INF
			if d < best: best = d; pick = r
	if pick.is_empty() or (state().tracked != pick.id and target_pos(pick, ctx.cam).distance_to(ctx.cam) > float(pick.get("max_m", 120.0)) * 3.0): return ""
	var why := check(pick, ctx)
	return "Photo request · %s for %s\n%s" % [pick.title, npc_name(pick.npc), "In frame · Save your postcard" if why == "" else reason_text(why, pick, ctx)]

# --- delivery (conversation) ---------------------------------------------------------------------------------------------
func choices(npc_id: String) -> Array:
	var r := for_npc(npc_id)
	if r.is_empty(): return []
	if is_taken(r.id): return [["Here's your photo: " + str(r.title), deliver.bind(r.id)]]
	return [["About that photo..." if r.id in state().heard else "Need a photo of anything?", show_ask.bind(r.id)]]

func show_ask(id: String):
	var r := req(id)
	var f := friends()
	var g := state()
	if id not in g.heard: g.heard.append(id)
	var text := "%s\n\n(%s · +%d Rabbit Bucks)" % [str(r.ask), str(r.hint), int(r.get("bucks", 0))]
	var buttons: Array = [["I'll take it!", take.bind(id)], ["Back", f.back_to.bind(r.npc)]]
	if g.tracked == id:
		buttons = [["On my way", content.close_talk], ["Take it off the map", func(): track(id); f.back_to(r.npc)]]
	f._page(r.npc, text, buttons)

# A promise ends the talk: she is on her way, and the next press of A cannot take it back.
func take(id: String):
	var r := req(id)
	if state().tracked != id: track(id)
	content.close_talk()
	content.commit("On your map: %s. P to open the camera." % r.title)

func deliver(id: String) -> bool:
	var r := req(id)
	var g := state()
	if r.is_empty() or id not in g.taken or id in g.delivered: return false
	g.delivered.append(id)
	g.open.erase(id)
	if g.tracked == id: g.tracked = ""
	var s := st()
	s.bucks = int(s.get("bucks", 0)) + int(r.get("bucks", 0))
	var i := _album_index(id)
	var thumb := ""
	if i >= 0:
		album()[i].delivered = true
		thumb = str(album()[i].get("thumb", ""))
	var f := friends()
	var fp := 0
	if f:
		fp = int(f.points.get("photo", 35))
		f.add(r.npc, fp, "photo")
	refresh()
	content.commit("Photo delivered: %s · +%d Rabbit Bucks" % [r.title, int(r.get("bucks", 0))])
	content.refresh_npc_tags()
	if f: f._page(r.npc, str(r.get("thanks", "Thank you!")), [["Back", f.back_to.bind(r.npc)], ["Bye", content.close_talk]])
	var vc = content.victory()
	if vc:
		vc.celebrate({"id": id, "title": str(r.title), "kicker": "★  Photo delivered  ★", "bucks": int(r.get("bucks", 0)),
			"rewards": ["Friendship with " + npc_name(r.npc)], "lore": [], "image": thumb,
			"line": "%s: “%s”" % [npc_name(r.npc), str(r.get("thanks", ""))], "next": "Kept in your photo album"})
	return true

# --- map, journal, album, collection ---------------------------------------------------------------------------------------
func map_markers() -> Array:
	var out: Array = []
	var m := main()
	for r in open_requests():
		var at := target_pos(r)
		var t: Dictionary = r.get("target", {})
		if t.has("rider") and m: at = m.lm.get("swamp_rabbit_cafe", Vector3.INF)
		if t.get("mice", false) and m: at = m.lm.get("main_street", at)
		if is_taken(r.id) and is_instance_valid(content.npcs.get(r.npc)): at = content.npcs[r.npc].global_position   # now it is about the person
		if not at.is_finite(): continue
		out.append({"pos": at, "kind": "photo_request", "label": ("Photo for %s · %s" % [npc_name(r.npc), r.title]) if not is_taken(r.id) else ("Deliver to %s · %s" % [npc_name(r.npc), r.title]), "id": r.id, "tracked": r.id == state().tracked})
	return out

# The map card (content.active_mission_summary) while a request is tracked: the same keys as the mission summary.
func tracked_summary() -> Dictionary:
	var id: String = state().tracked
	var r := req(id)
	if r.is_empty() or not is_open(id): return {}
	return {"id": id, "title": str(r.title), "giver": npc_name(r.npc), "objective": ("Deliver it to %s" % npc_name(r.npc)) if is_taken(id) else str(r.hint),
		"step_text": "Photo request · +%d Rabbit Bucks" % int(r.get("bucks", 0)), "progress": 0.5 if is_taken(id) else -1.0, "progress_label": "",
		"state": "active", "chapter": 0, "final": false, "gig": false, "photo": true}

func journal_rows() -> Array:
	var out: Array = []
	for r in open_requests():
		out.append({"id": r.id, "title": r.title, "npc": npc_name(r.npc), "status": "taken" if is_taken(r.id) else "open", "hint": r.hint,
			"bucks": int(r.get("bucks", 0)), "tracked": r.id == state().tracked})
	return out

# HOME: the album, oldest first. {id, req, title, npc, npc_name, file, thumb, date, clock, place, delivered}; file / thumb
# are user:// PNGs ("" on a headless run).
func photos() -> Array:
	return album().duplicate(true)

func collection_sections() -> Array:
	var rows: Array = []
	for e in album():
		rows.append({"label": str(e.title), "value": ("Delivered to " if e.get("delivered", false) else "Taken · deliver to ") + str(e.npc_name), "done": e.get("delivered", false)})
	for r in open_requests():
		if not is_taken(r.id): rows.append({"label": str(r.title), "value": "Asked by %s · %s" % [npc_name(r.npc), r.hint], "done": false})
	return [{"title": "Photo album · %d / %d requests" % [state().delivered.size(), by_id.size()], "rows": rows}]

func _process(dt: float):
	if content == null or main() == null: return
	_day_t -= dt
	if _day_t <= 0.0:
		_day_t = 5.0
		rotate()
		if state().open.size() < int(data.get("open_slots", 3)): refresh()
