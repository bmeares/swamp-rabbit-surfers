# Events autoload: the game calendar and Greenville's real events on it (docs/CONTENT.md "data/events").
# Calendar: game day 0 = the 1st of the month of first launch (user://calendar.json); each game day is one
# calendar day (env.day), so the game year is the real 12-month year; season follows the month on each new day.
# data/events/events.json holds the rules, placement and props; data/events/events_content.json the names,
# blurbs, NPC lines and two activities per event (merged by id). Host-authoritative: a client gets the host's
# epoch and active list from Net (forced). Works without Main (tools/check_events.gd): hour/day live here.
# Festival meshes are shared, light scene nodes; authored GLBs override them when available.
extends Node

const CAL := "user://calendar.json"
const SHARED := "user://events_shared.json"
const OVERRIDE := "user://event_override.json"
const MAIN_ST := ["North Main Street", "South Main Street"]
const USE_R := 3.5
const PARTY = preload("res://explore/party_pickup.gd")
const PROMPTS = preload("res://ui/input_prompts.gd")
const FESTIVALS := ["artisphere", "jazz_fest", "fall_for_greenville", "christmas_parade"]  # Audio.music.festival
const LORE := preload("res://events/lore.gd")
const QUIET := preload("res://world/quiet.gd")
const CHRISTMAS := preload("res://events/christmas/christmas.gd")
const FESTIVAL_PROPS := preload("res://events/festival_props.gd")
const ENV := preload("res://world/env.gd")
const CONTENT := preload("res://content/content.gd")
const LIBERTY := preload("res://world/liberty.gd")
const NEAR_CAST_POOL := 48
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
	"food_truck": [Vector3(6, 3, 2.6), Color("#C95B43"), 0.0, "Festival food truck"],
	"art_pedestal": [Vector3(2, 3, 2), Color("#548195"), 0.0, "Art sculpture"],
	"festival_banner": [Vector3(4, 2.4, 0.3), Color("#DBA853"), 0.0, "Festival banner"],
	"trash_can": [Vector3(0.7, 1, 0.7), Color("#536668"), 0.0, "Festival bin"],
	"fireworks": [Vector3(1, 1, 1), Color("#333333"), 0.0, "Fireworks launch"],
	"produce_stall": [Vector3(3, 2.8, 3), Color("#F7F2E8"), 0.0, "Farm stall"],
	"performer": [Vector3(0.6, 1.8, 0.6), Color("#C9B79C"), 0.0, "Street performer"],
}
const PERFORMERS := ["busker", "juggler", "statue", "fiddler"]  # b40 Artisphere street performers (generic, no names)

signal changed(active: Array)       # active event ids moved (crowd, traffic, audio listeners)
signal started(id: String)
signal ended(id: String)

var _default_month := 0
var _default_year := 0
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
var festival_crowds := {}           # id -> one pooled MultiMeshInstance3D
var festival_crowd_xforms := {}      # original transforms for near-cast replacement
var festival_seat_xforms := {}       # Fluor Field terrace transforms for the same cast pool
var festival_cast := {}             # id -> reusable, dressed cast nodes
var festival_cast_indices := {}     # previous MultiMesh indices hidden by cast
var _skaters: MultiMeshInstance3D
var festival_walkers := {}  # path, lane and pace; cheap shader limbs, no skeletons
var strollers: Node3D  # the walkers beside her as dressed neighbors (events/strollers.gd)
var _walk_t := 0.0
var _cast_t := 0.0
const CAST_STEP_US := 2000           # a call of _sync_nearby_cast dresses people for this long, at least one
# Diagnostic-only startup switches for matched scene profiling. They leave the
# calendar active, but can remove its rendered population without editing data.
var ablate_event_population := OS.get_environment("SRS_ABLATE_EVENT_POPULATION") == "1"
var ablate_event_cast := OS.get_environment("SRS_ABLATE_EVENT_CAST") == "1"
var closed := []                    # PackedVector2Array polylines closed to ambient traffic
var shared := {}                    # host: activity key (no year) -> [rider names] (shared event progress)
var awards := []                    # standalone: claimed keys
var fireworks := 0                  # bursts launched
var weather := "clear"              # mirror of Weather.state (game/weather)
var root3d := Node3D.new()
var lore: Node
var christmas: Node                 # presents on her porch, the ride with Santa (events/christmas/)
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
var _rider_id := 0
var _season_day = null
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
	_default_month = epoch.month
	_default_year = epoch.year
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
	christmas = CHRISTMAS.new()
	christmas.ev = self
	add_child(christmas)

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

# A ride may start in its own month. Never rewrite the shared calendar. "day" is the date of its day 0.
func use_calendar(month: int, year := 0, day_of_month := 1):
	epoch.month = month if month >= 1 and month <= 12 else _default_month
	epoch.year = year if year > 0 else _default_year
	epoch.day = maxi(1, day_of_month)
	_season_day = null
	_next_cache = [-1, ""]               # what was known for this day number belongs to the old date
	if christmas: christmas._asked = -1

func _epoch_unix() -> int:
	return Time.get_unix_time_from_datetime_dict({"year": epoch.year, "month": epoch.month, "day": epoch.get("day", 1), "hour": 12, "minute": 0, "second": 0})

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
	if w.has("mothers_weekend"):  # b40: Fri..Sun ending on the n-th Sunday of the month (Artisphere: Mother's Day weekend)
		var mw: Dictionary = w.mothers_weekend
		var wd1m: int = date(d - dt.day + 1).weekday
		var sun: int = 1 + (7 - wd1m) % 7 + 7 * (int(mw.get("n", 2)) - 1)
		if dt.month != int(mw.month) or dt.day < sun - 2 or dt.day > sun: return false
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
	var on: Array = order.filter(func(id): return match_when(defs[id].when, now_day(), now_hour()) and not _excepted(id, now_day()))
	var held := story_held()
	if not held.is_empty():  # FINALE: a story-held festival owns its street; calendar street festivals step aside
		on = order.filter(func(id): return id in held or (id in on and not defs[id].get("road_closed", false)))
	if christmas and christmas.lights() and "holiday_lights" not in on: on.append("holiday_lights")  # Santa's float is out
	return on

# --- b40 FINALE: the story opens a festival ----------------------------------------------------------------------------
# Knox declares Fall for Greenville open after the ribbon-cutting (content/cutscenes.gd _play_tour). The event then runs
# for the rest of that game day (at least STORY_MIN_H game hours) whatever the calendar says. It lives in the story slot
# as "story_festival": {id, until} (until = absolute game hours, day * 24 + hour), so a reload that day keeps it; old
# saves have no key and nothing changes. Free play's own pick (festival_override) still wins in free play.
const STORY_MIN_H := 4.0

func _story_saves() -> Array:
	var m := main()
	if m == null or not ("save" in m) or not (m.save is Dictionary): return []
	var out: Array = [m.save]
	var c = m.get("content")
	if c and c.has_method("st"):
		var s: Dictionary = c.st()
		if not is_same(s, m.save): out.append(s)
	return out

func story_held() -> Array:
	for s in _story_saves():
		var h = s.get("story_festival")
		if h is Dictionary and defs.has(str(h.get("id", ""))) and now_day() * 24.0 + now_hour() < float(h.get("until", 0.0)):
			return [str(h.id)]
	return []

# Starts (or extends) the hold now: until the end of today, and never less than STORY_MIN_H game hours from `from_h`
# (the hour the scene started).
func hold_story_festival(id: String, from_h := -1.0) -> bool:
	if not defs.has(id): return false
	var h := now_hour() if from_h < 0.0 else from_h
	var until := maxf(now_day() * 24.0 + 24.0, now_day() * 24.0 + h + STORY_MIN_H)
	for s in _story_saves():
		s["story_festival"] = {"id": id, "until": until}
	_gy_cache.clear()
	refresh()
	return true

func release_story_festival():
	var any := false
	for s in _story_saves():
		any = s.erase("story_festival") or any
	if any: refresh()

# b40: an event steps aside on a day another one fills its street (the Saturday Market on the Fall for Greenville Saturday).
func _excepted(id: String, d: int) -> bool:
	for other in defs[id].get("except", []):
		if defs.has(other) and day_match(defs[other].when, d): return true
	return false

func day_match(w: Dictionary, d: int) -> bool:  # the date rules only (no hours)
	var wd := w.duplicate()
	wd.erase("hours")
	return match_when(wd, d, 12.0)

# --- what's on (b40: map / journal lines; UX places them) -------------------------------------------------------------
# whats_on_line(): "On now: Fall for Greenville, Main St (until 10 pm)" or "Today: Saturday Market on Main, 8 am to noon",
# "" when nothing runs today. next_line(): "Next: Artisphere, Fri May 8" (the next event day after today), "" if none.
# upcoming(n): [{id, name, day, date_text, hours: [a, b], where, in_days}] sorted by day, today's included.
static func _oclock(h: float) -> String:
	var minutes := roundi(fposmod(h, 24.0) * 60.0) % 1440
	if minutes % 720 == 0: return "noon" if minutes else "midnight"
	return "%d%s %s" % [(minutes / 60 + 11) % 12 + 1, ":%02d" % (minutes % 60) if minutes % 60 else "", "am" if minutes < 720 else "pm"]

func display_name(id: String) -> String:
	return defs.get(id, {}).get("content", {}).get("display_name", id.replace("_", " ").capitalize())

func _where(id: String) -> String:
	var pl: Dictionary = defs.get(id, {}).get("place", {})
	if pl.has("main_st"): return "Main St"
	return defs.get(id, {}).get("marker", {}).get("label", "") if pl.is_empty() else str(pl.get("point", "")).replace("_", " ").capitalize()

func _date_text(d: int) -> String:
	var dt := date(d)
	return "%s %s %d" % [["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][dt.weekday], ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"][dt.month - 1], dt.day]

func whats_on_line() -> String:
	var today := now_day()
	var h := now_hour()
	var later := ""
	for id in story_held():  # FINALE: the festival Knox opened runs to the end of the day
		if id in active: return "On now: %s, %s (all day)" % [display_name(id), _where(id)]
	var ranked: Array = order.filter(func(x): return defs[x].get("road_closed", false)) + order.filter(func(x): return not defs[x].get("road_closed", false))
	for id in ranked:
		if not defs[id].get("calendar", true): continue
		var w: Dictionary = defs[id].when
		if not day_match(w, today) or _excepted(id, today): continue
		var hs: Array = w.get("hours", [0, 24])
		if id in active or match_when(w, today, h):
			return "On now: %s, %s (until %s)" % [display_name(id), _where(id), _oclock(float(hs[1]))]
		if later == "" and h < float(hs[0]):
			later = "Today: %s, %s to %s" % [display_name(id), _oclock(float(hs[0])), _oclock(float(hs[1]))]
	return later

