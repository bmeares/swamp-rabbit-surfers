extends RefCounted
## Tonight in Greenville. The card only reads the world. A ride starts when a player picks a row.
const FRAME := {"kind":"frame", "id":"christmas_outing", "name":"Christmas on the Reedy",
	"border":"#76283B", "rule":"#FFC969", "ink":"#FFF6DE"}
const ORNAMENTS := "holidays_on_main/ornaments"
const PREFIX := "tonight/"
const FESTIVALS := {
	"artisphere":"Browse the artist tents by the Peace Center.",
	"jazz_fest":"Listen to a set at the Peace Center.",
	"saturday_market":"Pick out produce on Main Street.",
	"fall_for_greenville":"Taste your way down Main Street.",
	"christmas_parade":"Find a spot on Main Street. Floats start at 6:30 pm.",
	"new_year_fireworks":"Count down to midnight on Liberty Bridge.",
	"drive_game_night":"Catch the crowd at Fluor Field."
}

# The yearly event keys predate the outing. Count any year, including different years in one slot.
# Never use the global event log or an unconfirmed claim as evidence that this rider finished.
static func progress(ev: Node, save: Dictionary) -> Array:
	var done := []
	if save.get("seasonal", {}).get("done", {}).get(ORNAMENTS, false): done.append("ornaments")
	if save.get("christmas", {}).get("santa", false): done.append("santa")
	for id in ["ice_on_main", "holiday_lights"]:
		var prefix: String = ev._key(id, ev.defs[id].attend.name).rsplit(":", true, 1)[0] + ":"
		for key in save.get("found", []):
			if str(key).begins_with(prefix) and str(key).trim_prefix(prefix).is_valid_int():
				done.append(id)
				break
	return done

static func award(seasonal: Node):
	var save: Dictionary = seasonal.st()
	if not save.get("christmas", {}).get("santa", false) or FRAME.id in save.get("journal", {}).get("frames", []): return
	if not save.get("seasonal", {}).get("done", {}).get(ORNAMENTS, false): return
	if progress(seasonal.ev(), save).size() != 4: return
	var ex: Node = seasonal.sec.explore()
	if not ex or not ex.bind() or FRAME.id in ex.journal().frames: return
	ex.journal().frames.append(FRAME.id)
	ex.spots.suggested_frame = FRAME.id
	ex.commit()
	var home: Node = seasonal.main.get_node_or_null("Home")
	if home:
		home._toasts.append(["Christmas outing complete", FRAME.name, "Your new postcard frame is in the camera and Scrapbook."])

static func _stop(id: String, title: String, label: String, at: Vector3, action: String, step := 0) -> Dictionary:
	return {"id":PREFIX + id, "title":title, "label":label, "position":at, "action":action, "step":step}

static func _ornament(seasonal: Node) -> Dictionary:
	if not seasonal or not seasonal.is_active("holidays_on_main"): return {}
	var state: Dictionary = seasonal.state()
	if state.done.get(ORNAMENTS, false): return {}
	var act: Dictionary = seasonal.act_def("holidays_on_main", "ornaments")
	var spots: Array = seasonal._spots_for("holidays_on_main", act)
	var found: Array = state.found.get(ORNAMENTS, [])
	for i in spots.size():
		if i not in found:
			return _stop("ornaments", "Runaway ornaments  ·  %d/%d" % [found.size(), spots.size()],
				"Find the next ornament on Main Street.", spots[i], "Pick up the ornament", found.size())
	return {}

static func _add(rows: Array, stop: Dictionary):
	if stop.is_empty() or not stop.position.is_finite() or rows.size() == 3: return
	for old in rows:
		if old.id == stop.id or old.position.distance_to(stop.position) < 15.0: return
	rows.append(stop)

static func _spot(rows: Array, ex: Node, id: String, title: String, label: String):
	if rows.size() == 3: return
	for s in ex.spots.list:
		if s.id == id:
			var ground: Vector3 = ex.main.ground(Vector2(s.x, s.z), id in ["linky_stone", "falls_lawn"])
			_add(rows, _stop(id, title, label, ground, "Look around"))
			return

static func _event(ev: Node, id: String, title: String, label: String, action: String) -> Dictionary:
	# The map gives some events a nearby landmark. Ride to the actual stage, rink or viewpoint.
	var event: Dictionary = ev.defs[id]
	var place: Dictionary = event.place if event.place.has("point") else event.marker
	var landmark: String = place.get("point", place.get("at"))
	var at: Vector2 = ev.xz_of(landmark, place.get("offset"))
	return _stop(id, title, label, ev.ground(at, landmark), action)

