# Events autoload: the game calendar and Greenville's real events on it (docs/CONTENT.md "data/events").
# Calendar: game day 0 = the 1st of the month of first launch (user://calendar.json); each game day is one
# calendar day (env.day), so the game year is the real 12-month year; season follows the month on each new day.
# data/events/events.json holds the rules, placement and props; data/events/events_content.json the names,
# blurbs, NPC lines and two activities per event (merged by id). Host-authoritative: a client gets the host's
# epoch and active list from Net (forced). Works without Main (tools/check_events.gd): hour/day live here.
# Placeholders: labeled boxes until Codex's props land at res://assets/v2/props/events/<kind>.glb.
extends Node

const CAL := "user://calendar.json"
const SHARED := "user://events_shared.json"
const OVERRIDE := "user://event_override.json"
const MAIN_ST := ["North Main Street", "South Main Street"]
const USE_R := 3.5
const FESTIVALS := ["artisphere", "jazz_fest", "fall_for_greenville", "christmas_parade"]  # Audio.music.festival
const LORE := preload("res://events/lore.gd")
# kind -> [placeholder size, color, emissive energy (0 = none), label]
const PROPS := {
	"food_tent": [Vector3(3, 3, 3), Color("#C8553D"), 0.0, "Food tent"],
	"booth_tent": [Vector3(3, 2.8, 3), Color("#F2EAD3"), 0.0, "Artist booth"],
	"stage": [Vector3(12, 1.2, 8), Color("#3B3B45"), 0.0, "Stage"],
	"barrier": [Vector3(2.5, 1.1, 0.3), Color("#E8E8E8"), 0.0, "Barrier"],
	"ice_rink": [Vector3(30, 0.06, 15), Color("#DDF1FF"), 0.0, "Ice on Main rink"],
	"parade_float": [Vector3(3, 2.5, 7), Color("#B03A2E"), 0.4, "Parade float"],
	"marcher": [Vector3(0.5, 1.7, 0.5), Color("#1F3A93"), 0.0, "Marcher"],
	"string_lights": [Vector3(1, 0.06, 0.06), Color("#FFD27A"), 3.0, "String lights"],
	"wreath": [Vector3(0.8, 0.8, 0.15), Color("#2E6B30"), 0.6, "Wreath"],
	"stadium_lights": [Vector3(2, 30, 2), Color("#9A9A9A"), 0.0, "Stadium lights"],
	"fireworks": [Vector3(1, 1, 1), Color("#333333"), 0.0, "Fireworks launch"],
}

signal changed(active: Array)       # active event ids moved (crowd, traffic, audio listeners)
signal started(id: String)
signal ended(id: String)

var epoch := {}                     # {year, month}
var defs := {}                      # id -> events.json def merged with events_content.json
var order := []
var active: Array = []
var forced = null                   # client: the host's active ids (Net), else null
var festival_override := ""        # host's saved free-play event; empty = live calendar
var banner := ""
var hour := 12.0                    # standalone clock (no Main / env)
var day := 0
var props := {}                     # id -> Array[Node3D]
var closed := []                    # PackedVector2Array polylines closed to ambient traffic
var shared := {}                    # host: activity key (no year) -> [rider names] (shared event progress)
var awards := []                    # standalone: claimed keys
var fireworks := 0                  # bursts launched
var weather := "clear"              # mirror of Weather.state (game/weather)
var root3d := Node3D.new()
var lore: Node
var _lm := {}                       # landmark id -> [Vector2 xz, heading_deg]
var _graph: AStar2D
var _main_segs := []
var _cross := {}
var _t := 0.0
var _fw_t := {}                     # launcher node id -> next burst time
var _clock := 0.0
var _progress := {}                 # activity key -> float
var _used := {}                     # activity key -> {prop id: true}
var _sent := {}
var _last_photos := 0
var _last_pos = null
var _lap_a = null
var _season_day = null
var _rental := false
var ui := CanvasLayer.new()
var hud := Label.new()
var big := Label.new()
var _big_until := 0.0
var overlay: Control

static func load_data(content_name: String, repo_rel: String):
	for p in ["res://data/content/" + content_name, ProjectSettings.globalize_path("res://").path_join("../" + repo_rel)]:
		if FileAccess.file_exists(p):  # ponytail: repo path until osm_to_world.py copies it (hook)
			return JSON.parse_string(FileAccess.get_file_as_string(p))
	return null