const NEXT_SKIP := ["drive_game_night"]  # near-daily all summer: listed under "On now" / "Today", never as "Next"
var _next_cache := [-1, ""]
func next_line() -> String:
	var today := now_day()
	if _next_cache[0] == today: return _next_cache[1]
	var line := ""
	var up := upcoming(1, 1)
	if not up.is_empty(): line = "Next: %s, %s" % [up[0].name, up[0].date_text]
	_next_cache = [today, line]
	return line

func upcoming(n := 3, from_offset := 0, horizon := 400) -> Array:
	var out := []
	var seen := {}
	var today := now_day()
	for k in range(0, from_offset):  # running spans (Ice on Main, December lights) are not "next" while they are on
		for id in order:
			if day_match(defs[id].when, today + k): seen[id] = true
	for id in NEXT_SKIP: seen[id] = from_offset > 0
	for k in range(from_offset, horizon):
		var d := today + k
		for id in order:
			if seen.get(id, false) or not defs[id].get("calendar", true): continue
			if day_match(defs[id].when, d) and not _excepted(id, d):
				seen[id] = true
				out.append({"id": id, "name": display_name(id), "day": d, "date_text": _date_text(d), "in_days": k,
					"hours": defs[id].when.get("hours", [0, 24]), "where": _where(id)})
				if out.size() >= n: return out
	return out

# --- activation, props ---------------------------------------------------------------------------

func _population_ready() -> bool:
	var m := main()
	# Calendar banners can update on the title/loading screen, but placing
	# geometry there bakes zero/incomplete terrain heights into the batches.
	if m: _city_gone = false
	return not _city_gone if m == null else m.world_ready and m.has_node("World")

var _city_gone := false

## Party Mode is about to begin and the city has been freed (ui/party_door.gd): nothing of a festival stays standing in it.
func put_away():
	_city_gone = true
	for id in props.keys(): _take_down(id)
	_dyn_props.clear()

# Set up before the game's own scene was there: the small launcher opens it a moment after the start. Everything then stands on height 0
# (the people on the Liberty Bridge hung 3 m over its deck), so it is set up once more as soon as there is a world.
var _set_up_blind := false

func _populate_active():
	if ablate_event_population or not _population_ready(): return
	if _set_up_blind and main():
		for id in props.keys(): _take_down(id)
		_dyn_props.clear()
		_set_up_blind = false
	for id in active:
		if not defs.has(id) or props.has(id): continue
		_set_up_blind = main() == null
		_gy_cache.clear()
		_place(id)
		_batch_props(id)
		_place_festival_crowd(id)

func _take_down(id: String):
	for n in props.get(id, []):
		if n.has_meta("rink"): n.hide()  # ground queries must see the hill on a same-frame rebuild
		_fw_t.erase(n.get_instance_id())
		n.queue_free()
	for burst in root3d.get_children():
		if burst.get_meta("event_owner", "") == id:
			burst.queue_free()
	props.erase(id)
	_drop_crowd(id)
	if id == "fall_for_greenville":
		for c in _steam:
			if is_instance_valid(c): c.queue_free()
		_steam.clear()
	juggles = juggles.filter(func(j): return is_instance_valid(j) and not j.is_queued_for_deletion())

func refresh():
	var now := active_now()
	if now == active:
		_populate_active()
		_set_closures()  # b40: a street festival closes its street CLOSE_LEAD_H before it opens (no-op when unchanged)
		return
	for id in active.filter(func(x): return x not in now):
		_take_down(id)
		ended.emit(id)
	var fresh: Array = now.filter(func(x): return x not in active)
	active = now.duplicate()
	_gy_cache.clear()  # FESTPERF: heights can change with the set (Ice on Main's deck)
	_dyn_props.clear()
	_populate_active()
	for id in fresh:
		started.emit(id)
	_set_closures()
	banner = ""
	var ranked: Array = order.filter(func(x): return defs[x].get("road_closed", false)) + order.filter(func(x): return not defs[x].get("road_closed", false))
	for id in ranked:  # b40: a street festival's banner and title card win over the season-long ones (Ice on Main)
		if id in active and defs[id].get("banner"):
			banner = defs[id].banner
			break
	for id in story_held():  # FINALE: Knox opened it today, whatever the calendar says ("This weekend: ..." would not fit)
		if id in active: banner = "Now on: " + display_name(id)
	fresh = ranked.filter(func(x): return x in fresh)
	if fresh.size() and defs.has(fresh[0]) and main() and main().me():
		show_big(defs[fresh[0]].get("banner", ""), defs[fresh[0]].content.get("blurb", ""))
	var au = get_node_or_null("/root/Audio")
	if au and "ballgames" in au:
		au.ballgames = "drive_game_night" in active  # crowd_stadium bed follows the home-game calendar
	var mu = get_node_or_null("/root/Audio/Music")  # audio implementer's generative score
	if mu:
		if "festival" in mu: mu.festival = FESTIVALS.any(func(x): return x in active)
		if "parade" in mu: mu.parade = "christmas_parade" in active  # b37: holiday_parade music + crowd cheer along Main St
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
	if m and place == "liberty_bridge" and m.lm.has(place):  # the walking surface of its deck, which climbs to the west
		var bx := _lm_xf(place)
		var a: float = LIBERTY.where(bx.affine_inverse() * Vector3(xz.x, bx.origin.y, xz.y)).x
		return Vector3(xz.x, bx.origin.y + LIBERTY.deck_y(clampf(a, LIBERTY.EAST, LIBERTY.WEST)), xz.y)
	if m and m.has_node("World"):
		return m.ground(xz)
	return Vector3(xz.x, 0, xz.y)

# Main St between two ends (landmark id or cross street name), as a polyline along the real road graph.
var _path_memo := {}
func main_st_path(ends: Array) -> PackedVector2Array:
	var mk := str(ends)
	if _path_memo.has(mk): return _path_memo[mk]
	var out := _main_st_path(ends)
	if _graph != null and out.size() >= 2: _path_memo[mk] = out
	return out

func _main_st_path(ends: Array) -> PackedVector2Array:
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

# b40 FESTPERF: World.ground_y costs ~30-40 us a call (bridge decks, ribbons, lifts), and the festival walkers (up to
# ~700 every 0.25 s) and the parade's 42 marchers (every frame) asked it again and again for the same closed street.
# Heights of the moving festival population come from a 0.5 m grid cache instead (cleared when the active set changes).
const GY_CELL := 0.5
var _gy_cache := {}
func _gy(xz: Vector2) -> float:
	var k := Vector2i(roundi(xz.x / GY_CELL), roundi(xz.y / GY_CELL))
	var y = _gy_cache.get(k)
	if y == null:
		y = ground(Vector2(k) * GY_CELL).y
		_gy_cache[k] = y
	return y

func _xf_moving(xz: Vector2, dir: Vector2) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, atan2(-dir.x, -dir.y)), Vector3(xz.x, _gy(xz), xz.y))

# Path sampling by binary search over cumulative lengths (path_at walks the whole polyline every call).
static func cum_len(p: PackedVector2Array) -> PackedFloat32Array:
	var c := PackedFloat32Array([0.0])
	for i in p.size() - 1: c.append(c[i] + p[i].distance_to(p[i + 1]))
	return c

static func _path_at_fast(p: PackedVector2Array, s: float, c: PackedFloat32Array) -> Array:
	if p.size() < 2 or c.size() != p.size(): return path_at(p, s)
	var i := clampi(c.bsearch(s, true) - 1, 0, p.size() - 2)
	var d := (p[i + 1] - p[i]).normalized()
	return [p[i] + d * clampf(s - c[i], 0.0, c[i + 1] - c[i]), d]

static var _mats := {}
func _prune_cast_lod(node: Node, still := true):
	# NPC GLBs carry every selectable face/hair/outfit even though _dress has
	# chosen one of each. Remove the hidden variants from this static crowd LOD.
	for child in node.get_children():
		if child is MeshInstance3D and not child.visible:
			child.free()
		elif child is AnimationPlayer:
			if not still: continue
			child.stop()
			child.free()
		else:
			_prune_cast_lod(child, still)

func _light_cast(data: Dictionary, range_end := 120.0, walks := false) -> Node3D:
	# Wardrobe and silhouette match city residents while the 8k-triangle LOD
	# keeps dozens of nearby festival bodies within the event frame budget.
	var body: Node3D = CONTENT.npc_body(data)
	if body.has_meta("lod1"):
		var lite: Node3D = body.get_meta("lod1")
		body.free()
		body = lite
		for mi: MeshInstance3D in body.find_children("*","MeshInstance3D",true,false):
			mi.visibility_range_begin = 0.0
			mi.visibility_range_end = range_end
	_prune_cast_lod(body, not walks)
	return body

# The name on a thing of its own: a cloth over the front of a tent, a board on the stage's header, over the rink's gate, along both
# sides of a float. (It floated over the roof before and turned with her.)
const BOARDS := {"stage": [Vector3(0,5.36,-3.02), Vector2(6.4,.86)], "ice_rink": [Vector3(0,2.75,-7.58), Vector2(5.2,.9)],
	"parade_float": [Vector3(0,1.44,-1.30), Vector2(5.0,.62)]}
func _event_board(on: Node3D, kind: String, words: String):
	var spec: Array = BOARDS.get(kind, [Vector3(0,2.47,-1.665), Vector2(2.86,.42)])
	var room: Vector2 = spec[1]
	for face: float in ([0.0, PI] if kind in ["ice_rink", "parade_float"] else [0.0]):
		var side := Node3D.new()
		side.rotation.y = face + (PI / 2.0 if kind == "parade_float" else 0.0)
		on.add_child(side)
		var at: Vector3 = spec[0]
		if kind == "ice_rink": at.z = 0.0     # one board, lettered on both sides, over the middle of the long wall
		if face == 0.0 or kind == "parade_float":
			_perf_box(side, at, Vector3(room.x, room.y, .05), Color("#F4E6C8"))
			_perf_box(side, at + Vector3(0, 0, .012), Vector3(room.x + .10, room.y + .10, .04), Color("#A8483A") if kind != "ice_rink" else Color("#3E6E86"))
			if kind == "ice_rink":
				for x: float in [-2.4, 2.4]: _perf_box(side, Vector3(x, 1.55, .02), Vector3(.12, 3.1, .12), Color("#547985"))
		if kind == "ice_rink": side.position.z = spec[0].z
		var sign := Label3D.new()
		sign.name = "EventSign"
		sign.text = words
		sign.font = preload("res://ui/ui_fonts.gd").bold()
		sign.font_size = 64
		sign.outline_size = 0
		sign.pixel_size = minf(room.y * .62 / 64.0, room.x * .92 / maxf(1.0, sign.font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, 64).x))
		sign.modulate = Color("#5B2F2A") if kind != "ice_rink" else Color("#244A60")
		sign.double_sided = false
		sign.position = at + Vector3(0, 0, -.045)
		sign.rotation.y = PI
		sign.visibility_range_end = 90.0
		side.add_child(sign)

