extends Node
# The morning mail: one letter for each real day she plays, from a neighbor she has met, with something small in it. They
# are written in data/content/morning_letters.json. The letter that fits best comes first (the weather, the month, what she
# did lately), none comes twice before all that can come have been here. The story's own letters stay in home/home.gd.
# Saved: save.home.mail[id] {read, n, open, rabbit, spot} beside the others, and save.home.letters_used, oldest first.
const LETTERS := "res://data/content/morning_letters.json"
const FLOWERS = preload("res://home/flowers.gd")
const FIRST := "morning_hattie_beds"
# Where the golden rabbit of the day hides, in the words of a neighbor (explore/secrets.json, daily).
const WHERE := {"falls_lawn": "in Falls Park", "unity_meadow": "in Unity Park", "cleveland": "in Cleveland Park", "hampton": "at Hampton Station",
	"heritage_green": "at Heritage Green", "trailblazer": "up at Trailblazer Park in Travelers Rest", "furman": "out at Furman Lake",
	"rusty": "right next to Rusty the Rabbit", "ballpark": "outside Fluor Field", "main_st": "on Main Street"}
const POSTSCRIPTS := ["P.S. The golden rabbit was seen %s this morning. I marked it on your map. You did not hear it from me.",
	"P.S. If you are out today: golden rabbit, %s. It is on your map now. Go quietly.",
	"P.S. My mail carrier saw the golden rabbit %s this morning, and she never exaggerates. I put a mark on your map.",
	"P.S. Somebody saw the golden rabbit %s today. Your map knows where."]
# Never under these: Dale's comes together with Hattie's, Mateo asks how one finds it, Gus writes no capitals, Nan's is for the cat,
# and Frank's two about the big fish fill the page.
const NO_POSTSCRIPT := ["morning_dale_bed", "morning_mateo_how", "morning_gus_beanbag", "morning_nan_cat", "morning_frank_bartholomew",
	"morning_frank_forty_years"]
const SPECIAL := {"weather": 5, "month": 4, "did": 4, "season": 1}

var home: Node
var _mine := {}                          # letter id -> its entry in the file

func _ready():
	name = "Letters"
	var file = JSON.parse_string(FileAccess.get_file_as_string(LETTERS))
	if not file is Dictionary: return
	for l in file.get("letters", []):
		l.morning = true
		_mine[str(l.id)] = l
		home.letters.append(l)

# --- the mail carrier --------------------------------------------------------------------------------------------------------
# The first letter tells her about the flower beds. It comes with the key.
func welcome():
	if not home.has_key() or _been_here(FIRST): return
	_put(_mine.get(FIRST, {}))
	if home.owned_n("bed") == 0: _put(_mine.get("morning_dale_bed", {}))

func _been_here(id: String) -> bool:
	return home.mail().has(id) or id in _used()

func _used() -> Array:
	var h: Dictionary = home.state()
	if not h.get("letters_used") is Array: h.letters_used = []
	return h.letters_used

func deliver() -> bool:
	if not home.has_key(): return false
	if not _been_here(FIRST):
		welcome()
		return true
	var l := _choose()
	if l.is_empty(): return false
	_put(l)
	return true

func _choose() -> Dictionary:
	var used := _used()
	var ready: Array = _mine.values().filter(_may_come)
	var fresh: Array = ready.filter(func(l): return str(l.id) not in used)
	if fresh.is_empty():   # she has read them all: the oldest again, it is a while ago
		ready.sort_custom(func(a, b): return used.find(str(a.id)) < used.find(str(b.id)))
		return ready[0] if not ready.is_empty() else {}
	var day := Time.get_date_string_from_system()
	var best := {}
	var most := -1.0
	for l in fresh:
		var score := float(absi(hash(str(l.id) + day)) % 100) * .01
		for what in SPECIAL:
			if l.has(what): score += SPECIAL[what]
		if _met(l): score += 3.0
		if used.size() and _mine.get(str(used[-1]), {}).get("from", "") == l.from: score -= 6.0
		if score > most:
			most = score
			best = l
	return best

func _met(l: Dictionary) -> bool:
	var friends := get_tree().get_first_node_in_group("friends")
	return friends != null and friends.pts(str(l.from)) > 0