func _ready():
	name = "Events"
	process_mode = Node.PROCESS_MODE_ALWAYS
	root3d.name = "EventProps"
	add_child(root3d)
	var ev = load_data("events.json", "data/events/events.json")
	var ct = load_data("events_content.json", "data/events/events_content.json")
	var cd := {}
	for e in (ct.events if ct else []):
		cd[e.id] = e
	for e in (ev.events if ev else []):
		defs[e.id] = e
		defs[e.id].content = cd.get(e.id, {})
		order.append(e.id)
	for l in JSON.parse_string(FileAccess.get_file_as_string("res://data/landmarks.json")):
		_lm[l.id] = [Vector2(l.x, l.z), float(l.get("heading_deg", 0.0))]
	var c = JSON.parse_string(FileAccess.get_file_as_string(CAL)) if FileAccess.file_exists(CAL) else null
	if c is Dictionary and c.has("year"):
		epoch = {"year": int(c.year), "month": int(c.month)}
	else:
		var now := Time.get_date_dict_from_system()
		epoch = {"year": now.year, "month": now.month}
		var f := FileAccess.open(CAL, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(epoch))
	var s = JSON.parse_string(FileAccess.get_file_as_string(SHARED)) if FileAccess.file_exists(SHARED) else null
	shared = s if s is Dictionary else {}
	var choice = JSON.parse_string(FileAccess.get_file_as_string(OVERRIDE)) if FileAccess.file_exists(OVERRIDE) else null
	if choice is Dictionary and String(choice.get("id", "")) in defs:
		festival_override = String(choice.id)
	ui.layer = 4
	add_child(ui)
	hud.position = Vector2(18, 134)  # the top-left column under ui/hud.gd's card, in its pill (hidden while empty)
	hud.theme_type_variation = "HudPill"
	hud.add_theme_font_size_override("font_size", 15)
	ui.add_child(hud)
	big.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	big.position += Vector2(-320, -160)
	big.custom_minimum_size = Vector2(640, 0)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.autowrap_mode = TextServer.AUTOWRAP_WORD
	big.add_theme_font_size_override("font_size", 28)
	big.self_modulate.a = 0.0  # data only (checks read it): ui/hud.gd draws it as its title card
	big.visible = false
	ui.add_child(big)
	lore = LORE.new()
	lore.ev = self
	add_child(lore)

# --- calendar -----------------------------------------------------------------------------------

func main() -> Node:
	return get_tree().root.get_node_or_null("Main")

func env() -> Node:
	var m := main()
	return m.env if m and m.env else null

func now_day() -> int:
	return env().day if env() else day

func now_hour() -> float:
	return env().hour if env() else hour

func _epoch_unix() -> int:
	return Time.get_unix_time_from_datetime_dict({"year": epoch.year, "month": epoch.month, "day": 1, "hour": 12, "minute": 0, "second": 0})

func date(d = null) -> Dictionary:  # {year, month, day, weekday (0 = Sunday)}; default today
	if d == null: d = now_day()
	return Time.get_datetime_dict_from_unix_time(_epoch_unix() + d * 86400)