const BAND_RANGE := {"Basic": 40.0, "Low": 60.0}  # FESTPERF: dressed band members out to this, then the low-poly marcher
static var _brass: StandardMaterial3D
func _prop(kind: String, xf: Transform3D, label: bool, size_override := Vector3.ZERO) -> Node3D:
	var n := Node3D.new()
	n.name = kind
	n.transform = xf
	n.set_meta("kind", kind)
	n.add_to_group("event_prop")
	root3d.add_child(n)
	var authored := false
	for path in ["res://assets/v2/props/events/%s.glb" % kind, "res://assets/v2/props/%s.glb" % kind]:
		if ResourceLoader.exists(path):
			n.add_child(load(path).instantiate())
			authored = true
			break
	var spec: Array = PROPS[kind]
	var size: Vector3 = size_override if size_override != Vector3.ZERO else spec[0]
	# The ballpark has its own banked floodlights. Keep the four pools of
	# night-game light without putting generic towers through the seating.
	var field_light := xf_owner=="drive_game_night" and kind=="stadium_lights"
	if not authored and not field_light:
		var art: Node3D = FESTIVAL_PROPS.build(kind, size)
		if art:
			n.add_child(art)
			n.set_meta("festival_authored", true)
		if kind == "marcher":
			# Parade walkers use the same dressed cast as nearby city residents.
			# The event transform advances them down Main Street each frame.
			# FESTPERF: past the tier's band range the dressed body hands over to the low-poly marcher art (an HLOD:
			# the band still reads down the street on the Deck/Android, at a few hundred triangles a member).
			var band_r: float = BAND_RANGE.get(ENV.load_quality(), 120.0)
			if art:
				for ami: GeometryInstance3D in art.find_children("*", "GeometryInstance3D", true, false):
					ami.visibility_range_begin = band_r
					ami.visibility_range_end = 900.0
					ami.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var band_i: int = props.get(xf_owner,[]).size()
			var band_data := {"id":"parade_band_%d" % band_i,"body_type":"athletic" if band_i%3 == 0 else "average",
				"sex":"female" if band_i%2 == 0 else "male","age_band":"adult","outfit_style":"formal","outfit":"parade_band_uniform"}
			var band_body: Node3D = _light_cast(band_data, band_r)
			band_body.name = "ParadeBandMember"
			n.add_child(band_body)
			var instrument := MeshInstance3D.new()
			instrument.name = "ParadeInstrument"
			var instrument_mesh := CylinderMesh.new()
			instrument_mesh.top_radius = 0.16 if band_i%3 == 0 else 0.08
			instrument_mesh.bottom_radius = 0.08 if band_i%3 == 0 else 0.16
			instrument_mesh.height = 0.6
			instrument_mesh.radial_segments = 10
			instrument.mesh = instrument_mesh
			instrument.position = Vector3(0.32,1.2,-0.36)
			instrument.rotation.x = PI*0.5
			if _brass == null:  # FESTPERF: one shared brass material (was one per marcher)
				_brass = StandardMaterial3D.new()
				_brass.albedo_color = Color("#D6B26A")
				_brass.metallic = 0.6
			instrument.material_override = _brass
			instrument.visibility_range_end = band_r
			instrument.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(instrument)
		if kind == "stage":
			if xf_owner == "jazz_fest":
				var festival_ink := StandardMaterial3D.new()
				festival_ink.albedo_color = Color("#B95F49")
				for x in [-4.65,4.65]:
					var banner_panel := MeshInstance3D.new()
					banner_panel.name = "JazzSideBanner"
					var panel_mesh := BoxMesh.new()
					panel_mesh.size = Vector3(1.05,3.15,0.07)
					banner_panel.mesh = panel_mesh
					banner_panel.position = Vector3(x,3.45,2.88)
					banner_panel.material_override = festival_ink
					n.add_child(banner_panel)
					var panel_words := Label3D.new()
					panel_words.name = "JazzSideLettering"
					panel_words.text = "JAZZ\nLIVE"
					panel_words.font_size = 48
					panel_words.pixel_size = 0.008
					panel_words.modulate = Color("#F3D48A")
					panel_words.position = Vector3(x,3.25,2.78)
					panel_words.rotation.y = PI
					n.add_child(panel_words)
				var backdrop := Label3D.new()
				backdrop.name = "JazzFestBackdrop"
				backdrop.text = "JAZZ FEST\nGREENVILLE"
				backdrop.font_size = 72
				backdrop.pixel_size = 0.009
				backdrop.modulate = Color("#F4D390")
				backdrop.outline_modulate = Color("#193642")
				backdrop.outline_size = 12
				backdrop.position = Vector3(0,3.8,2.95)
				backdrop.rotation.y = PI
				n.add_child(backdrop)
			for i in 3:
				var performer := Node3D.new()
				performer.name = "FestivalPerformer_%d" % i
				performer.position = Vector3([-3.2,0.1,3.1][i],1.1,-0.9)
				performer.rotation.y = 0.0 if xf_owner == "jazz_fest" else PI
				n.add_child(performer)
				performer.add_child(_light_cast({"id":"festival_stage_%s_%d" % [xf_owner,i],"body_type":"average","sex":"female" if i == 1 else "male","age_band":"adult","outfit_style":"formal" if xf_owner == "jazz_fest" else "casual","outfit":"festival_performer_%d" % i}))
				if xf_owner == "jazz_fest" and i != 1:
					var instrument := Node3D.new()
					instrument.name = "Saxophone" if i == 0 else "Guitar"
					instrument.position = Vector3(0.28,1.15,-0.35)
					performer.add_child(instrument)
					var finish := StandardMaterial3D.new()
					finish.albedo_color = Color("#D7A946") if i == 0 else Color("#A55232")
					finish.metallic = 0.55 if i == 0 else 0.08
					if i == 0:
						var sax_tube := MeshInstance3D.new()
						var tube_mesh := CylinderMesh.new()
						tube_mesh.top_radius = 0.045
						tube_mesh.bottom_radius = 0.065
						tube_mesh.height = 0.62
						tube_mesh.radial_segments = 8
						sax_tube.mesh = tube_mesh
						sax_tube.rotation.z = -0.35
						sax_tube.material_override = finish
						instrument.add_child(sax_tube)
						var sax_bell := MeshInstance3D.new()
						var bell_mesh := CylinderMesh.new()
						bell_mesh.top_radius = 0.06
						bell_mesh.bottom_radius = 0.18
						bell_mesh.height = 0.24
						bell_mesh.radial_segments = 10
						sax_bell.mesh = bell_mesh
						sax_bell.position = Vector3(-0.12,-0.34,0)
						sax_bell.rotation.z = -0.35
						sax_bell.material_override = finish
						instrument.add_child(sax_bell)
					else:
						var guitar_body := MeshInstance3D.new()
						var guitar_disc := CylinderMesh.new()
						guitar_disc.top_radius = 0.28
						guitar_disc.bottom_radius = 0.28
						guitar_disc.height = 0.09
						guitar_disc.radial_segments = 12
						guitar_body.mesh = guitar_disc
						guitar_body.rotation.x = PI * 0.5
						guitar_body.position = Vector3(0,-0.12,0)
						guitar_body.material_override = finish
						instrument.add_child(guitar_body)
						var guitar_neck := MeshInstance3D.new()
						var neck_mesh := BoxMesh.new()
						neck_mesh.size = Vector3(0.09,0.68,0.06)
						guitar_neck.mesh = neck_mesh
						guitar_neck.position = Vector3(0.16,0.28,0)
						guitar_neck.rotation.z = -0.35
						guitar_neck.material_override = finish
						instrument.add_child(guitar_neck)
	if kind == "food_truck":
		var truck_sign := Label3D.new()
		truck_sign.name = "FallFoodTruckSign"
		truck_sign.text = "FALL FOR GREENVILLE\nLOCAL FOOD"
		truck_sign.font_size = 56
		truck_sign.pixel_size = 0.005
		truck_sign.modulate = Color("#FFF1D3")
		truck_sign.outline_modulate = Color("#713C33")
		truck_sign.outline_size = 10
		truck_sign.position = Vector3(0.0,3.0,-1.48)
		truck_sign.rotation.y = PI
		n.add_child(truck_sign)
	if kind == "performer":
		_performer(n, props.get(xf_owner, []).filter(func(x): return x.get_meta("kind", "") == "performer").size())
	if label and kind in ["food_tent","booth_tent","stage","ice_rink","parade_float","produce_stall"]:
		var words := {"food_tent":"FALL FOR GREENVILLE", "booth_tent":"ARTISPHERE",
			"stage":"LIVE MUSIC", "ice_rink":"ICE ON MAIN", "parade_float":"POINSETTIA PARADE", "produce_stall":"SATURDAY MARKET"}
		if xf_owner == "saturday_market" and kind == "booth_tent": words.booth_tent = "SATURDAY MARKET"
		_event_board(n, kind, words[kind])
	if kind == "stadium_lights":
		var l := OmniLight3D.new()
		l.name = "lamp"
		l.position.y = size.y
		l.omni_range = 160.0
		l.light_energy = 4.0
		l.light_color = Color(1.0, 0.97, 0.9)
		n.add_child(l)
	props.get_or_add(xf_owner, []).append(n)
	return n

var xf_owner := ""

# b40 Artisphere street performers: a dressed townsperson with a guitar and open case, juggling balls, a silver living
# statue on a box, or a fiddle. Juggled balls turn in _process_body.
static var _perf_mats := {}
func _perf_mat(c: Color, metal := 0.0) -> StandardMaterial3D:
	var k := c.to_html() + str(metal)
	if not _perf_mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = metal
		m.roughness = 0.55 if metal > 0.0 else 0.85
		if c.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_perf_mats[k] = m
	return _perf_mats[k]

