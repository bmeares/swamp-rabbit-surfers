extends RefCounted
# Bike valet by hand: who comes, on what bike, with which ribbon, and what the save remembers. Nothing here needs the
# world, so tools/check_valet.gd can try it all without one.
# There is no clock, no score and no way to lose: a bike stands where she put it until its owner has it back.
const QUEST := "q_mary_parade"      # the old key stays: saves know it
const KEY := "valet_shift"          # the day under way, inside the quest
const RECORD := "bike_valet"        # what stays: {days, ribbon, picture, bow}
const VERSION := 1
const HERS := 6

# Two colors and a pattern each (ribbon.gdshaderinc), so that no two are alike even without the colors.
const RIBBONS := [
	{"ground": "c8402f", "mark": "fff0cf", "pattern": 0},   # red with cream stripes
	{"ground": "3f7fa8", "mark": "fff0cf", "pattern": 1},   # blue with cream dots
	{"ground": "f4bb3e", "mark": "d9682c", "pattern": 2},   # honey and orange checks
	{"ground": "4f8b3d", "mark": "fff0cf", "pattern": 3},   # green with a cream zigzag
	{"ground": "7a4f92", "mark": "ffd15c", "pattern": 4},   # plum with gold stars
	{"ground": "f7ead0", "mark": "2c4a78", "pattern": 5},   # cream with navy lines
	{"ground": "ea7280", "mark": "fff4e4", "pattern": 6},   # coral with hearts: hers
]

# Their bikes. carries: pieces from art/, ribbon_at: where half a ribbon shows best. brings: by season, "" = always.
const CAST := {
	"june_okafor": {"bike": {"paint": "6fc2a8", "front": "cups"}, "brings": {"": "flowers"}},
	"grace_holloway": {"bike": {"paint": "31517d", "carries": ["book_crate"], "ribbon_at": Vector3(0, 1.0, .80)}, "brings": {"": "books"}, "job": "wet"},
	"elena_rivera": {"bike": {"paint": "c8402f", "front": "daisies", "carries": ["child_seat"], "ribbon_at": Vector3(0, 1.08, .81)},
		"with": "ivy_rivera", "brings": {"": "rabbit_balloon"}},
	"mateo_rivera": {"bike": {"paint": "f2b53a", "size": .68, "carries": ["trail_flag"]}, "brings": {"": "kite"}, "small": true},
	"benji_tran": {"bike": {"paint": "3b434b", "carries": ["courier_box"], "ribbon_at": Vector3(0, .99, .83)}, "brings": {"": "cocoa"}, "job": "soft"},
	"nan_whitaker": {"bike": {"paint": "a184b8", "front": "daisies"}, "dog": "shiba",
		"brings": {"": "bread", "summer": "peaches", "fall": "pumpkin", "winter": "wreath", "spring": "flowers"}},
	"walt_pruitt": {"bike": {"paint": "efe0bd", "front": "cups"}, "brings": {"": "bread"}},
	"hollis_kemp": {"bike": {"paint": "6b7f4a"}, "brings": {}},
	"sofia_marsh": {"bike": {"paint": "e27d5f", "carries": ["book_crate"], "ribbon_at": Vector3(0, 1.0, .80)}, "brings": {"": "sketch"}},
	"odessa_pike": {"bike": {"paint": "b0622f", "front": "daisies"}, "brings": {"": "flowers"}},
	"ray_mabry": {"bike": {"paint": "4c9ad1"}, "brings": {"": "ice_cream"}},
	"mira_castellanos": {"bike": {"paint": "2f7f86", "electric": true}, "brings": {"": "cocoa"}},
	"hattie_sims": {"bike": {"paint": "8fae52", "front": "daisies"}, "brings": {"": "fern"}},
	"marcus_bell": {"bike": {"paint": "d8d3c4", "carries": ["courier_box"], "ribbon_at": Vector3(0, .99, .83)}, "brings": {}, "dog_later": "husky"},
}
# One line per arrival; people who come together stand in one list.
const STORY_COME := [["june_okafor"], ["grace_holloway"], ["elena_rivera", "mateo_rivera"], ["benji_tran"], ["nan_whitaker"]]
const STORY_BACK := [["benji_tran"], ["june_okafor"], ["elena_rivera", "mateo_rivera"], ["grace_holloway"], ["nan_whitaker"]]
const STORY_RIBBON := {"june_okafor": 1, "grace_holloway": 4, "elena_rivera": 0, "mateo_rivera": 2, "benji_tran": 3, "nan_whitaker": 5}
const OTHERS := ["walt_pruitt", "hollis_kemp", "sofia_marsh", "odessa_pike", "ray_mabry", "mira_castellanos", "hattie_sims", "marcus_bell"]
const OPEN_BIKES := 5
const SLOTS := 8                     # wheel stands, built by world/meeting_places.gd

static func dye(node: GeometryInstance3D, which: int):
	var r: Dictionary = RIBBONS[clampi(which, 0, RIBBONS.size() - 1)]
	node.set_instance_shader_parameter("ground", Color(r.ground))
	node.set_instance_shader_parameter("mark", Color(r.mark))
	node.set_instance_shader_parameter("pattern", int(r.pattern))