func _may_come(l: Dictionary) -> bool:
	if not _met(l) and not l.has("hello"): return false
	if l.has("season") and str(home.main.env.season) not in l.season: return false
	if l.has("month"):
		var events := get_node_or_null("/root/Events")
		if events == null or int(events.date().month) not in _whole(l.month): return false
	if l.has("weather"):
		var weather := get_node_or_null("/root/Weather")
		if weather == null or str(weather.state) not in l.weather: return false
	var gift := str(l.get("gift", ""))
	if gift.begins_with("seeds:") and gift.trim_prefix("seeds:") in home.garden.packets(): return false
	if str(l.id) == "morning_frank_professor" and _did("met_professor"): return false   # Frank has heard; he writes "Forty years"
	return not l.has("did") or _did(str(l.did))

static func _whole(numbers: Array) -> Array:
	return numbers.map(func(n): return int(n))

# What she has been up to, as far as the neighbors can see it from the street.
func _did(what: String) -> bool:
	var h: Dictionary = home.state()
	var secrets := get_tree().get_first_node_in_group("secrets")
	var friends := get_tree().get_first_node_in_group("friends")
	var found: Dictionary = secrets.extras() if secrets else {}
	match what:
		"no_bed": return home.owned_n("bed") == 0
		"bloom": return home.garden.beds().any(func(b): return str(b.get("stage", "")) in ["bloom", "cut"])
		"cat": return home.placed_n("cat_bed") > 0
		"piano": return bool(h.get("played", false))
		"cozy": return h.placed.size() >= 12
		"rabbit": return int(found.get("daily_total", 0)) >= 1
		"race": return int(found.get("race_wins", 0)) >= 1
		"postcards": return friends != null and friends.postcard_count() >= 3
		"story": return home.main.content != null and home.main.content.story_complete()
		"no_rod", "met_bartholomew", "met_professor": return get_tree().get_nodes_in_group("fishing").any(func(f): return f.did(what))
	return false

func _put(l: Dictionary):
	if l.is_empty(): return
	var id := str(l.id)
	var last := 0
	for note in home.mail().values(): last = maxi(last, int(note.get("n", 0)))
	var note := {"read": false, "n": last + 1, "knew": _met(l)}
	var secrets := get_tree().get_first_node_in_group("secrets")
	if secrets and not secrets.daily_found() and id not in NO_POSTSCRIPT and (id == FIRST or hash(id + secrets.daily_key()) % 5 < 3):
		note.rabbit = secrets.daily_key()
		note.spot = str(secrets.daily_spot().get("id", ""))
	home.mail()[id] = note
	_used().erase(id)
	_used().append(id)
	home._update_flag()

# --- opening one -----------------------------------------------------------------------------------------------------------------
func mine(id: String) -> bool: return _mine.has(id)

# The present is hers when she opens the letter, not before.
func open(id: String):
	var l: Dictionary = _mine.get(id, {})
	var note: Dictionary = home.mail().get(id, {})
	if l.is_empty() or note.get("open", false): return
	note.open = true
	var gift := str(l.get("gift", ""))
	var h: Dictionary = home.state()
	if gift.begins_with("seeds:"): home.garden.add_packet(gift.trim_prefix("seeds:"))
	elif gift == "rod": get_tree().call_group("fishing", "give_rod")
	elif gift.begins_with("bag:"):
		var friends := get_tree().get_first_node_in_group("friends")
		if friends: friends.add_gift(gift.trim_prefix("bag:"))
	elif home.items.has(gift):
		h.owned[gift] = int(h.owned.get(gift, 0)) + 1
		if gift == "bed": home.make_room("bed")   # his daughter carried it in
	var secrets := get_tree().get_first_node_in_group("secrets")
	if secrets and note.has("rabbit") and str(note.rabbit) == secrets.daily_key() and not secrets.daily_found():
		secrets.reveal("daily:" + str(note.rabbit))

func text(l: Dictionary) -> String:
	var words := str(l.get("text", ""))
	if not l.get("morning", false): return words
	var note: Dictionary = home.mail().get(str(l.id), {})
	words = words.replace("{hello}", "" if note.get("knew", true) else str(l.get("hello", "")) + " ")
	if note.has("rabbit") and WHERE.has(str(note.get("spot", ""))):
		words += "\n\n" + POSTSCRIPTS[absi(hash(str(l.id))) % POSTSCRIPTS.size()] % WHERE[str(note.spot)]
	return words