func _perf_box(parent: Node3D, at: Vector3, size: Vector3, c: Color, metal := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = at
	mi.material_override = _perf_mat(c, metal)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

var juggles: Array[Node3D] = []
func _performer(n: Node3D, i: int):
	var kind: String = PERFORMERS[i % PERFORMERS.size()]
	var data := {"id": "artisphere_performer_%d" % i, "body_type": ["slim", "average", "athletic", "average"][i % 4],
		"sex": "female" if i % 2 == 1 else "male", "age_band": "adult", "outfit_style": "casual", "outfit": "performer_%s" % kind}
	if kind == "statue": data.merge({"outfit_style": "formal", "outfit_colour": "#B9BEC4", "skin_colour": "#C7CCD1", "hair_colour": "#AEB4BA"}, true)
	var body := _light_cast(data)
	n.add_child(body)
	match kind:
		"busker", "fiddler":
			var case_ := _perf_box(n, Vector3(0.0, 0.06, -0.85), Vector3(0.95, 0.1, 0.38), Color("#2B2422"))
			_perf_box(case_, Vector3(0, 0.04, 0), Vector3(0.85, 0.02, 0.3), Color("#8E2F3A"))
			if kind == "busker":
				_perf_box(n, Vector3(0.05, 1.05, -0.28), Vector3(0.42, 0.5, 0.1), Color("#A55232")).rotation.z = -0.5
				_perf_box(n, Vector3(0.32, 1.28, -0.3), Vector3(0.06, 0.6, 0.05), Color("#5A3A26")).rotation.z = -1.05
			else:
				_perf_box(n, Vector3(0.12, 1.42, -0.15), Vector3(0.14, 0.32, 0.08), Color("#8A4A22")).rotation.x = 0.4
				_perf_box(n, Vector3(-0.15, 1.38, -0.32), Vector3(0.02, 0.02, 0.6), Color("#D9CDB0")).rotation.y = 0.6
		"juggler":
			var pivot := Node3D.new()
			pivot.name = "Juggle"
			pivot.position = Vector3(0, 1.75, -0.4)
			n.add_child(pivot)
			for k in 3:
				var ball := MeshInstance3D.new()
				var sm := SphereMesh.new()
				sm.radius = 0.06
				sm.height = 0.12
				sm.radial_segments = 8
				sm.rings = 4
				ball.mesh = sm
				ball.material_override = _perf_mat([Color("#E0533F"), Color("#F2C14E"), Color("#4C9FCF")][k])
				ball.position = Vector3(cos(TAU * k / 3.0) * 0.3, sin(TAU * k / 3.0) * 0.35, 0)
				pivot.add_child(ball)
			juggles.append(pivot)
		"statue":
			body.position.y = 0.45
			_perf_box(n, Vector3(0, 0.22, 0), Vector3(0.75, 0.45, 0.75), Color("#C8C2B6"))
			for mi: MeshInstance3D in body.find_children("*", "MeshInstance3D", true, false):
				mi.material_overlay = _perf_mat(Color(0.8, 0.82, 0.86, 0.75), 0.6)

# Ice on Main stands on a slope: one flat deck at the mean ground height of the 30 x 15 m footprint (the high edge sinks
# into the lawn), with a plinth down to the lowest ground under it so no edge floats.
func _rink_deck(c: Vector2) -> Dictionary:
	var lo := INF
	var high := -INF
	# The entire sheet has to clear the hill, including the uphill boards.
	for ix in 17:
		for iz in 9:
			var h: float = ground(c + Vector2((ix - 8) * 1.9375, (iz - 4) * 2.0)).y
			if not is_finite(h): continue
			lo = minf(lo, h)
			high = maxf(high, h)
	if not is_finite(high): return {}
	return {"top": high + .10, "low": lo - .35}

func _rink_gate(rink: Node3D, side: float, mat: Material):
	# The boarding platform meets the ice flush and dips into the lawn. Use
	# the same mesh for the running surface and its collision on both slopes.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for col in 6:
		var pts := []
		for corner in [Vector2(0,0), Vector2(1,0), Vector2(1,1), Vector2(0,1)]:
			var pt := Vector3(col - 3.0 + corner.x, 0, side * (8.0 + corner.y * 6.0))
			if corner.y > 0.0:
				var far := rink.to_global(pt)
				pt.y = ground(Vector2(far.x, far.z)).y - far.y - .1
			pts.append(pt)
		for i in ([0,1,2,0,2,3] if side > 0 else [0,2,1,0,3,2]):
			st.add_vertex(pts[i])
	st.generate_normals()
	var ramp := MeshInstance3D.new()
	ramp.mesh = st.commit()
	ramp.material_override = mat
	rink.add_child(ramp)
	ramp.create_trimesh_collision()

func _rink_plinth(rink_node: Node3D, deck: Dictionary):
	var h: float = deck.top - deck.low
	var mi := MeshInstance3D.new()
	mi.name = "RinkPlinth"
	var bm := BoxMesh.new()
	bm.size = Vector3(31.0, h, 16.0)
	mi.mesh = bm
	mi.position.y = -h * 0.5
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#5D7886")
	mat.roughness = 0.95
	mi.material_override = mat
	rink_node.add_child(mi)
	var body := StaticBody3D.new()  # b36 wrap: the rider stands on the deck, not the slope under it
	body.name = "RinkDeckBody"
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = bm.size
	cs.shape = bx
	body.position.y = -h * 0.5
	body.add_child(cs)
	rink_node.add_child(body)
	for side in [-1.0, 1.0]: _rink_gate(rink_node, side, mat)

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
						if pr.get("avoid_market_tents", false) and w and "market_tents" in w and w.market_tents.any(func(t): return is_instance_valid(t) and Vector2(t.global_position.x, t.global_position.z).distance_to(q) < 4.2):
							continue  # the Saturday Market's own counters (world_builder market_tent_*) stand here
						nodes.append(_prop(kind, _xf(q, -s[1].orthogonal() * sg), i % 6 == 0))
			"ends":
				for s in [path_at(path, 0.0), path_at(path, path_len(path))]:
					for k in [-1, 0, 1]:
						nodes.append(_prop(kind, _xf(s[0] + s[1].orthogonal() * 2.8 * k, s[1]), k == 0))
			"point":
				# The Peace Center lawn is south of the terrace; face the Jazz
				# stage toward it so the front rows do not sit under the raised deck.
				var facing := Vector2(0, 1) if id == "jazz_fest" and kind == "stage" else Vector2(0, -1)
				var rink_deck := _rink_deck(c) if kind == "ice_rink" else {}
				var node := _prop(kind, _xf(c, facing, place, float(pr.get("height_m", 0.0))), true)
				if not rink_deck.is_empty():  # a level deck on the sloping Village Green, the low side built up
					node.global_position.y = rink_deck.top
					_rink_plinth(node, rink_deck)
					if w and w.has_method("set_rink_deck"):  # crowd / NPC ground follows the deck too
						w.set_rink_deck(Rect2(c - Vector2(15.5, 8.0), Vector2(31, 16)), rink_deck.top, node)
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
			"handrails":  # of the Liberty Bridge: strands along both, on the outside, so they show from the deck and from the park
				var bx := _lm_xf(place)
				var n := int(pr.count)
				for s: float in [-LIBERTY.RAIL_S - 0.08, LIBERTY.RAIL_S + 0.08]:
					for i in n:
						var a := bx * LIBERTY.at(lerpf(LIBERTY.EAST, LIBERTY.WEST, float(i) / n), s, LIBERTY.RAIL_Y)
						var b := bx * LIBERTY.at(lerpf(LIBERTY.EAST, LIBERTY.WEST, float(i + 1) / n), s, LIBERTY.RAIL_Y)
						nodes.append(_prop(kind, Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) / 2.0), i == 0 and s < 0.0,
							Vector3(0.06, 0.06, snappedf(a.distance_to(b), 0.02))))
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
				var L := path_len(path)
				for i in int(pr.count):
					var pn := _prop(kind, _xf(path[0], Vector2(0, -1)), i == 0)
					var off := -i * float(pr.get("gap_m", 0.0))
					var lat: float = float(pr.get("lateral_m", 0.0)) * (1 if i % 2 == 0 else -1)
					if pr.has("units"):  # b40: the procession spread along the whole route (a unit = a float with its band behind)
						var units := int(pr.units)
						var per: int = maxi(1, int(pr.count) / units)
						off = float(i / per) * L / units - float(pr.get("behind_m", 0.0)) - float((i % per) / 2) * float(pr.get("row_m", 0.0))
					pn.set_meta("parade", [path, off, lat, L, pr.has("units")])
					pn.visible = false
					nodes.append(pn)
		for n in nodes:
			n.set_meta("def", pr)

# b40 perf: the static festival furniture of one event (tents, trucks, banners, bins, barriers, stages, plinths) is drawn
# as one MultiMesh per mesh per 96 m cell instead of one MeshInstance per prop (Fall for Greenville: ~400 props -> a few
# dozen draws). The prop nodes stay (empty Node3Ds) for activities, signs and the cast on stages.
const BATCH_CELL := 96.0
func _batch_props(id: String):
	var groups := {}   # [mesh, cell] -> Array[Transform3D]
	for n: Node3D in props.get(id, []):
		if not is_instance_valid(n) or n.has_meta("parade"): continue
		var pr: Dictionary = n.get_meta("def", {})
		if pr.has("when") or pr.get("night_only", false): continue
		var art: Node3D = n.get_node_or_null("FestivalArt")
		if art == null or art.get_child_count() != 1 or not art.get_child(0) is MeshInstance3D or not art.visible: continue
		var mi: MeshInstance3D = art.get_child(0)
		var cell := Vector2i((Vector2(n.position.x, n.position.z) / BATCH_CELL).floor())
		groups.get_or_add([mi.mesh, cell], []).append(n.transform * art.transform * mi.transform)
		art.free()
	var i := 0
	for key in groups:
		var xfs: Array = groups[key]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = key[0]
		mm.instance_count = xfs.size()
		for j in xfs.size():
			mm.set_instance_transform(j, xfs[j])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "EventBatch_%s_%d" % [id, i]
		mmi.multimesh = mm
		mmi.visibility_range_end = 900.0
		mmi.set_meta("kind", "_batch")
		mmi.set_meta("def", {})
		root3d.add_child(mmi)
		props[id].append(mmi)
		i += 1