func date_text() -> String:
	var d := date()
	return "%s %s %d" % [["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][d.weekday], ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][d.month - 1], d.day]

static func season_for(month: int) -> String:
	return ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer", "fall", "fall", "fall", "winter"][month - 1]

# Jump the calendar (checks, debug): the next y-m-d on or after the epoch, at hour h.
func set_date(y: int, m: int, d: int, h: float):
	var days := -1
	while days < 0:
		days = int(round((Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": 12, "minute": 0, "second": 0}) - _epoch_unix()) / 86400.0))
		y += 1
	day = days
	hour = h
	var e := env()
	if e:
		e.day = days
		e.set_season(season_for(m))
		e.set_hour(h)
	_season_day = days
	refresh()

func _in(arr: Array, v: int) -> bool:
	return arr.any(func(x): return int(x) == v)

func match_when(w: Dictionary, d: int, h: float) -> bool:
	var hs: Array = w.get("hours", [0, 24])
	var a := float(hs[0])
	var b := float(hs[1])
	if a <= b and (h < a or h >= b):
		return false
	if a > b:  # window past midnight: the small hours belong to the evening before
		if h < b: d -= 1
		elif h < a: return false
	var dt := date(d)
	if w.has("months") and not _in(w.months, dt.month): return false
	if w.has("weekdays") and not _in(w.weekdays, dt.weekday): return false
	if w.has("nth_weekend"):  # Fri..Sun around the n-th Saturday of the month
		var nw: Dictionary = w.nth_weekend
		var wd1: int = date(d - dt.day + 1).weekday
		var sat: int = 1 + (6 - wd1 + 7) % 7 + 7 * (int(nw.n) - 1)
		if dt.month != int(nw.month) or dt.day < sat - 1 or dt.day > sat + 1: return false
	if w.has("nth_weekday"):
		var n: Dictionary = w.nth_weekday
		if dt.month != int(n.month) or dt.weekday != int(n.weekday) or (dt.day - 1) / 7 != int(n.n) - 1: return false
	if w.has("dates"):
		var cur: int = dt.month * 100 + dt.day
		var hit := false
		for r in w.dates:
			var s := int(r[0].replace("-", ""))
			var e := int(r[1].replace("-", ""))
			hit = hit or (cur >= s and cur <= e if s <= e else cur >= s or cur <= e)
		if not hit: return false
	return true

func is_active(id: String) -> bool:
	return id in active

func event_options() -> Array:
	return order.map(func(id): return {"id": id, "name": defs[id].content.get("display_name", id.replace("_", " ").capitalize()), "selected": id == festival_override})

# The pause menu calls this on either peer. The host validates and broadcasts through Net's world_state.
func set_festival_override(id: String) -> bool:
	if id != "" and not defs.has(id):
		return false
	var m := main()
	if id != "" and m and m.has_method("free_play") and not m.free_play():
		return false
	if not multiplayer.is_server():
		request_festival_override.rpc_id(1, id)
		return true
	festival_override = id
	var f := FileAccess.open(OVERRIDE, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify({"id": id}))
	refresh()
	return true

@rpc("any_peer", "call_remote", "reliable")
func request_festival_override(id: String):
	if multiplayer.is_server():
		set_festival_override(id)

func active_now() -> Array:
	if forced is Array:
		return forced
	var m := main()
	if festival_override != "" and (m == null or not m.has_method("free_play") or m.free_play()):
		return [festival_override]
	return order.filter(func(id): return match_when(defs[id].when, now_day(), now_hour()))

# --- activation, props ---------------------------------------------------------------------------

func refresh():
	var now := active_now()
	if now == active:
		return
	for id in active.filter(func(x): return x not in now):
		for n in props.get(id, []):
			_fw_t.erase(n.get_instance_id())
			n.queue_free()
		for burst in root3d.get_children():
			if burst.get_meta("event_owner", "") == id:
				burst.queue_free()
		props.erase(id)
		ended.emit(id)
	var fresh: Array = now.filter(func(x): return x not in active)
	active = now.duplicate()
	for id in fresh:
		if defs.has(id):
			_place(id)
		started.emit(id)
	closed = []
	for id in active:
		if defs.has(id) and defs[id].get("road_closed", false):
			closed.append(main_st_path(defs[id].place.main_st))
	banner = ""
	for id in order:
		if id in active and defs[id].get("banner"):
			banner = defs[id].banner
			break
	if fresh.size() and defs.has(fresh[0]) and main() and main().me():
		show_big(defs[fresh[0]].get("banner", ""), defs[fresh[0]].content.get("blurb", ""))
	var au = get_node_or_null("/root/Audio")
	if au and "ballgames" in au:
		au.ballgames = "drive_game_night" in active  # crowd_stadium bed follows the home-game calendar
	var mu = get_node_or_null("/root/Audio/Music")  # audio implementer's generative score
	if mu:
		if "festival" in mu: mu.festival = FESTIVALS.any(func(x): return x in active)
		if "december" in mu: mu.december = "holiday_lights" in active or "ice_on_main" in active  # mid-Nov .. Jan
	changed.emit(active)

func show_big(title: String, line: String):
	big.text = title + ("\n" + line if line else "")
	big.visible = title != ""
	var h: Node = main().get_node_or_null("HUD") if main() else null
	if h and title != "":
		h.show_card(title, line)
	_big_until = _clock + 7.0

func xz_of(place: String, off = null) -> Vector2:
	return _lm.get(place, [Vector2.ZERO])[0] + (Vector2(off[0], off[1]) if off else Vector2.ZERO)

func ground(xz: Vector2, place := "") -> Vector3:
	var m := main()
	if m and place == "liberty_bridge" and m.lm.has(place):
		return Vector3(xz.x, m.lm[place].y, xz.y)  # deck height
	if m and m.has_node("World"):
		return m.ground(xz)
	return Vector3(xz.x, 0, xz.y)

# Main St between two ends (landmark id or cross street name), as a polyline along the real road graph.
func main_st_path(ends: Array) -> PackedVector2Array:
	if _graph == null:
		_graph = AStar2D.new()
		var ids := {}
		var w: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/world.json"))
		var ms := xz_of("main_street")
		for r in w.roads:
			if r.get("name", "") in MAIN_ST and Vector2(r.pts[0][0], r.pts[0][1]).distance_to(ms) < 3000:
				var prev := -1
				for q in r.pts:
					var k := Vector2i(roundi(q[0] * 2), roundi(q[1] * 2))
					if not ids.has(k):
						ids[k] = ids.size()
						_graph.add_point(ids[k], Vector2(q[0], q[1]))
					if prev >= 0 and prev != ids[k]:
						_graph.connect_points(prev, ids[k])
						_main_segs.append([_graph.get_point_position(prev), _graph.get_point_position(ids[k])])
					prev = ids[k]
			elif r.get("name", "") != "":
				for i in r.pts.size() - 1:
					_cross.get_or_add(r.name, []).append([Vector2(r.pts[i][0], r.pts[i][1]), Vector2(r.pts[i + 1][0], r.pts[i + 1][1])])
	var pts := []
	for e in ends:
		pts.append(_graph.get_closest_point(_end_xz(e)))
	return _graph.get_point_path(pts[0], pts[1])

func _end_xz(e: String) -> Vector2:
	if _lm.has(e):
		return _lm[e][0]
	var best := Vector2.INF
	var ms := xz_of("main_street")
	for n in _cross:
		if not n.ends_with(e): continue
		for b in _cross[n]:
			for a in _main_segs:
				var hit = Geometry2D.segment_intersects_segment(a[0], a[1], b[0], b[1])
				if hit != null and hit.distance_to(ms) < best.distance_to(ms):
					best = hit
	return best if best != Vector2.INF else ms

static func path_len(p: PackedVector2Array) -> float:
	var l := 0.0
	for i in p.size() - 1:
		l += p[i].distance_to(p[i + 1])
	return l

static func path_at(p: PackedVector2Array, s: float) -> Array:  # [xz, unit direction]
	for i in p.size() - 1:
		var l := p[i].distance_to(p[i + 1])
		if s <= l or i == p.size() - 2:
			var d := (p[i + 1] - p[i]).normalized()
			return [p[i] + d * clampf(s, 0, l), d]
		s -= l
	return [p[0] if p.size() else Vector2.ZERO, Vector2.UP]

static func dist_to_path(p: PackedVector2Array, q: Vector2) -> float:
	var best := INF
	for i in p.size() - 1:
		best = minf(best, q.distance_to(Geometry2D.get_closest_point_to_segment(q, p[i], p[i + 1])))
	return best

func _xf(xz: Vector2, dir: Vector2, place := "", up := 0.0) -> Transform3D:
	var at := ground(xz, place) + Vector3.UP * up
	return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), at)  # -Z faces dir

static var _mats := {}
func _prop(kind: String, xf: Transform3D, label: bool, size_override := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = kind
	n.transform = xf
	n.set_meta("kind", kind)
	n.add_to_group("event_prop")
	root3d.add_child(n)
	for path in ["res://assets/v2/props/events/%s.glb" % kind, "res://assets/v2/props/%s.glb" % kind]:
		if ResourceLoader.exists(path):
			n.add_child(load(path).instantiate())
			return n
	var spec: Array = PROPS[kind]
	var size: Vector3 = size_override if size_override != Vector3.ZERO else spec[0]
	if kind != "fireworks":
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.mesh.size = size
		m.position.y = size.y / 2
		if not _mats.has(kind):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = spec[1]
			if spec[2] > 0.0:
				mat.emission_enabled = true
				mat.emission = spec[1]
				mat.emission_energy_multiplier = spec[2]
				mat.set_meta("base_e", spec[2])
			_mats[kind] = mat
		m.material_override = _mats[kind]
		m.visibility_range_end = 900.0
		n.add_child(m)
	if kind == "stadium_lights":
		var l := OmniLight3D.new()
		l.name = "lamp"
		l.position.y = size.y
		l.omni_range = 160.0
		l.light_energy = 4.0
		l.light_color = Color(1.0, 0.97, 0.9)
		n.add_child(l)
	if label:
		var t := Label3D.new()
		t.text = spec[3] + " (placeholder)"
		t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		t.position.y = size.y + 1.0
		t.visibility_range_end = 120.0
		preload("res://content/content.gd").style_tag(t)
		n.add_child(t)
	props.get_or_add(xf_owner, []).append(n)
	return n

var xf_owner := ""
func _place(id: String):
	var e: Dictionary = defs[id]
	xf_owner = id
	props[id] = []
	var w: Node = main().get_node_or_null("World") if main() else null
	for pr: Dictionary in e.get("props", []):
		var kind: String = pr.kind
		var path := main_st_path(pr.get("main_st", e.place.get("main_st", ["main_street", "main_street"]))) if pr.at in ["along", "ends", "trees_along", "lamps", "parade"] else PackedVector2Array()
		var place: String = pr.get("place", e.place.get("point", ""))
		var c := xz_of(place, pr.get("offset", e.place.get("offset") if place == e.place.get("point", "") else null))
		var nodes := []
		match pr.at:
			"along":
				var L := path_len(path)
				var n: int = int(pr.count) if pr.has("count") else int(L / float(pr.spacing_m))
				for i in n:
					var s: Array = path_at(path, (i + 0.5) * L / n)
					for side in int(pr.get("sides", 2)):
						var sg := 1.0 if side == 0 else -1.0
						var q: Vector2 = s[0] + s[1].orthogonal() * float(pr.lateral_m) * sg
						nodes.append(_prop(kind, _xf(q, -s[1].orthogonal() * sg), i % 6 == 0))
			"ends":
				for s in [path_at(path, 0.0), path_at(path, path_len(path))]:
					for k in [-1, 0, 1]:
						nodes.append(_prop(kind, _xf(s[0] + s[1].orthogonal() * 2.8 * k, s[1]), k == 0))
			"point":
				var node := _prop(kind, _xf(c, Vector2(0, -1), place, float(pr.get("height_m", 0.0))), true)
				nodes.append(node)
				if kind == "ice_rink":
					node.set_meta("rink", Rect2(c - Vector2(15, 7.5), Vector2(30, 15)))
			"around":
				for i in int(pr.count):
					var d := Vector2.from_angle(TAU * i / int(pr.count))
					nodes.append(_prop(kind, _xf(c + d * float(pr.radius_m), -d, place, 3.0 if kind == "string_lights" else 0.0), i == 0, Vector3(6, 0.06, 0.06) if kind == "string_lights" else Vector3.ZERO))
			"line":
				var ax := _long_axis(place)
				var L := float(pr.length_m)
				var n := int(pr.count)
				for i in n:
					var q: Vector2 = c + ax * (-L / 2 + (i + 0.5) * L / n)
					nodes.append(_prop(kind, _xf(q, ax.orthogonal(), place, float(pr.get("up_m", 1.2))), i == 0, Vector3(0.06, 0.06, L / n)))
			"arc":  # the bridge rail arc (Codex liberty_bridge: centre XZ (0, 90), r 91.85, ends at deck_line_a/b)
				var bx := _lm_xf(place)
				var ends := [Vector3(-51.02, 1.13, 13.62), Vector3(51.02, 1.13, 13.62)]
				if w and w.landmarks.has(place):
					for j in 2:
						var dn: Node3D = w.landmarks[place].find_child("deck_line_" + "ab"[j], true, false)
						if dn: ends[j] = w.landmarks[place].global_transform.affine_inverse() * dn.global_position
				var r := float(pr.get("radius_m", 91.85))
				var ctr := Vector2(pr.get("centre", [0, 90])[0], pr.get("centre", [0, 90])[1])
				var half := asin(clampf(absf(ends[1].x - ctr.x) / r, 0.0, 1.0))  # ~0.589 rad
				var n := int(pr.count)
				for i in n:
					var t0 := lerpf(-half, half, float(i) / n)
					var t1 := lerpf(-half, half, float(i + 1) / n)
					var a := Vector3(ctr.x + r * sin(t0), ends[0].y + float(pr.get("up_m", 1.0)), ctr.y - r * cos(t0))
					var b := Vector3(ctr.x + r * sin(t1), a.y, ctr.y - r * cos(t1))
					var wa: Vector3 = bx * a
					var wb: Vector3 = bx * b
					var mid := (wa + wb) / 2.0
					var node := _prop(kind, Transform3D(Basis.looking_at(wb - wa, Vector3.UP), mid), i == 0, Vector3(0.06, 0.06, wa.distance_to(wb)))
					node.position.y -= 0.03
					nodes.append(node)
			"trees", "trees_along":
				var spots: PackedVector2Array = w.tree_spots if w else PackedVector2Array()
				var got := 0
				for q in spots:
					if got >= int(pr.max): break
					if (pr.at == "trees" and q.distance_to(c) < float(pr.radius_m)) or (pr.at == "trees_along" and dist_to_path(path, q) < 14.0):
						var tn := _prop(kind, _xf(q, Vector2(0, -1), "", 2.0), got == 0, Vector3(1.6, 3.0, 1.6))
						nodes.append(tn)
						got += 1
			"lamps":
				var got := 0
				for xf: Transform3D in (w.props.get("lamp_post_main_st", []) if w else []):
					var q := Vector2(xf.origin.x, xf.origin.z)
					if got < int(pr.max) and dist_to_path(path, q) < 14.0:
						nodes.append(_prop(kind, Transform3D(xf.basis, xf.origin + Vector3.UP * 3.4), got == 0))
						got += 1
			"parade":
				for i in int(pr.count):
					var pn := _prop(kind, _xf(path[0], Vector2(0, -1)), i == 0)
					pn.set_meta("parade", [path, i * float(pr.gap_m), float(pr.get("lateral_m", 0.0)) * (1 if i % 2 == 0 else -1)])
					pn.visible = false
					nodes.append(pn)
		for n in nodes:
			n.set_meta("def", pr)

func _lm_xf(place: String) -> Transform3D:  # the landmark glb's world transform (else landmarks.json pose)
	var m := main()
	var w: Node = m.get_node_or_null("World") if m else null
	if w and w.landmarks.has(place):
		return w.landmarks[place].global_transform
	var y: float = m.lm[place].y if m and m.lm.has(place) else 0.0
	return Transform3D(Basis(Vector3.UP, deg_to_rad(-_lm.get(place, [0, 0.0])[1])), Vector3(xz_of(place).x, y, xz_of(place).y))

func _long_axis(place: String) -> Vector2:  # the landmark glb's longer horizontal axis (bridge deck), else its heading
	var m := main()
	var w: Node = m.get_node_or_null("World") if m else null
	if w and w.landmarks.has(place):
		var n: Node3D = w.landmarks[place]
		var box := AABB()
		for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
			var b: AABB = n.global_transform.affine_inverse() * mi.global_transform * mi.get_aabb()
			box = b if box.size == Vector3.ZERO else box.merge(b)
		var ax: Vector3 = n.global_basis.x if box.size.x >= box.size.z else n.global_basis.z
		return Vector2(ax.x, ax.z).normalized()
	return Vector2.RIGHT.rotated(deg_to_rad(_lm.get(place, [0, 0.0])[1]))

func night() -> float:
	return env().night if env() else (1.0 if now_hour() >= 18.0 or now_hour() < 6.5 else 0.0)

func lights_on() -> bool:
	return night() > 0.25

# --- queries for the crowd / traffic / audio implementers ----------------------------------------

func is_road_closed(q: Vector2, margin := 10.0) -> bool:
	return closed.any(func(p): return dist_to_path(p, q) < margin)

func road_closed(q: Vector2) -> bool:  # traffic (crowd implementer) alias
	return is_road_closed(q)

func crowd_at(q: Vector2) -> float:
	var best := 0.0
	for id in active:
		var cr: Dictionary = defs.get(id, {}).get("crowd", {})
		if cr.is_empty(): continue
		var pl: Dictionary = defs[id].place
		var d := dist_to_path(main_st_path(pl.main_st), q) - float(cr.get("width_m", 20)) / 2 if pl.has("main_st") else q.distance_to(xz_of(pl.point, pl.get("offset"))) - float(cr.get("radius_m", 50))
		if d <= 0.0:
			best = maxf(best, float(cr.density))
	var wx := get_node_or_null("/root/Weather")
	return best * (wx.crowd_mult if wx else 1.0)  # rain thins the crowds

func crowd_hints() -> Array:  # [{id, density, path | center + radius, hum}]
	var out := []
	for id in active:
		var cr: Dictionary = defs.get(id, {}).get("crowd", {})
		if cr.is_empty(): continue
		var pl: Dictionary = defs[id].place
		out.append({"id": id, "density": cr.density, "hum": cr.get("hum", ""), "path": main_st_path(pl.main_st) if pl.has("main_st") else null,
			"width_m": cr.get("width_m", 0), "center": xz_of(pl.point, pl.get("offset")) if pl.has("point") else null, "radius_m": cr.get("radius_m", 0)})
	return out

func npc_line(id: String) -> String:
	var l: Array = defs.get(id, {}).get("content", {}).get("npc_lines", [])
	return l.pick_random() if l.size() else ""

# --- per-frame -------------------------------------------------------------------------------------

func _process(dt: float):
	_clock += dt
	_t -= dt
	var m := main()
	var e := env()
	if e and m.me() and e.day != _season_day:  # a new calendar day: season follows the month
		_season_day = e.day
		if e.season != season_for(date().month):
			m.set_season(season_for(date().month))
	if _t <= 0.0:
		_t = 0.25
		var wx := get_node_or_null("/root/Weather")
		if wx: weather = wx.state
		refresh()
	var nt := night()
	for k in ["string_lights", "wreath", "parade_float"]:
		if _mats.has(k):
			_mats[k].emission_energy_multiplier = float(_mats[k].get_meta("base_e", 1.0)) * (0.15 + nt)
	for id in props:
		for n: Node3D in props[id]:
			if not is_instance_valid(n): continue
			var pr: Dictionary = n.get_meta("def", {})
			var on: bool = (not pr.get("night_only", false) or nt > 0.15) and (not pr.has("when") or match_when(pr.when, now_day(), now_hour()))
			if n.has_meta("parade"):
				var pd: Array = n.get_meta("parade")
				var s: float = fposmod(_clock * 1.4, path_len(pd[0]) + 400.0) - pd[1]
				on = on and s >= 0.0 and s <= path_len(pd[0])
				if on:
					var a: Array = path_at(pd[0], s)
					n.transform = _xf(a[0] + a[1].orthogonal() * pd[2], a[1])
			n.visible = on
			if n.get_meta("kind") == "fireworks" and on and _clock >= _fw_t.get(n.get_instance_id(), 0.0):
				_fw_t[n.get_instance_id()] = _clock + randf_range(0.8, 2.2)
				_burst(n.global_position + Vector3(randf_range(-40, 40), randf_range(-15, 25), randf_range(-40, 40)), id)
	if big.visible and _clock > _big_until:
		big.visible = false
	_rider(dt)
	if m and m.get("map") and overlay == null:
		overlay = MapOverlay.new()
		overlay.painter = _paint_map
		m.map.add_child(overlay)

func _burst(at: Vector3, owner := ""):
	fireworks += 1
	var p := GPUParticles3D.new()
	p.name = "burst"
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = 90
	p.lifetime = 2.4
	p.visibility_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 16.0
	pm.initial_velocity_max = 24.0
	pm.gravity = Vector3(0, -4.0, 0)
	pm.damping_min = 3.0
	pm.damping_max = 5.0
	var g := Gradient.new()
	var c := Color.from_hsv(randf(), 0.7, 1.0)
	g.set_color(0, c)
	g.set_color(1, Color(c, 0.0))
	pm.color_ramp = GradientTexture1D.new()
	pm.color_ramp.gradient = g
	p.process_material = pm
	var s := SphereMesh.new()
	s.radius = 0.4
	s.height = 0.8
	s.radial_segments = 6
	s.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.emission_enabled = true
	mat.emission = c
	mat.emission_energy_multiplier = 6.0
	s.material = mat
	p.draw_pass_1 = s
	p.add_to_group("fireworks")
	p.set_meta("event_owner", owner)
	root3d.add_child(p)
	p.global_position = at
	p.emitting = true
	get_tree().create_timer(p.lifetime + 1.0).timeout.connect(p.queue_free)
	var audio := get_node_or_null("/root/Audio")
	if audio:
		audio.play_event("fireworks_burst", at)

# --- activities (local rider; the host pays) -------------------------------------------------------

func _key(id: String, name_: String) -> String:
	return "event:%s:%s:%d" % [id, name_.to_snake_case(), date().year]

func _done(key: String) -> bool:
	var m := main()
	return _sent.has(key) or (m and key in m.save.get("found", []))

func claim(key: String, bucks: int, text: String, id: String):
	_sent[key] = true
	var m := main()
	var audio := get_node_or_null("/root/Audio")
	if audio: audio.play_event("quest_complete")
	if m == null:
		awards.append(key)
		return
	claim_rpc.rpc_id(1, key, bucks, text, id)

# Host: validates and pays through main's economy (per-player save), records shared progress.
@rpc("any_peer", "call_local", "reliable")
func claim_rpc(key: String, bucks: int, text: String, id: String):
	var m := main()
	var who := multiplayer.get_remote_sender_id()
	if m == null or not m.econ.has(who) or key in m.econ[who].found:
		return
	var ok := (key.begins_with("lore:") and bucks == 15) or (id in active and bucks <= 200)
	if not ok:
		return
	m.econ[who].found.append(key)
	var net := get_node_or_null("/root/Net")
	var sk := key.rsplit(":", true, 1)[0]
	shared.get_or_add(sk, []).append(net.names.get(who, "Rider %d" % who) if net else "You")
	var f := FileAccess.open(SHARED, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(shared))
	m._award(who, bucks, "%s +%d Rabbit Bucks" % [text, bucks])

func step(type: String, what: String):  # hook from content.event(): eat_at <restaurant id>
	for id in active:
		for a in defs.get(id, {}).get("content", {}).get("activities", []):
			if a.type == type and a.get("business", "") == what and not _done(_key(id, a.name)):
				claim(_key(id, a.name), int(a.reward_bucks), "%s: %s" % [defs[id].content.get("display_name", id), a.name], id)

func _rider(dt: float):
	var m := main()
	var p: Node3D = m.me() if m else null
	var photo: bool = m != null and m.content != null and m.content.photo_cam != null
	ui.visible = p != null and not photo and (m.menus == null or m.menus.title_ui == null)
	if p == null:
		return
	var here := Vector2(p.global_position.x, p.global_position.z)
	var moved: float = here.distance_to(_last_pos) if _last_pos != null else 0.0
	_last_pos = here
	var photos: int = m.content.photos if m.content else 0
	var snapped := photos > _last_photos
	_last_photos = photos
	var use := Input.is_action_just_pressed("use")
	var line := banner
	var on_rink := false
	for id in active:
		if not defs.has(id): continue
		var e: Dictionary = defs[id]
		var nm: String = e.content.get("display_name", id)
		var at: Dictionary = e.get("attend", {})
		if not at.is_empty() and not _done(_key(id, at.name)) and (not at.has("when") or match_when(at.when, now_day(), now_hour())) and (not at.get("night_only", false) or night() > 0.15):
			var k := _key(id, at.name)
			match at.type:
				"visit":
					if here.distance_to(xz_of(at.place, at.get("offset"))) < float(at.radius_m):
						_progress[k] = _progress.get(k, 0.0) + dt
						line += "\n%s: %s %d%%" % [nm, at.name, 100 * _progress[k] / float(at.secs)]
						if _progress[k] >= float(at.secs): claim(k, int(at.bucks), at.text, id)
				"use_props":
					var near := _nearest_prop(id, at.kind, p.global_position)
					if near and use:
						_used.get_or_add(k, {})[near.get_instance_id()] = true
						m.msg = "%s %d/%d" % [at.name, _used[k].size(), int(at.count)]
						if _used[k].size() >= int(at.count): claim(k, int(at.bucks), at.text, id)
					if _used.get(k, {}).size() or near:
						line += "\n%s: %s %d/%d%s" % [nm, at.name, _used.get(k, {}).size(), int(at.count), "  (F here)" if near else ""]
				"lap":
					var rink := _rink(id)
					if rink and rink.get_meta("rink").grow(1.0).has_point(here):
						on_rink = true
						var r: Vector2 = here - rink.get_meta("rink").get_center()
						var a := atan2(r.y, r.x)
						if p.mode == "skates" and _lap_a != null:
							_progress[k] = _progress.get(k, 0.0) + wrapf(a - _lap_a, -PI, PI)
						_lap_a = a
						line += "\n%s: %s %d%%%s" % [nm, at.name, 100 * absf(_progress.get(k, 0.0)) / TAU, "" if p.mode == "skates" else "  (Tab: rent skates)"]
						if absf(_progress.get(k, 0.0)) >= TAU: claim(k, int(at.bucks), at.text, id)
		for a in e.content.get("activities", []):  # events_content.json activities (quest step types)
			var k := _key(id, a.name)
			if _done(k): continue
			var place = a.get("place")
			var d: float = here.distance_to(xz_of(place)) if place else INF
			match a.type:
				"go_to":
					if d < 40.0: claim(k, int(a.reward_bucks), "%s: %s" % [nm, a.name], id)
				"photo":
					if snapped and d < 60.0: claim(k, int(a.reward_bucks), "%s: %s" % [nm, a.name], id)
				"ride_mode_distance":
					if p.mode == a.mode and (on_rink or _rink(id) == null) and moved < 20.0:
						_progress[k] = _progress.get(k, 0.0) + moved
						if _progress[k] >= float(a.meters): claim(k, int(a.reward_bucks), "%s: %s" % [nm, a.name], id)
	# skate rental on the rink: skates allowed while on the ice
	if on_rink and "skates" not in p.allowed:
		p.allowed.append("skates")
		_rental = true
	elif not on_rink and _rental:
		_rental = false
		if "skates" not in m.save.get("owned", []):
			p.allowed.erase("skates")
			if p.mode == "skates": p.mode = "walk"
	hud.text = line
	hud.visible = line != ""

func _nearest_prop(id: String, kind: String, pos: Vector3) -> Node3D:
	for n: Node3D in props.get(id, []):
		if is_instance_valid(n) and n.get_meta("kind") == kind and Vector2(n.global_position.x - pos.x, n.global_position.z - pos.z).length() < USE_R:
			return n
	return null

func _rink(id: String) -> Node3D:
	for n: Node3D in props.get(id, []):
		if is_instance_valid(n) and n.has_meta("rink"):
			return n
	return null

# Map (M): active event markers, drawn over main's map_screen.
func _paint_map(o: Control):
	var mp: Control = o.get_parent()
	var font := o.get_theme_default_font()
	for id in active:
		var mk: Dictionary = defs.get(id, {}).get("marker", {})
		if mk.is_empty(): continue
		var at: Vector2 = mp.to_map(xz_of(mk.at))
		o.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9), at + Vector2(7, 0), at + Vector2(0, 9), at + Vector2(-7, 0)]), Color("#E8546B"))
		o.draw_string(font, at + Vector2(10, -6), mk.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color("#FFD6DC"))

class MapOverlay extends Control:
	var painter: Callable
	func _ready():
		set_anchors_preset(Control.PRESET_FULL_RECT)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(_dt):
		if is_visible_in_tree():
			queue_redraw()
	func _draw():
		painter.call(self)
