extends RefCounted
# What lives where, and which one bites now: data/content/fish.json weighed by place, hour, season and rain. What she has
# not met yet comes a little more often. The two great ones have their own rules in fishing.gd.
const NEW_ONES := 2.3
const SAME_AGAIN := .12
const FIND_AFTER := 3          # catches between two things that are not alive
const FIND_ODDS := .17
const KNOWN_ODDS := .06        # once she has pulled out everything that lies here

var data: Dictionary
var by := {}                   # id -> entry; "kind" says whether it is a species, a great one or a find

func _init():
	data = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/fish.json"))
	for kind in ["species", "great", "finds"]:
		for f in data[kind]:
			f.kind = kind
			by[f.id] = f

static func band(hour: float) -> String:
	if hour >= 5.0 and hour < 9.0: return "dawn"
	if hour >= 9.0 and hour < 17.0: return "day"
	return "dusk" if hour >= 17.0 and hour < 20.5 else "night"

# now: {place, band, season, rain}
func weight(f: Dictionary, now: Dictionary) -> float:
	var place := "lake" if now.place == "furman" and not f.where.has("furman") else str(now.place)
	var w := float(f.where.get(place, 0.0)) * float(f.get("when", {}).get(now.band, 1.0)) * float(f.get("season", {}).get(now.season, 1.0))
	return w * float(f.get("rain", 1.0)) if now.rain else w

# log: what she has met so far, id -> {n, ...}
func pick(now: Dictionary, log: Dictionary, last: String, since_find: int) -> Dictionary:
	if since_find >= FIND_AFTER and randf() < (FIND_ODDS if data.finds.any(func(f): return not log.has(f.id) and weight(f, now) > 0.0) else KNOWN_ODDS):
		var thing := _draw_one(data.finds, now, log, last, 1000.0)      # the same hat twice only when everything else is found
		if not thing.is_empty(): return thing
	return _draw_one(data.species, now, log, last, NEW_ONES)

func _draw_one(from: Array, now: Dictionary, log: Dictionary, last: String, fresh: float) -> Dictionary:
	var all := 0.0
	var pot := []
	for f in from:
		var w := weight(f, now)
		if w <= 0.0: continue
		if not log.has(f.id): w *= fresh
		if f.id == last: w *= SAME_AGAIN
		all += w
		pot.append([all, f])
	var hit := randf() * all
	for row in pot: if hit <= row[0]: return row[1]
	return {}

# Most are in the middle, few are very small or very large. Half inches.
static func measure(f: Dictionary) -> float:
	if not f.has("inches"): return 0.0
	return snappedf(lerpf(f.inches[0], f.inches[1], (randf() + randf() + randf()) / 3.0), .5)

static func inches(x: float) -> String:
	var whole := int(x)
	var words := "%d" % whole if whole > 0 or x == 0.0 else ""
	if x - whole >= .5: words += "½"
	return words + (" inch" if x <= 1.0 else " inches")