func _drop_crowd(id: String):
	if id == "ice_on_main": _skaters = null
	if festival_crowds.has(id):
		festival_crowds[id].queue_free()
		festival_crowds.erase(id)
	festival_crowd_xforms.erase(id)
	festival_walkers.erase(id)
	if strollers: strollers.drop(id)
	festival_seat_xforms.erase(id)
	festival_cast_indices.erase(id)
	if festival_cast.has(id):
		for cast: Node3D in festival_cast[id]: cast.queue_free()
		festival_cast.erase(id)

func _place_festival_crowd(id: String):
	# One low-poly MultiMesh per active event makes the festival feel attended
	# without adding hundreds of animated scene nodes to the city stream.
	var e: Dictionary = defs[id]
	var path := main_st_path(e.place.main_st) if e.place.has("main_st") else PackedVector2Array()
	var count := 0
	var stand: bool = e.get("crowd", {}).get("stand", false) and path.size() > 1
	if stand:  # b40: a parade crowd lines both curbs, up to three deep
		count = clampi(int(path_len(path) / 0.8),60,2000)
	elif path.size() > 1:
		count = clampi(int(path_len(path) / 1.55),36,1200)
	elif e.place.has("point"):
		count = 60 if id == "drive_game_night" else (56 if id == "jazz_fest" else (72 if id == "new_year_fireworks" else 24))
	if ENV.load_quality() == "Basic": count = mini(count, 180)
	elif OS.has_feature("mobile"): count = mini(count, 450)
	if count == 0: return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = FESTIVAL_PROPS.crowd_mesh()
	if path.size() > 1:
		mm.mesh = preload("res://crowd/crowd_lod.gd").person()
		mm.use_custom_data = true
	mm.instance_count = count
	var node := MultiMeshInstance3D.new()
	node.name = "EventCrowd_%s" % id
	# These batches update on render ticks. Physics interpolation would also blend
	# their visibility scale, shader timestamps and wardrobe codes between samples.
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if path.size() > 1:
		node.material_override = ShaderMaterial.new()
		node.material_override.shader = preload("res://crowd/crowd_lod.gdshader")
		node.material_override.set_shader_parameter("glide_limit", 3.2)
	root3d.add_child(node)
	festival_crowds[id] = node
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(id.hash())
	var palette := [Color("#C85B45"),Color("#D6A15E"),Color("#4F7B8E"),Color("#779762"),Color("#E8D6AE"),Color("#8A6B95")]
	var length := path_len(path) if path.size() > 1 else 0.0
	var launch: Vector2 = xz_of(e.props[0].place,e.props[0].offset) if id == "new_year_fireworks" else Vector2.INF
	if id == "new_year_fireworks": _drop_crowd("holiday_lights")  # they are among tonight's crowd on the bridge
	var jazz_stage: Node3D = props.get(id,[]).filter(func(n): return n.get_meta("kind") == "stage").front() if id == "jazz_fest" else null
	var crowd_xforms := []
	var walkers := []
	var route := {"path":path, "length":length, "cum":cum_len(path), "agents":walkers}
	for i in count:
		var q: Vector2
		var facing: Vector2
		var xf: Transform3D
		if e.place.get("point", "") == "liberty_bridge":
			# On its deck, in threes along both rails; the middle stays free, two
			# metres wide, for whoever wants to ride across. In December they look
			# out over the rail, at midnight down the river at the fireworks.
			var group := i / 6
			var along := (group + 0.5 + 0.3 * sin(group * 2.4)) * 6.0 / count
			var side := 1.0 if i % 2 == 0 else -1.0
			var a := lerpf(LIBERTY.EAST,LIBERTY.WEST,lerpf(0.08,0.92,along)) + ((i / 2) % 3 - 1.0 + side * 1.6 + rng.randf_range(-0.2,0.2)) * 0.85 / LIBERTY.RADIUS
			var bridge := _lm_xf("liberty_bridge")
			var at: Vector3 = bridge * LIBERTY.at(a,side*rng.randf_range(1.34,1.48))
			var over: Vector3 = bridge.basis * LIBERTY.out(a) * side
			q = Vector2(at.x,at.z)
			facing = ((launch-q).normalized() if launch.is_finite() else Vector2(over.x,over.z)).rotated(rng.randf_range(-0.3,0.3))
			xf = Transform3D(Basis(Vector3.UP,atan2(-facing.x,-facing.y)),at)
		elif id == "jazz_fest" and jazz_stage:
			# Gather the audience in front of the music stage instead of
			# scattering them in a ring behind the backdrop and buildings.
			var ring := i / 14
			var slot := i % 14
			var angle := lerpf(-0.76,0.76,(float(slot)+0.5)/14.0)+rng.randf_range(-0.035,0.035)
			var radius := 9.5+float(ring)*2.6+rng.randf_range(-0.55,0.55)
			var local := Vector3(sin(angle)*radius,0.0,-cos(angle)*radius)
			var world_at: Vector3 = jazz_stage.global_transform * local
			q = Vector2(world_at.x,world_at.z)
			facing = (Vector2(jazz_stage.global_position.x,jazz_stage.global_position.z)-q).normalized()
			xf = _xf(q,facing)
		elif stand:
			# b40: a parade crowd stands on both curbs, one to three deep behind the real kerb, facing the street
			var sample: Array = path_at(path, (i+0.5) * length / count + rng.randf_range(-.4,.4))
			var side := 1.0 if i % 2 == 0 else -1.0
			var across: Vector2 = sample[1].orthogonal() * side
			q = sample[0] + across * (kerb_hw(sample[0]) + 0.55 + float((i / 2) % 3) * 0.75 + rng.randf_range(-.15,.15))
			facing = -across.rotated(rng.randf_range(-.35,.35))
			xf = _xf(q,facing)
			mm.set_instance_custom_data(i,Color(float(i)*.7,float(i%150),0.0,0.0))
		elif path.size() > 1:
			# Two circuits inside the stalls. Both directions start on their actual lane.
			var lane := 1.65 if i % 4 < 2 else 3.1
			var run := _walk_run(length)
			var half := run + PI * lane
			# Break up the rows without letting a faster walker catch a slower one.
			var phase := (i + rng.randf_range(-.55,1.55)) * half / count + (half if i % 2 else 0.0)
			var agent := {"phase":phase, "lane":lane, "offset":rng.randf_range(-.26,.26), "speed":(0.93 if lane < 2.0 else 1.16), "stamp":_clock}
			walkers.append(agent)
			xf = _walk_pose(route, agent)
			mm.set_instance_custom_data(i,Color(float(i)*.7,float(i%150),_clock,agent.speed))
		elif id == "ice_on_main":
			# Pairs along the two long boards, out of the skaters' lane and clear of the gates.
			var c := xz_of(e.place.point,e.place.get("offset"))
			var side := 1.0 if i % 2 == 0 else -1.0
			var x := (float(i / 4) - 2.5) * 3.9 + (2.4 if i >= 12 else -2.4) + (.65 if i % 4 < 2 else -.65)
			q = c + Vector2(x, side * rng.randf_range(8.8,9.5))
			xf = _xf(q, Vector2(-x * .35, -side * 8.0).normalized())
		else:
			var c := xz_of(e.place.point,e.place.get("offset"))
			var angle := TAU * (i + rng.randf_range(-0.25,0.25)) / count
			var radius := rng.randf_range(13.0,25.0) if id != "drive_game_night" else rng.randf_range(55.0,85.0)
			q = c + Vector2.from_angle(angle) * radius
			facing = (c-q).normalized()
			xf = _xf(q,facing)
		if walkers.is_empty(): xf.basis = xf.basis.scaled(Vector3.ONE * rng.randf_range(0.88,1.12))
		mm.set_instance_transform(i,xf)
		crowd_xforms.append(xf)
		mm.set_instance_color(i,palette[rng.randi_range(0,palette.size()-1)])
	# Animated vertices extrapolate beyond their CPU transforms, and a moving
	# MultiMesh must retain the whole closed-street envelope while distant
	# agents freeze. Explicit bounds prevent the entire batch being culled
	# during camera turns or instance updates.
	if not crowd_xforms.is_empty():
		var bounds := AABB(crowd_xforms[0].origin, Vector3.ZERO)
		for crowd_xf: Transform3D in crowd_xforms:
			bounds = bounds.expand(crowd_xf.origin)
		for route_point: Vector2 in path:
			bounds = bounds.expand(Vector3(route_point.x, _gy(route_point), route_point.y))
		mm.custom_aabb = bounds.grow(8.0)
	festival_crowd_xforms[id] = crowd_xforms
	if not walkers.is_empty(): festival_walkers[id] = route
	festival_cast_indices[id] = []
	if id == "ice_on_main":
		var deck := _rink(id)
		if deck:
			var rink := MultiMesh.new()
			rink.transform_format = MultiMesh.TRANSFORM_3D
			rink.use_colors = true
			rink.use_custom_data = true
			rink.mesh = preload("res://crowd/crowd_lod.gd").person(true)
			rink.instance_count = 14
			rink.custom_aabb = AABB(Vector3(-15,0,-7.5),Vector3(30,2.5,15))
			_skaters = MultiMeshInstance3D.new()
			_skaters.name = "IceOnMainSkaters"
			_skaters.multimesh = rink
			_skaters.material_override = preload("res://crowd/crowd_lod.gd").material(.21,.36,2.6)
			_skaters.material_override.set_shader_parameter("skating",true)
			node.add_child(_skaters)
			_skaters.global_position = deck.global_position
			for i in rink.instance_count:
				rink.set_instance_color(i,palette[i%palette.size()])
			_skate_laps()
	if id == "drive_game_night":
		var seats := MultiMesh.new()
		seats.transform_format = MultiMesh.TRANSFORM_3D
		seats.use_colors = true
		seats.mesh = preload("res://events/live/crowd_seat.res")
		seats.instance_count = 576
		var fans := MultiMeshInstance3D.new()
		fans.name = "FluorFieldFans"
		fans.multimesh = seats
		node.add_child(fans)
		var bx := _lm_xf("fluor_field")
		var seat_xforms := []
		for i in seats.instance_count:
			var row := i / 72
			var col := i % 72
			# The authored terraces curve around home plate at local (0,43):
			# r=24..40 m, angles 68..292 degrees, rising 0.62 m per row.
			var a := deg_to_rad(70.0+float(col)*220.0/71.0)
			var radius := 25.0+row*1.9
			# Seat pans rise from +.36 to +.40 on a .60 m riser.
			# Face home plate in stadium space, accounting for its map yaw.
			var local := Vector3(radius*sin(a),.981+row*.62,43.-radius*cos(a))
			var face:=Vector3(-sin(a),0.,cos(a))
			var seat_xf := Transform3D(bx.basis*Basis.looking_at(face),bx*local)
			seats.set_instance_transform(i,seat_xf)
			seat_xforms.append(seat_xf)
			seats.set_instance_color(i,SEATED_PALETTE[_seat_look(i)])
		festival_seat_xforms[id] = seat_xforms
		# Dimensions follow the painted 19.4 m diamond. The pitcher's
		# rubber, infield clay, cut grass and outfield have different tops.
		var positions := [Vector3(0,.154,23.6),Vector3(0,.006,44.06),Vector3(-10.,.04,7.4),
			Vector3(17.7,.08,24.03),Vector3(8.9,.04,7.1),Vector3(-17.7,.08,24.03),
			Vector3(39.,.0,-22.),Vector3(0.,.0,-53.),Vector3(-39.,.0,-22.),Vector3(-.874,0.,43.)]
		for i in positions.size():
			var player := MeshInstance3D.new()
			player.name = "DriveFieldPlayer_%02d"%i if i<9 else "VisitingBatter"
			player.mesh = load("res://events/live/drive_%d.res"%i)
			var target:=Vector3(0.,0.,43.) if i!=9 else Vector3(.76,0.,42.72)
			var loc:Vector3=positions[i]
			var direction:=Vector3(target.x-loc.x,0.,target.z-loc.z).normalized()
			player.transform = bx*Transform3D(Basis.looking_at(direction),loc)
			player.visibility_range_end=186.
			player.visibility_range_end_margin=10.
			node.add_child(player)

