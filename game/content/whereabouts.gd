extends Node
## Where the neighbors are, in words for the book of neighbors ("Mornings", "Unity Park"), and the way to one of them on the map.
## The words are read from everybody's own timetable (data/content/npcs.json). A place beyond the playable map is left out:
## nobody should wait where she cannot go. A child of content/friends.gd.
const NEIGHBORS = preload("res://content/neighbor_visits.gd")
const NAMES := {   # a place of the timetable, short enough for a line in the book
	"unity_park": "Unity Park", "unity_park_bridge": "Auro Bridge", "roger_c_peace_center": "Roger C. Peace Center",
	"swamp_rabbit_cafe": "Swamp Rabbit Cafe", "hampton_station": "Hampton Station", "falls_park": "Falls Park", "liberty_bridge": "Liberty Bridge",
	"peace_center": "Peace Center", "main_street": "Main Street", "hyatt_regency": "Hyatt Regency", "hughes_main_library": "Hughes Main Library",
	"cultural_corridor": "Heritage Green", "upcountry_history_museum": "Upcountry History Museum", "sterling_high_statue": "Sterling High statue",
	"fluor_field": "Fluor Field", "sirrine_stadium": "Sirrine Stadium", "springer_street_tunnel": "Springer Street Tunnel",
	"brandon_mill": "Brandon Mill", "american_spinning_mill": "American Spinning Mill", "furman_bell_tower": "Furman Bell Tower",
	"furman_lake": "Furman Lake", "travelers_rest_main_st": "Travelers Rest", "trailblazer_park": "Trailblazer Park",
	"paris_mountain_state_park": "Paris Mountain", "kgmu_downtown_airport": "Downtown Airport",
	"story:mchan_garden": "McHan Street garden"}   # Walt's late afternoons (content/first_hour.gd)
const PARTS := [["Early mornings", 5.0, 9.0], ["Mornings", 9.0, 12.0], ["Afternoons", 12.0, 17.0], ["Evenings", 17.0, 21.0], ["Nights", 21.0, 24.0]]
const LONG := 1.5            # h of a part of the day somebody spends in a place before the book says so
const NOON := [11.0, 14.0]   # a short stay between these is "Around noon"
const BOTH := {"Early mornings+Mornings": "Mornings", "Mornings+Afternoons": "By day", "Afternoons+Evenings": "Afternoons, evenings",
	"By day+Evenings": "All day", "Evenings+Nights": "Evenings", "Afternoons, evenings+Nights": "From noon on", "All day+Nights": "All day"}
const VISIT := "neighbor:"   # the outing on the map (ui/mission_guide.gd) while she rides to somebody
var friends: Node
var _look := 0.0

# [["By day", "Unity Park"], ["Evenings", "Swamp Rabbit Cafe"]]
func days(id: String) -> Array:
	if NEIGHBORS.STOPS.has(id): return [["All day", NEIGHBORS.STOPS[id].place]]
	if id == "trolley_driver": return [["On the road", "Main Street trolley"]]
	if friends.is_driver(id): return [["On the road", "Bike Taxi, downtown"]]
	var noon := ""
	var stays: Array = []   # [place, from, to]
	for s in friends.content.npc(id).get("schedule", []):
		if friends.content.place(s.place) == null: continue
		if s.start_hour >= NOON[0] and s.end_hour <= NOON[1]: noon = title(s.place)
		else: stays.append([title(s.place), float(s.start_hour), float(s.end_hour)])
	var out: Array = []
	for part in PARTS:
		if part[0] == "Afternoons" and noon != "": out.append(["Around noon", noon])
		var hours := {}
		for stay in stays: hours[stay[0]] = hours.get(stay[0], 0.0) + maxf(0.0, minf(stay[2], part[2]) - maxf(stay[1], part[1]))
		var there := ""      # where they are longest
		for k in hours: if hours[k] >= LONG and (there == "" or hours[k] > hours[there]): there = k
		if there == "": continue
		var both: String = BOTH.get("%s+%s" % [out[-1][0], part[0]], "") if not out.is_empty() and out[-1][1] == there else ""
		if both != "": out[-1][0] = both
		else: out.append([part[0], there])
	return out

func title(place: String) -> String:
	if place.begins_with("wander:"): place = friends.content.WANDER.get(place.trim_prefix("wander:"), "main_street")
	return NAMES.get(place, "")

# Where they are at this moment, "" when they are at home.
func now(id: String) -> String:
	if NEIGHBORS.STOPS.has(id): return NEIGHBORS.STOPS[id].place
	if friends.is_driver(id):
		var crowd := get_node_or_null("/root/Crowd")
		var driving: bool = id == "trolley_driver" or crowd != null and crowd.pedicab != null and crowd.pedicab.cabs.any(func(c): return c.id == id)
		return days(id)[0][1] if driving else ""
	return title(friends.small_talk.place_of(id)) if is_instance_valid(friends.content.npcs.get(id)) else ""

# --- on the way to somebody -------------------------------------------------------------------------------------------------
# The ten have a visit of their own (content.guide_visit). Everybody else is an outing: the pin follows them from place to
# place, and the hello ends it.
func _guide() -> Node:
	var life = friends.main().get("lifestyle") if friends.main() else null
	return life.guide if life else null

func heading_for() -> String:
	var g := _guide()
	var id := str(g.outing.get("id", "")) if g else ""
	return id.trim_prefix(VISIT) if id.begins_with(VISIT) else ""

# "" = never mind. False when they are not out, or when somebody else plans the ride (a party).
func ride_to(id: String) -> bool:
	var g := _guide()
	if g == null or not friends.content.guide_visit(""): return false   # also takes back a visit to one of the ten
	if id == "": return true
	var there := now(id)
	var who: Node3D = friends.content.npcs.get(id)
	if there == "" or not is_instance_valid(who): return false
	g.set_outing({"id": VISIT + id, "title": there, "label": ("Visit " + friends.npc_name(id)) if friends.has_met(id) else "Somebody you haven’t met yet",
		"position": who.global_position, "action": "Say hello", "step": 0})
	return true

func met(id: String):   # they talk
	if heading_for() == id: ride_to("")

func _process(dt: float):
	_look -= dt
	if _look > 0.0: return
	_look = 1.0
	var id := heading_for()
	if id == "": return
	var there := now(id)
	var who = friends.content.npcs.get(id)
	var stop: Dictionary = _guide().outing
	if there == "" or not is_instance_valid(who):
		var name_: String = friends.npc_name(id).get_slice(" ", 0) if friends.has_met(id) else "Whoever it was"
		ride_to("")
		friends.main().msg = name_ + " has gone home for the day."
		return
	stop.position = who.global_position
	if stop.title != there:   # the hour has turned, they have moved on: say so
		stop.title = there
		stop.step += 1