# --- a day at the stand ---------------------------------------------------------------------------------------
# {v, story, rows: [{id, ribbon, at, slot, job}], own: slot, come: [[id]], back: [[id]], picture}
#   at: "away" not here yet, "parked" in stand `slot`, "home" has it back. own: where her own bike stands, -1 = not yet.
static func story_day() -> Dictionary:
	return _day(true, STORY_COME, STORY_BACK, STORY_RIBBON, {})

# Another Saturday: mostly people who were not here in the story, a regular or two, in a new order with new ribbons.
static func open_day(number: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 29601 + number * 7919
	var pool: Array = _shuffled(OTHERS, rng).slice(0, 3)
	var regulars: Array = _shuffled(["june_okafor", "grace_holloway", "benji_tran", "nan_whitaker"], rng)
	pool += regulars.slice(0, OPEN_BIKES - pool.size())
	pool = _shuffled(pool, rng)
	var come: Array = []
	var pair := rng.randi_range(1, 3)      # two of them arrive one behind the other
	for i in pool.size():
		if i == pair and not come.is_empty(): come[-1].append(pool[i])
		else: come.append([pool[i]])
	var back: Array = _shuffled(pool, rng)
	if back[0] == pool[-1]: back.push_back(back.pop_front())      # nobody leaves and is back at once
	var ribbons := {}
	var rolls: Array = _shuffled([0, 1, 2, 3, 4, 5], rng)
	for i in pool.size(): ribbons[pool[i]] = rolls[i]
	var jobs := {}
	# one small job on any day, also when neither Grace nor Benji is around
	if pool.all(func(id): return not CAST[id].has("job")): jobs[pool[rng.randi_range(1, pool.size() - 1)]] = "soft" if rng.randf() < .5 else "wet"
	return _day(false, come, back.map(func(id): return [id]), ribbons, jobs)

static func _day(story: bool, come: Array, back: Array, ribbons: Dictionary, jobs: Dictionary) -> Dictionary:
	var rows: Array = []
	for wave in come:
		for id in wave: rows.append({"id": id, "ribbon": int(ribbons[id]), "at": "away", "slot": -1, "job": str(jobs.get(id, CAST[id].get("job", "")))})
	return {"v": VERSION, "story": story, "rows": rows, "come": come.duplicate(true), "back": back.duplicate(true), "own": -1, "picture": ""}

static func _shuffled(from: Array, rng: RandomNumberGenerator) -> Array:
	var out := from.duplicate()
	for i in range(out.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var keep = out[i]
		out[i] = out[k]
		out[k] = keep
	return out

static func row(day: Dictionary, id: String) -> Dictionary:
	for r in day.rows: if r.id == id: return r
	return {}

static func taken(day: Dictionary) -> Array:
	var out: Array = []
	if int(day.own) >= 0: out.append(int(day.own))
	for r in day.rows: if r.at == "parked": out.append(int(r.slot))
	return out

static func all_in(day: Dictionary) -> bool:
	return day.rows.all(func(r): return r.at != "away")

static func all_home(day: Dictionary) -> bool:
	return day.rows.all(func(r): return r.at == "home")

static func count(day: Dictionary, at: String) -> int:
	return day.rows.filter(func(r): return r.at == at).size()

# A day out of a save: anything that does not fit starts the day again, nothing else is lost with it.
static func restore(raw) -> Dictionary:
	if not raw is Dictionary or int(raw.get("v", 0)) != VERSION or not raw.get("rows") is Array or raw.rows.is_empty(): return {}
	var seen: Array = []
	for r in raw.rows:
		if not r is Dictionary or not CAST.has(r.get("id", "")): return {}
		r.ribbon = clampi(int(r.get("ribbon", 0)), 0, RIBBONS.size() - 1)
		r.slot = int(r.get("slot", -1))
		if r.get("at", "") not in ["away", "parked", "home"]: r.at = "away"
		if r.at == "parked" and (r.slot < 0 or r.slot >= SLOTS or r.slot in seen): r.at = "away"
		if r.at == "parked": seen.append(r.slot)
		r.job = str(r.get("job", "")) if r.at == "away" else ""
	raw.own = int(raw.get("own", -1))
	if raw.own in seen or raw.own >= SLOTS: raw.own = -1
	for key in ["come", "back"]:
		if not raw.get(key) is Array: return {}
	raw.story = bool(raw.get("story", true))
	raw.picture = str(raw.get("picture", ""))
	return raw

# --- when the stand is open ------------------------------------------------------------------------------------
# Saturdays, and every day of the big street festivals (events.gd). `date` as Events.date().
static func open_today(date: Dictionary, festival: bool) -> bool:
	return festival or int(date.get("weekday", -1)) == 6

static func brings(id: String, season: String) -> String:
	var b: Dictionary = CAST[id].get("brings", {})
	return str(b.get(season, b.get("", "")))