# Main St's half width (centre line to kerb) at q from the world's streetscape, else a downtown default.
func kerb_hw(q: Vector2) -> float:
	var m := main()
	var w: Node = m.get_node_or_null("World") if m else null
	var hw: float = w.main_hw_at(q) if w and w.has_method("main_hw_at") else 0.0
	return hw if hw > 2.0 else 8.5

# Straightaways joined by half circles, parameterized in meters for constant speed.
# The return leg uses the opposite lane. A turn never flips someone in place.
static func _circuit(phase: float, run: float, radius: float) -> Array:
	var half := run + PI * radius
	var s := fposmod(phase, 2.0 * half)
	var sign_ := 1.0 if s < half else -1.0
	if s >= half: s -= half
	var a := maxf(0.0, s - run) / radius
	var point := Vector2(minf(s, run) - run * .5 + radius * sin(a), radius * cos(a))
	return [point * sign_, Vector2(cos(a), -sin(a)) * sign_]

func _skate_laps():
	var rink := _skaters.multimesh
	# The two groups glide at different speeds. Space each group evenly along its own lap.
	for i in rink.instance_count:
		var outer := i % 2 == 0
		var r := 5.35 if outer else 3.45
		var stage := _clock * (3.7 if outer else 2.9) + (32.0 + TAU * r) * (i / 2 + (0.0 if outer else .45)) / 7.0
		var lap := _circuit(stage, 16.0, r)
		var at: Vector2 = lap[0]
		var forward: Vector2 = lap[1]
		var bank := -.09 * smoothstep(7.8, 9.3, absf(at.x)) + .04 * sin(_clock * 2.6 + i * 1.7)
		var pose := Basis(Vector3.UP,atan2(-forward.x,-forward.y)) * Basis(Vector3.FORWARD,bank)
		rink.set_instance_transform(i,Transform3D(pose,Vector3(at.x,.05,at.y)))
		rink.set_instance_custom_data(i,Color(i*1.7,(i*47)%150,_clock,1))
	# Positions are already evaluated every frame. Only the limb animation uses the clock.
	_skaters.material_override.set_shader_parameter("now",_clock)

static func _walk_run(length: float) -> float:
	return maxf(0.0, length - 12.0)

func _walk_pose(route: Dictionary, agent: Dictionary) -> Transform3D:
	var run := _walk_run(route.length)
	var lap := _circuit(agent.phase, run, agent.lane)
	var offset: Vector2 = lap[0]
	# Fade each sideways offset through zero on the hairpins.
	var facing: Vector2 = lap[1]
	offset.y += float(agent.offset) * facing.x
	var s := float(route.length) * .5 + offset.x
	var center: Vector2 = _path_at_fast(route.path, s, route.cum)[0]
	# A central difference eases the lateral offset round polyline corners.
	var a: Vector2 = _path_at_fast(route.path, s - 3.0, route.cum)[0]
	var b: Vector2 = _path_at_fast(route.path, s + 3.0, route.cum)[0]
	var along := (b-a).normalized()
	return _xf_moving(center + along.orthogonal()*offset.y, along*facing.x + along.orthogonal()*facing.y)

const WALK_NEAR := 260.0  # freeze a street when the camera leaves its neighborhood
const WALK_NEAR_TIER := {"Basic": 120.0, "Low": 170.0}  # FESTPERF: Deck/Android freeze the far crowd sooner
const WALK_MID := 70.0   # FESTPERF: beyond this, a walker's path is resampled every 3rd tick (0.75 s; the shader glides it)
var _walk_tick := 0
var _frame_i := 0
var _dyn_props := {}  # FESTPERF: id -> [the props that move (parade, fireworks), the props that come and go with the clock]
var _props_t := 0.0  # until the next look at those that come and go
var _rider_dt := 0.0  # time since her own progress at the events was looked at
const RIDER_EVERY := 0.1
var _lights_at := Vector2(-1.0, -1.0)  # night and number of materials the lights were last set for
func _update_festival_walkers():
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := Vector2(cam.global_position.x, cam.global_position.z) if cam else Vector2.INF
	var near_r: float = WALK_NEAR_TIER.get(ENV.load_quality(), WALK_NEAR)
	_walk_tick += 1
	for id in festival_walkers:
		var route: Dictionary = festival_walkers[id]
		var mm: MultiMesh = festival_crowds[id].multimesh
		var box := mm.custom_aabb
		var street := Rect2(Vector2(box.position.x,box.position.z), Vector2(box.size.x,box.size.z))
		var far := cam != null and not street.grow(near_r).has_point(eye)
		# Stop the whole circuit together. Freezing individuals piles the moving
		# walkers up at the edge of the camera bubble on a long visit.
		if far and route.get("far",false): continue
		var changed: bool = far != route.get("far",false)
		route.far = far
		for i in route.agents.size():
			var a: Dictionary = route.agents[i]
			var o: Vector3 = festival_crowd_xforms[id][i].origin
			if cam and not changed:
				var d2 := eye.distance_squared_to(Vector2(o.x,o.z))
				# A distant straightaway needs only one CPU sample every three
				# seconds. Keep the turn cadence at both ends of the street.
				var stride := 12 if d2 > near_r * near_r else 3
				if d2 > WALK_MID * WALK_MID and (_walk_tick + i) % stride != 0:
					var half := _walk_run(route.length) + PI * float(a.lane)
					var at := fposmod(a.phase,half)
					if stride == 3 or (at > 4.0 and at < half-PI*float(a.lane)-4.0): continue
					if (_walk_tick + i) % 3 != 0: continue
			var elapsed := 0.0 if changed and not far else maxf(0.0, _clock - float(a.stamp))
			a.phase = float(a.phase) + elapsed * float(a.speed)
			a.stamp = _clock
			var xf := _walk_pose(route, a)
			mm.set_instance_transform(i,xf if not a.has("cast") else strollers.hidden(xf))
			mm.set_instance_custom_data(i,Color(float(i)*.7,float(i%150),_clock,0.0 if far else float(a.speed)))
			festival_crowd_xforms[id][i] = xf

# Festival food-tent steam remains; ambient crowd sound beds are disabled.
const BEDS := {}
const STEAM_POOL := 6
var _bed: AudioStreamPlayer3D
var _bed_id := ""
var _steam: Array[CPUParticles3D] = []

func _festival_ambience():
	var camera := get_viewport().get_camera_3d()
	if is_instance_valid(_bed):
		_bed.stop()
		_bed.volume_db = -80.0
	_grill_steam(camera)

func _grill_steam(camera: Camera3D):
	var tents: Array = []
	if camera and "fall_for_greenville" in active and night() < 0.9:
		var eye := camera.global_position
		for n in props.get("fall_for_greenville", []):
			if is_instance_valid(n) and n.get_meta("kind", "") == "food_tent":
				var d := eye.distance_squared_to(n.global_position)
				if d < 70.0 * 70.0: tents.append([d, n])
		tents.sort_custom(func(a, b): return a[0] < b[0])
	if tents.is_empty() and _steam.is_empty(): return
	while _steam.size() < STEAM_POOL and not tents.is_empty():
		var c := CPUParticles3D.new()
		c.name = "GrillSteam"
		c.amount = 10
		c.lifetime = 2.6
		c.local_coords = false
		var q := QuadMesh.new()
		q.size = Vector2(0.55, 0.55)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		var dot := GradientTexture2D.new()
		dot.width = 32
		dot.height = 32
		dot.fill = GradientTexture2D.FILL_RADIAL
		dot.fill_from = Vector2(.5, .5)
		dot.fill_to = Vector2(1.0, .5)
		var dg := Gradient.new()
		dg.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
		dot.gradient = dg
		m.albedo_texture = dot
		q.material = m
		c.mesh = q
		c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		c.emission_box_extents = Vector3(0.8, 0.05, 0.2)
		c.direction = Vector3.UP
		c.spread = 12.0
		c.initial_velocity_min = 0.5
		c.initial_velocity_max = 0.9
		c.gravity = Vector3(0.12, 0.25, 0)
		c.scale_amount_min = 0.7
		c.scale_amount_max = 1.6
		var g := Gradient.new()
		g.colors = PackedColorArray([Color(0.95, 0.93, 0.9, 0.0), Color(0.95, 0.93, 0.9, 0.32), Color(0.9, 0.9, 0.9, 0.0)])
		g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
		c.color_ramp = g
		root3d.add_child(c)
		_steam.append(c)
	for i in _steam.size():
		var c := _steam[i]
		if not is_instance_valid(c): continue
		if i < tents.size():
			var n: Node3D = tents[i][1]
			var at: Vector3 = n.global_transform * Vector3(0, 1.25, -0.95)
			if c.global_position.distance_to(at) > 0.5:
				c.global_position = at
				c.restart()
			c.emitting = true
			c.visible = true
		else:
			c.emitting = false
			c.visible = false

const SEATED_PALETTE:=[Color("df5b39"),Color("5086a3"),Color("fdba38"),Color("81a53c"),Color("fff1cf"),Color("9e6697")]
const SEATED_LOOKS:=[preload("res://events/live/seated_0.res"),preload("res://events/live/seated_1.res"),
		preload("res://events/live/seated_2.res"),preload("res://events/live/seated_3.res"),
		preload("res://events/live/seated_4.res"),preload("res://events/live/seated_5.res")]