static func suggestions(ex: Node, done: Array) -> Array:
	var main: Node = ex.main
	var ev: Node = main.get_node("/root/Events")
	var seasonal: Node = main.get_tree().get_first_node_in_group("seasonal_events")
	var active: Array = ev.active_now()
	var weather: String = main.get_node("/root/Weather").state
	var rows := []
	if weather in ["rain", "storm", "thunderstorm"]:
		var coffee = main.content.place("coffee_underground")
		if coffee is Vector3:
			_add(rows, _stop("coffee", "Wait out the rain", "Order a warm drink at Coffee Underground.", coffee, "Order a drink"))
		_spot(rows, ex, "wyche_pavilion", "A rainy river postcard", "Frame the Reedy in the arches of Wyche Pavilion.")
	elif weather == "fog":
		_spot(rows, ex, "falls_lawn", "Fog over the falls", "Look up at Liberty Bridge from the lawn below.")
	elif weather == "snow":
		_spot(rows, ex, "linky_stone", "A snowy gingerbread house", "Look past the white fence at Linky Stone Park.")

	for id in active:
		if FESTIVALS.has(id):
			_add(rows, _event(ev, id, ev.defs[id].marker.label, FESTIVALS[id], "Enjoy the festival"))
	if rows.size() < 3 and "santa" not in done:
		_add(rows, _stop("santa", "Ride with Santa", "Join him at Court Square. Take the garland by the river.", ev.christmas.ride_start(), "Ride with Santa"))
	if "holiday_lights" in active and "holiday_lights" not in done and ev.night() > .15:
		_add(rows, _event(ev, "holiday_lights", "Holiday lights", "Spend 10 seconds on the lit Liberty Bridge.", "Enjoy the lights"))
	if "ice_on_main" in active and "ice_on_main" not in done:
		_add(rows, _event(ev, "ice_on_main", "Ice on Main", "Switch to skates on the rink and skate one lap.", "Skate a lap"))
	if rows.size() < 3 and "ornaments" not in done and seasonal and "holidays_on_main" in seasonal.active_now():
		_add(rows, _ornament(seasonal))
	if rows.size() == 3: return rows

	var hour: float = main.env.hour
	if hour >= 5 and hour < 11:
		_spot(rows, ex, "cafe_patio", "Breakfast ride", "Follow the trail to the Swamp Rabbit Cafe patio.")
	elif hour >= 17 or hour < 5:
		_spot(rows, ex, "furman_peninsula", "Reflections at Furman", "Photograph the bell tower from the edge of the lake.")
	else:
		_spot(rows, ex, "leap_of_faith", "A walk above the river", "Find the overlook in Cancer Survivors Park.")
	match main.env.season:
		"spring": _spot(rows, ex, "linky_stone", "A garden walk", "Find the gingerbread house at Linky Stone Park.")
		"summer": _spot(rows, ex, "falls_lawn", "Cool off by the falls", "Rest on the lawn below Liberty Bridge.")
		"fall": _spot(rows, ex, "paris_summit", "Fall colors from above", "Ride up Paris Mountain for a view of the foothills.")
		"winter": _spot(rows, ex, "cafe_patio", "A winter warm-up", "Ride to Swamp Rabbit Cafe for a hot drink.")
	_spot(rows, ex, "wyche_pavilion", "A riverside postcard", "Photograph the old arches of Wyche Pavilion.")
	_spot(rows, ex, "linky_stone", "Through the white fence", "Find the gingerbread house at Linky Stone Park.")
	_spot(rows, ex, "falls_lawn", "Under Liberty Bridge", "Find a quiet patch of grass beside the falls.")
	return rows

# Only follow a route the player actually selected. The ordinary mission guide owns it, so
# choosing another outing or a neighbor immediately takes precedence.
static func follow(seasonal: Node, rider: Node3D):
	var main: Node = seasonal.main
	var guide: Node = main.lifestyle.guide if main.lifestyle else null
	if not guide or not str(guide.outing.get("id", "")).begins_with(PREFIX): return
	var stop: Dictionary = guide.outing
	var id: String = stop.id.trim_prefix(PREFIX)
	var ev: Node = seasonal.ev()
	if id == "ornaments":
		var next := _ornament(seasonal)
		if next != stop: guide.set_outing(next)
		return
	if rider.global_position.distance_to(stop.position) < 5.0 \
			or (ev.defs.has(id) and not ev.is_active(id)) \
			or (id == "holiday_lights" and ev.night() <= .15) \
			or (id == "santa" and not ev.christmas.ride_start().is_finite()):
		guide.set_outing({})
