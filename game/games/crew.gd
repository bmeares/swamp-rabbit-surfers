extends RefCounted
## Who played last time: names and clothes. Kept apart from the story's saves.
const PATH := "user://party_crew.json"
const OLD := "user://party_profiles.json"      # names and clothes from before 2.68
const SETTINGS := "user://settings.json"
const PLAYER := preload("res://player/player.gd")
const NAMES := ["Peach", "Clover", "Biscuit", "Maple", "Pickle", "Waffles", "Juniper", "Pepper", "Mabel", "Otis", "Hazel", "Moss", "Honey", "Bean", "Poppy", "Tater"]

static func _json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path): return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}

static func read() -> Dictionary:
	var d := _json(PATH)
	if d.get("seats") is Array: return d
	var out := {"seats": [], "options": {}}
	var old: Dictionary = _json(OLD).get("profiles", {}) if _json(OLD).get("profiles") is Dictionary else {}
	for i in 12:
		var row = old.get("1" if i == 0 else "local%d" % (i + 1), {})
		if not row is Dictionary: row = {}
		var look = row.get("appearance", {})
		if i == 0 and (not look is Dictionary or look.is_empty()): look = _json(SETTINGS).get("appearance", {})
		out.seats.append({"name": str(row.get("name", "")), "look": look if look is Dictionary and not look.is_empty() else {}, "kart": i % 6})
	return out

static func seat(d: Dictionary, i: int) -> Dictionary:
	var row: Dictionary = d.seats[i] if i < d.seats.size() and d.seats[i] is Dictionary else {}
	var look = row.get("look", {})
	var name := str(row.get("name", "")).strip_edges().left(12)
	return {"name": name if name != "" else NAMES[i % NAMES.size()], "look": PLAYER.normalize(look) if look is Dictionary and not look.is_empty() else chance(i * 131 + 7), "kart": clampi(int(row.get("kart", i % 6)), 0, 5)}

static func write(d: Dictionary): preload("res://save_file.gd").write(PATH, d)

## A whole new look by the dice; the same number always gives the same one.
static func chance(n: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = hash(n)
	var pick := func(a: Array): return a[r.randi() % a.size()]
	var w := PLAYER.wardrobe()
	var b: String = pick.call(["male", "female"])
	return PLAYER.normalize({"build": b, "outfit": pick.call(PLAYER.ids("outfits")), "hair": pick.call(PLAYER.ids("hair")), "face": pick.call(PLAYER.ids("faces", b)), "glasses": pick.call(PLAYER.ids("glasses")) if r.randf() < .3 else "none",
		"skin_tone": r.randi() % w.skin_tones.size(), "hair_colour": r.randi() % w.hair_colours.size()})