static func _seat_look(id:int)->int:
	# Mirror the seating key in company.gdshader, independent of the
	# wearer's position in the nearby character pool.
	return (id+id/7+id/72*3)%6

func _near_cast_cap() -> int:
	return {"Basic":0,"Low":8,"High":24,"Ultra":NEAR_CAST_POOL}.get(ENV.load_quality(),8)

func _sync_nearby_cast():
	var camera := get_viewport().get_camera_3d()
	if camera == null: return
	var eye: Vector3 = camera.global_position
	for id in festival_crowds:
		if festival_walkers.has(id): continue  # the walkers beside her: strollers.gd
		var mm: MultiMesh = festival_crowds[id].multimesh
		var source: Array = festival_crowd_xforms.get(id,[])
		if id == "drive_game_night" and festival_seat_xforms.has(id):
			var fans: MultiMeshInstance3D = festival_crowds[id].get_node_or_null("FluorFieldFans")
			if fans:
				mm = fans.multimesh
				source = festival_seat_xforms[id]
		if source.is_empty(): continue
		var previous: Array = festival_cast_indices.get(id,[])
		var near := []
		for i in source.size():
			var q: Vector3 = source[i].origin
			var d := eye.distance_squared_to(q)
			# Leave a few meters of hysteresis when the nearest two spectators trade places.
			if d > 33.0 * 33.0: continue
			var distance := sqrt(d) - (3.0 if i in previous else 0.0)
			if distance < 30.0: near.append([distance,i])
		near.sort_custom(func(a,b): return a[0] < b[0])
		if not near.is_empty() and festival_cast.get(id, []).size() < _near_cast_cap():
			# One or two people at a time: all 48 in one frame stopped the ride for a tenth of a second on a Steam Deck. The
			# others stay part of the batched crowd until it is their turn, nearest first.
			var cast: Array = festival_cast.get_or_add(id, [])
			var began := Time.get_ticks_usec()
			while cast.size() < _near_cast_cap() and Time.get_ticks_usec() - began < CAST_STEP_US:
				var slot := cast.size()
				var n := Node3D.new()
				n.name = "EventCast_%s_%02d" % [id,slot]
				n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				var data := {"id":"event_cast_%s_%02d" % [id,slot], "body_type":["average","slim","athletic","sturdy"][slot%4],
					"sex":"female" if slot%2 == 0 else "male", "age_band":"adult", "outfit_style":"casual", "outfit":"festival_%s_%d" % [id,slot]}
				if id=="drive_game_night":
					# Keep the close and instanced poses on the same seat.
					var seated:=MeshInstance3D.new()
					seated.mesh=SEATED_LOOKS[0]
					n.add_child(seated)
				else:
					n.add_child(_light_cast(data))
				n.visible = false
				root3d.add_child(n)
				cast.append(n)
			if cast.size() < _near_cast_cap(): _cast_t = 0.05
		# The index belongs to the spectator, independent of the camera's distance
		# ranking. Reassign only vacated slots and never interpolate across the crowd.
		var pool: Array = festival_cast.get(id, [])
		var pending := []
		for k in mini(near.size(), pool.size()): pending.append(near[k][1])
		var selected := []
		var available := []
		for n: Node3D in pool:
			var old := int(n.get_meta("spectator", -1))
			if old in pending:
				selected.append(old)
				pending.erase(old)
				continue
			if old >= 0:
				mm.set_instance_transform(old,source[old])
				n.remove_meta("spectator")
				n.visible = false
			available.append(n)
		for k in pending.size():
			var n: Node3D = available[k]
			var index: int = pending[k]
			if id == "drive_game_night":
				var seat: MeshInstance3D = n.get_child(0)
				seat.mesh = SEATED_LOOKS[_seat_look(index)]
			if n.find_children("*", "MeshInstance3D", true, false).is_empty(): continue
			n.global_transform = source[index]
			n.set_meta("spectator", index)
			n.visible = true
			mm.set_instance_transform(index,Transform3D(Basis.from_scale(Vector3.ONE * .001),source[index].origin))
			selected.append(index)
		festival_cast_indices[id] = selected

func _lm_xf(place: String) -> Transform3D:  # the landmark glb's world transform (else landmarks.json pose)
	var m := main()
	var w: Node = m.get_node_or_null("World") if m else null
	if w and w.falls != null and place in ["falls_park", "liberty_bridge"]:
		return w.falls  # both hang in the park's own frame. Their models load after the set is built: the people on the bridge stood 3 m over it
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

# Street closures (closure API): while a street festival (defs[id].road_closed) is active, its footprint is closed to
# every ambient vehicle: cars (traffic.gd), parked bays (world_builder _parked_*), Greenlink buses and the trolley.
# The footprint is the Main St polyline between place.main_st's ends; without one, Main St from Falls Park up to North St.
# closure_changed fires (after `changed`) whenever the set of closed polylines changes, including back to none.
const CLOSE_MARGIN := 10.0           # m either side of the polyline that counts as the closed street
const CLOSE_DEFAULT := ["falls_park", "North Street"]
signal closure_changed(paths: Array)
var closed_ids := []                 # festival ids that currently close a street
var _closed_box := []                # Rect2 per closed path, grown by CLOSE_MARGIN + a little

# b40: a story scene (the parade on the real Main St) closes a stretch for as long as it runs: hold_closure(key, path)
# adds it, release_closure(key) takes it away. Traffic, parked bays, buses and the trolley follow closure_changed.
var closure_holds := {}              # key -> [festival id for closure_name, PackedVector2Array]

func hold_closure(key: String, path: PackedVector2Array, id := "christmas_parade"):
	closure_holds[key] = [id, path]
	_set_closures()

func release_closure(key: String):
	if closure_holds.erase(key):
		_set_closures()

func _set_closures():
	var paths := []
	var ids := []
	for k in closure_holds:
		if closure_holds[k][1].size() >= 2:
			paths.append(closure_holds[k][1])
			ids.append(closure_holds[k][0] if defs.has(closure_holds[k][0]) else order[0])
	var lead: Array = closing_soon()
	for id in active + lead:
		if defs.has(id) and defs[id].get("road_closed", false) and not id in ids:
			var pl: Dictionary = defs[id].get("place", {})
			var p := main_st_path(pl.main_st if pl.has("main_st") else CLOSE_DEFAULT)
			if p.size() >= 2:
				paths.append(p)
				ids.append(id)
	var same: bool = ids == closed_ids and paths.size() == closed.size()
	if same:
		for i in paths.size():
			if paths[i] != closed[i]:
				same = false
	if same:
		return
	# b40: a closure that starts without the lead (free-play pick, date jump, a story hold) is "instant": traffic drops the
	# cars inside it at once instead of letting them drive out (crowd/traffic.gd _closure_sweep)
	for id in ids:
		if not id in closed_ids and not id in lead:
			_instant_until = Time.get_ticks_msec() + 2500
	closed = paths
	closed_ids = ids
	_closed_box = paths.map(func(p):
		var r := Rect2(p[0], Vector2.ZERO)
		for q in p: r = r.expand(q)
		return r.grow(CLOSE_MARGIN + 30.0))
	closure_changed.emit(closed)

# Main St closes an hour (game time, ~45 real s) before a street festival opens.
# Ambient traffic honors closures immediately, including when a festival is selected manually.
const CLOSE_LEAD_H := 1.0
func closing_soon() -> Array:
	if forced is Array or festival_override != "" or not story_held().is_empty(): return []
	var d := now_day()
	var h := now_hour() + CLOSE_LEAD_H
	if h >= 24.0:
		h -= 24.0
		d += 1
	return order.filter(func(id): return defs[id].get("road_closed", false) and id not in active and match_when(defs[id].when, d, h) and not _excepted(id, d))

var _instant_until := 0
func closure_instant() -> bool:
	return Time.get_ticks_msec() < _instant_until

func closures() -> Array:  # closed polylines (PackedVector2Array of xz), [] when nothing is closed
	return closed

func closure_name(q: Vector2) -> String:  # display name of the festival closing the street at q, else ""
	for i in closed.size():
		if _closed_box[i].has_point(q) and dist_to_path(closed[i], q) < CLOSE_MARGIN:
			return defs[closed_ids[i]].content.get("display_name", closed_ids[i].replace("_", " ").capitalize())
	return ""

func is_road_closed(q: Vector2, margin := CLOSE_MARGIN) -> bool:
	for i in closed.size():
		if _closed_box[i].has_point(q) and dist_to_path(closed[i], q) < margin:
			return true
	return false

# True when the segment a-b (a road piece, a stretch of a bus route) touches a closure.
func segment_closed(a: Vector2, b: Vector2, margin := CLOSE_MARGIN) -> bool:
	return is_road_closed(a, margin) or is_road_closed(b, margin) or is_road_closed((a + b) * 0.5, margin)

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
	var _pt := Time.get_ticks_usec()
	_process_body(dt)
	PerfTelemetry.add(&"events", Time.get_ticks_usec() - _pt)

func _process_body(dt: float):
	_clock += dt
	if is_instance_valid(_skaters):
		var eye := get_viewport().get_camera_3d()
		if eye and eye.global_position.distance_squared_to(_skaters.global_position) < 200.0 * 200.0:
			_skate_laps()
	_walk_t -= dt
	for j in juggles:
		if is_instance_valid(j) and j.is_visible_in_tree(): j.rotation.z = _clock * 5.5
	for id in festival_walkers:
		festival_crowds[id].material_override.set_shader_parameter("now",_clock)
	if QUIET.due(_walk_t):
		# Keep the quarter-second cadence across frame boundaries without a catch-up burst.
		_walk_t = .25 + maxf(_walk_t, -.125)
		_update_festival_walkers()
		if not ablate_event_population and not ablate_event_cast and not festival_walkers.is_empty():
			if strollers == null:
				strollers = preload("res://events/strollers.gd").new()
				strollers.name = "Strollers"
				strollers.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
				strollers.events = self
				root3d.add_child(strollers)
			strollers.look()
	_cast_t -= dt
	if QUIET.due(_cast_t):
		_cast_t = 0.5
		if not ablate_event_population and not ablate_event_cast:
			_sync_nearby_cast()
		_festival_ambience()
	_t -= dt
	var m := main()
	var e := env()
	# The season she saved or picked in Settings stays until the calendar turns into the next one. A save that has never
	# had one gets the calendar's.
	if e and m.me() and e.day != _season_day:
		var turned: bool = not m.save.get("time", {}).has("season") if _season_day == null else season_for(date(_season_day).month) != season_for(date().month)
		_season_day = e.day
		if turned and e.season != season_for(date().month):
			m.set_season(season_for(date().month))
	if QUIET.due(_t):
		_t = 0.25
		var wx := get_node_or_null("/root/Weather")
		if wx: weather = wx.state
		refresh()
	var nt := night()
	if absf(nt - _lights_at.x) > 0.004 or _mats.size() != int(_lights_at.y):
		_lights_at = Vector2(nt, _mats.size())
		for k in ["string_lights", "wreath", "parade_float"]:
			if _mats.has(k):
				_mats[k].emission_energy_multiplier = float(_mats[k].get_meta("base_e", 1.0)) * (0.15 + nt)
	var day := now_day()
	var hour := now_hour()
	var when_memo := []  # [def, on] pairs, compared by identity (one match_when per prop definition per frame)
	var cam3 := get_viewport().get_camera_3d() if is_inside_tree() else null
	_frame_i += 1
	var k := 0
	_props_t -= dt
	var clock_too := QUIET.due(_props_t)  # what the clock switches on and off is looked at four times a second
	for id in props:
		if not _dyn_props.has(id):  # FESTPERF: static furniture never changes visibility; only walk the props that can
			var moving := []
			var timed := []
			for n in props[id]:
				if not is_instance_valid(n): continue
				if n.has_meta("parade") or n.get_meta("kind", "") == "fireworks": moving.append(n)
				elif n.get_meta("def", {}).has("when") or n.get_meta("def", {}).get("night_only", false): timed.append(n)
			_dyn_props[id] = [moving, timed]
			clock_too = true
		for n in (_dyn_props[id][0] + _dyn_props[id][1] if clock_too else _dyn_props[id][0]):
			if not is_instance_valid(n): continue
			var pr: Dictionary = n.get_meta("def", {})
			var on: bool = not pr.get("night_only", false) or nt > 0.15
			if on and pr.has("when"):
				var hit := -1
				for wi in when_memo.size():
					if is_same(when_memo[wi][0], pr): hit = wi
				if hit < 0:
					when_memo.append([pr, match_when(pr.when, day, hour)])
					hit = when_memo.size() - 1
				on = when_memo[hit][1]
			if n.has_meta("parade"):
				var pd: Array = n.get_meta("parade")
				if pd.size() < 6: pd.append(cum_len(pd[0]))  # [path, offset, lateral, length, units, cumulative lengths]
				var cum: PackedFloat32Array = pd[5]
				var plen: float = cum[cum.size() - 1]
				var s: float = fposmod(_clock * 1.4 + float(pd[1]), float(pd[3])) if pd[4] else fposmod(_clock * 1.4, plen + 400.0) + float(pd[1])
				on = on and s >= 0.0 and s <= plen
				k += 1
				# FESTPERF: a float or marcher more than 80 m from the camera moves on every 4th frame (staggered)
				if on and n.visible and cam3 and (_frame_i + k) % 4 != 0 and cam3.global_position.distance_squared_to(n.position) > 6400.0:
					continue
				var a: Array = _path_at_fast(pd[0], s, cum)  # FINALE: was unreachable under the `continue` (the procession never moved)
				n.transform = _xf_moving(a[0] + a[1].orthogonal() * pd[2], a[1])
			n.visible = on
			if n.get_meta("kind") == "fireworks" and on and _clock >= _fw_t.get(n.get_instance_id(), 0.0):
				_fw_t[n.get_instance_id()] = _clock + randf_range(0.8, 2.2)
				_burst(n.global_position + Vector3(randf_range(-40, 40), randf_range(-15, 25), randf_range(-40, 40)), id)
	if clock_too: _props_t = 0.25
	if big.visible and _clock > _big_until:
		big.visible = false
	_rider_dt += dt
	if QUIET.due(RIDER_EVERY - _rider_dt) or Input.is_action_just_pressed(&"use"):
		_rider(_rider_dt)
		_rider_dt = 0.0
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
	p.amount = 180
	p.lifetime = 3.0
	p.visibility_aabb = AABB(Vector3(-100, -100, -100), Vector3(200, 200, 200))
	var pm := ParticleProcessMaterial.new()
	pm.direction = Vector3.UP
	pm.spread = 180.0
	pm.initial_velocity_min = 24.0
	pm.initial_velocity_max = 39.0
	pm.gravity = Vector3(0, -5.0, 0)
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
	s.radius = 0.52
	s.height = 1.04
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
	if bucks <= 0:
		return  # never "claim" for nothing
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

func _presentation_blocked(m: Node) -> bool:
	if not m: return false
	if "save" in m and not m.save.get("quests",{}).is_empty(): return true
	if "world_missions" in m and m.world_missions and is_instance_valid(m.world_missions.batting_game): return true
	if not ("lifestyle" in m) or not m.lifestyle: return false
	var life: Node = m.lifestyle
	# Dedicated concerts/parades and chapter scenes have their own captions.
	# Keep district event cards from covering those controls or story text.
	return (life.director != null and life.director.panel != null) or not life.concert_return.is_empty()

# A lap belongs to one skater. Combining the angles of riders on opposite sides
# of the rink would award a lap while both were standing still.
func _skate(rider: Node3D, rink: Node3D) -> float:
	var here := Vector2(rider.global_position.x, rider.global_position.z)
	if not rink or not rink.get_meta("rink").grow(1.0).has_point(here):
		if rider.has_meta("ice_lap"): rider.remove_meta("ice_lap")
		if rider.has_meta("rented_skates"):
			rider.remove_meta("rented_skates")
			main()._apply_play(rider)
			if rider.mode == "skates" and "skates" not in rider.allowed: rider.mode = "walk"
		return -1.0
	if "skates" not in rider.allowed:
		rider.allowed.append("skates")
		rider.set_meta("rented_skates", true)
	if rider.mode != "skates":
		if rider.has_meta("ice_lap"): rider.remove_meta("ice_lap")
		return 0.0
	var offset: Vector2 = here - rink.get_meta("rink").get_center()
	var angle := offset.angle()
	var lap: Dictionary = rider.get_meta("ice_lap", {})
	lap.total = float(lap.get("total", 0.0)) + wrapf(angle - float(lap.get("angle", angle)), -PI, PI)
	lap.angle = angle
	rider.set_meta("ice_lap", lap)
	return absf(lap.total)

func _rider(dt: float):
	var m := main()
	var p: Node3D = m.me() if m else null
	var photo: bool = m != null and m.content != null and m.content.photo_cam != null
	ui.visible = p != null and not photo and not _presentation_blocked(m) and (m.menus == null or m.menus.title_ui == null)
	if p == null or get_tree().paused: return
	# The Events autoload lives across slot changes. Only the new slot's saved claims carry over.
	if _rider_id != p.get_instance_id():
		_rider_id = p.get_instance_id()
		_sent.clear()
		_progress.clear()
		_used.clear()
		_last_pos = null
		_last_photos = 0
	var here := Vector2(p.global_position.x, p.global_position.z)
	var moved: float = here.distance_to(_last_pos) if _last_pos != null else 0.0
	_last_pos = here
	var photos: int = m.content.photos if m.content else 0
	var snapped := photos > _last_photos
	_last_photos = photos
	var fishing: bool = m.has_node("Fishing") and m.get_node("Fishing").busy(p)     # her button is for the fish, and nothing lies over it
	var use := Input.is_action_just_pressed("use") and not fishing
	var line := banner
	var rink := _rink("ice_on_main")
	var lap := _skate(p, rink)
	var on_rink := lap >= 0.0
	if m.get("coop") and m.coop.active():
		for guest in m.coop.riders(): lap = maxf(lap, _skate(guest, rink))
	for id in active:
		if not defs.has(id): continue
		var e: Dictionary = defs[id]
		var nm: String = e.content.get("display_name", id)
		var at: Dictionary = e.get("attend", {})
		if not at.is_empty() and not _done(_key(id, at.name)) and (not at.has("when") or match_when(at.when, now_day(), now_hour())) and (not at.get("night_only", false) or night() > 0.15):
			var k := _key(id, at.name)
			match at.type:
				"visit":
					var center := xz_of(at.place, at.get("offset"))
					var distance := PARTY.nearest_xz(m, center) if id == "holiday_lights" else here.distance_to(center)
					if distance < float(at.radius_m):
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
					if on_rink:
						var hint := "" if p.mode == "skates" else "  (Hold %s for skates)" % PROMPTS.key("cycle_mode")
						line += "\n%s: %s %d%%%s" % [nm, at.name, 100 * lap / TAU, hint]
					if lap >= TAU: claim(k, int(at.bucks), at.text, id)
		for a in e.content.get("activities", []):  # events_content.json activities (quest step types)
			var k := _key(id, a.name)
			if _done(k): continue
			var place = a.get("place")
			var d: float = here.distance_to(xz_of(place)) if place else INF
			match a.type:
				"go_to":
					# a ballpark is big: the street-door landing for Fluor Field sits ~80 m from its centre
					if d < (110.0 if place == "fluor_field" else 40.0): claim(k, int(a.reward_bucks), "%s: %s" % [nm, a.name], id)
				"photo":
					# The bridge photo and visit share one award. Both require the lights to be on.
					if snapped and d < 60.0 and (id != "holiday_lights" or night() > .15):
						claim(k, int(a.reward_bucks), "%s: %s" % [nm, a.name], id)
				"ride_mode_distance":
					if p.mode == a.mode and (on_rink or _rink(id) == null) and moved < 20.0:
						_progress[k] = _progress.get(k, 0.0) + moved
						if _progress[k] >= float(a.meters): claim(k, int(a.reward_bucks), "%s: %s" % [nm, a.name], id)
	if hud.text != line:
		hud.text = line
		hud.reset_size()     # a label only ever grows by itself: its pill stayed as wide as the longest line it had held
	hud.visible = line != "" and not fishing and (not m.content or m.content.get("seat_kind") in ["",null])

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
		var at: Vector2 = mp.to_map(xz_of(mk.at, mk.get("offset")))
		o.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -9), at + Vector2(7, 0), at + Vector2(0, 9), at + Vector2(-7, 0)]), Color("#E8546B"))
		o.draw_string_outline(font, at + Vector2(11, 5), mk.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color("#FFF1D6"))
		o.draw_string(font, at + Vector2(11, 5), mk.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#A3283F"))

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
