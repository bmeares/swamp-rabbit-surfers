extends RefCounted
# What the neighbors say, and what each of them remembers of her. This file only picks words; content/friends.gd shows
# them in a talk, content/hellos.gd over their heads when she passes, crowd/pedicab.gd on a Bike Taxi ride.
#
# data/content/neighbor_lines.json: "people" -> npc id -> list name -> lines. A line is a text, or {t: text, and any of
#   at    places (schedule places of npcs.json, wander:<area> as content.gd WANDER maps it) where it is true; "any" = it
#         names a place and is true anywhere. tools/check_neighbor_lines.gd insists on it for a line that names a place
#   when  morning / midday / afternoon / evening / night        lvl  hearts it takes
#   if    conditions that must all hold (holds() below), "!" in front turns one around
#   re    replies: [[what she can say, the answer, "usual=tea" (optional: remembered, and asked for by if)]]}
# "@line:2", "@greet:0", "@node:about", "@done:q_x" (what they greet her with once that chapter is done), "@love",
# "@pickup:1" stand for a sentence that person already has in friends.json,
# npcs.json, dialogue.json or rides.json. The ten real people have nothing else in their lists: nobody puts new words in
# their mouths.
#
# A list says when its lines come up (opener() takes the first list that has something true and new):
#   first (they never met), again (a second hello on one day), thanks, holiday, did, wear, ride, snow, rain, event,
#   evening, night, season, about (somebody else), heart (friends.json lines, one more with every heart), day.
#   thanks itself is "gift" {gift id: line} and "gift_any" ("{that}" becomes "that honey").
#   love = what they say at once to a loved gift; pass = short hellos in passing; bye = called after her; hint = who a grey
#   shape in the book of neighbors might be; and for the
#   drivers pickup, passing {landmark id: line}, dropoff, and curb = when she comes back to them after getting out.
# Memory, in save.friends[id]: said (keys of lines they have said, the latest last), last (the last thing they opened with),
# cat (the list it came from), got (a gift they have not thanked her for yet), and whatever a reply asks to remember.
# A save from before this has none of it: they simply start with something new.

const DATA := "res://data/content/neighbor_lines.json"
const ORDER := ["thanks", "holiday", "did", "wear", "ride", "snow", "rain", "event", "evening", "night", "season", "about", "heart", "day"]
const ONCE := ["first", "did", "wear", "ride", "thanks"]   # true once: never said again when they run out of new things
const WET := ["rain", "storm", "thunderstorm"]
const BIKES := ["bike", "ebike", "cargo_bike", "bmx"]
const NEAR := 32.0                                          # m: near enough to talk about somebody standing there
const LATELY := 14                                          # a driver says this many other things before a place gets its sentence again
var friends: Node            # content/friends.gd
var people: Dictionary = {}
var words: Dictionary = {}   # gift id -> "that honey", "those wildflowers"
var _sheets := {}            # npc id -> list name -> [line], built the first time somebody opens their mouth
var _talk := {}              # the talk that has just begun: {id, kind, ride}
var _passed := {}            # npc id -> keys of the hellos in passing they used lately (this outing only)

func _init(owner_: Node):
	friends = owner_
	var d = JSON.parse_string(FileAccess.get_file_as_string(DATA)) if FileAccess.file_exists(DATA) else {}
	if d is Dictionary:
		people = d.get("people", {})
		words = d.get("that", {})

func has(id: String) -> bool:
	return people.has(id)

func begin(id: String, kind: String, ride := ""):
	_talk = {"id": id, "kind": kind, "ride": ride}

func end():
	_talk = {}

static func key(text: String) -> String:   # short, and it survives a new order of the lines
	return "%08x" % (text.hash() & 0xffffffff)

# --- the lines of one person -------------------------------------------------------------------------------------------
func sheet(id: String) -> Dictionary:
	if _sheets.has(id): return _sheets[id]
	var row: Dictionary = people.get(id, {})
	var out := {}
	for cat in row:
		var made: Array = []
		if row[cat] is Dictionary:       # gift, love, about, ride: one line, or a few, per key
			for k in row[cat]:
				for l in (row[cat][k] if row[cat][k] is Array else [row[cat][k]]): made.append(_line(id, cat, l, str(k)))
		else:
			for l in row[cat]: made.append(_line(id, cat, l))
		out[cat] = made.filter(func(l): return l.t != "")
	var hearts: Array = []
	var own: Array = friends.npc_row(id).get("lines", [])
	var tags: Dictionary = row.get("line_tags", {})
	for i in own.size():
		var l := _line(id, "heart", tags.get(str(i), {}))
		l.t = str(own[i])
		l.key = key(l.t)
		l.lvl = maxi(i + 1, int(l.get("lvl", 0)))
		hearts.append(l)
	out.heart = hearts
	_sheets[id] = out
	return out

func _line(id: String, cat: String, from, about := "") -> Dictionary:
	var l: Dictionary = from.duplicate() if from is Dictionary else {"t": str(from)}
	l.t = resolve(id, str(l.get("t", "")))
	l.key = key(l.t)
	l.cat = cat
	if about != "": l.of = about
	return l

func resolve(id: String, text: String) -> String:
	if not text.begins_with("@"): return text
	var kind := text.get_slice(":", 0).trim_prefix("@")
	var which := text.get_slice(":", 1)
	var c: Node = friends.content
	var list: Array = []
	match kind:
		"line": list = friends.npc_row(id).get("lines", [])
		"greet": list = c.npc(id).get("greetings", []) if c else []
		"love": return str(friends.npc_row(id).get("love_line", ""))
		"pickup", "dropoff", "boarding", "alighting": list = _ride_lines(id, kind)
		"node": return str(c.data.dialogue.get(c.npc(id).get("dialogue_id", id), {}).get("nodes", {}).get(which, {}).get("text", "")) if c else ""
		"done":
			var tree: Dictionary = c.data.dialogue.get(c.npc(id).get("dialogue_id", id), {}) if c else {}
			for other in tree.get("nodes", {}).get(tree.get("start", "start"), {}).get("text_if", []):
				if other.get("condition", "") == "completed:" + which: return str(other.text)
			return ""
	return str(list[int(which)]) if int(which) < list.size() else ""

func _ride_lines(id: String, kind: String) -> Array:   # what the drivers have always said (rides.json)
	var crowd: Node = friends.get_tree().root.get_node_or_null("Crowd") if friends.is_inside_tree() else null
	if crowd == null: return []
	if crowd.rides.get("trolley", {}).get("npc", "") == id: return crowd.rides.trolley.get(kind, [])
	for d in crowd.rides.get("pedicab", {}).get("drivers", []):
		if d.npc == id: return d.get(kind, [])
	return []

# --- is it true here and now? --------------------------------------------------------------------------------------------
func place_of(id: String) -> String:
	var c: Node = friends.content
	if c == null: return ""
	var n: Dictionary = c.npc(id)
	if n.is_empty(): return ""
	var at := str(c.slot(n))
	return str(c.WANDER.get(at.trim_prefix("wander:"), "main_street")) if at.begins_with("wander:") else at

func fits(id: String, l: Dictionary) -> bool:
	if l.has("lvl") and friends.level(id) < int(l.lvl): return false
	if l.has("at"):
		var at: Array = l.at if l.at is Array else [l.at]
		if "any" not in at and place_of(id) not in at: return false
	if l.has("when"):
		var when: Array = l.when if l.when is Array else [l.when]
		if not when.is_empty() and not when.any(_part_of_day): return false
	if l.has("if"):
		for condition in (l["if"] if l["if"] is Array else [l["if"]]):
			if not holds(id, str(condition)): return false
	return true

func _part_of_day(part: String) -> bool:
	var h: float = friends.main().hour
	match part:
		"morning": return h >= 5.0 and h < 11.0
		"midday": return h >= 11.0 and h < 14.0
		"afternoon": return h >= 12.0 and h < 17.5
		"evening": return h >= 17.5 and h < 22.0
		"night": return h >= 21.0 or h < 5.0
	return false

# usual=tea · on:bike / wheels / foot · dog · raced · race (Mateo could run now) · species:cardinal · park:Unity Park · photo · snap · owns:skates ·
# knows:june_okafor(:3) · near:june_okafor · asked:history · gifts:3 · flag:x · done:q_x · free · season:winter · month:12 ·
# date:12-24..12-26 (12-20..01-06 runs over New Year) · weekday:6 · event:x · weather:fog · dark (the sun is down)
func holds(id: String, condition: String) -> bool:
	if condition.begins_with("!"): return not holds(id, condition.substr(1))
	var s: Dictionary = friends.st()
	if "=" in condition: return str(friends.rec(id).get(condition.get_slice("=", 0), "")) == condition.get_slice("=", 1)
	var kind := condition.get_slice(":", 0)
	var v := condition.substr(kind.length() + 1)
	match kind:
		"on":
			var ride := _ride()
			return ride == "walk" if v == "foot" else (ride in BIKES if v == "bike" else ride not in ["walk", "jetpack", "plane", ""])
		"dog": return _has_dog(id)
		"raced": return int(s.get("mateo", {}).get("races", 0)) > 0   # content/mateo_race.gd
		"race": return friends.mateo_race.ready()
		"species": return _journal(s).get("species", {}).has(v)
		"park": return "park:" + v in s.get("found", [])
		"photo": return not (s.get("photo_req", {}).get("delivered", []) as Array).is_empty()
		"snap": return not (_journal(s).get("postcards", []) as Array).is_empty()
		"owns": return v in s.get("owned", [])
		"knows": return friends.has_met(v.get_slice(":", 0)) and friends.level(v.get_slice(":", 0)) >= int(v.get_slice(":", 1) if ":" in v else 0)
		"near": return _near(id, v)
		"asked": return v in friends.rec(id).get("asked", [])
		"gifts": return int(friends.rec(id).get("gifts", 0)) >= int(v)
		"flag": return v in s.get("flags", [])
		"done": return v in s.get("done", []) or v in s.get("story_completed", [])
		"free": return friends.main().free_play()
		"season": return str(friends.main().env.season) == v
		"weather": return weather() == v
		"dark": return friends.main().env.sun_elevation() < -2.0   # what env.gd band() calls night
	var tree: SceneTree = friends.get_tree() if friends.is_inside_tree() else null
	var ev: Node = tree.root.get_node_or_null("Events") if tree else null
	if ev == null: return false
	match kind:
		"event": return ev.is_active(v)
		"month": return int(ev.date().month) == int(v)
		"weekday": return int(ev.date().weekday) == int(v)
		"date":
			var d: Dictionary = ev.date()
			var today := "%02d-%02d" % [int(d.month), int(d.day)]
			var from := v.get_slice("..", 0)
			var to := v.get_slice("..", 1)
			return (today >= from and today <= to) if from <= to else (today >= from or today <= to)
	return false

static func _journal(s: Dictionary) -> Dictionary:
	return s.journal if s.get("journal") is Dictionary else {}

func weather() -> String:
	var w: Node = friends.get_tree().root.get_node_or_null("Weather") if friends.is_inside_tree() else null
	return str(w.state) if w else "clear"

func _ride() -> String:   # what she came on: a talk begins with her stepping off it
	if not _talk.is_empty(): return str(_talk.ride)
	if friends.content.riding != null or friends.driven(): return ""   # somebody else does the riding
	var p: Node3D = friends.main().me() if friends.main() else null
	return str(p.mode) if p else ""

func _has_dog(id: String) -> bool:   # world/wildlife.gd gives some of them a dog on a leash
	var w = friends.main().get("wildlife") if friends.main() else null
	return is_instance_valid(w) and w.dogs.has(id) and is_instance_valid(w.dogs[id].node) and w.dogs[id].node.visible

func _near(id: String, other: String) -> bool:
	var npcs: Dictionary = friends.content.npcs
	return is_instance_valid(npcs.get(id)) and is_instance_valid(npcs.get(other)) and npcs[other].visible \
		and npcs[id].global_position.distance_to(npcs[other].global_position) < NEAR

# The list's own rule, on top of what a line asks for.
func _list_open(id: String, cat: String) -> bool:
	match cat:
		"rain": return weather() in WET
		"snow": return weather() == "snow"
		"evening": return _part_of_day("evening")
		"night": return _part_of_day("night")
		"wear": return new_clothes()
	return true

func _fits_list(id: String, cat: String, l: Dictionary) -> bool:
	match cat:
		"about":     # somebody she has met, or can see from here
			if not friends.has_met(str(l.of)) and not _near(id, str(l.of)): return false
		"ride":
			if str(l.of) != str(_talk.get("ride", "")): return false
	return fits(id, l)

# --- memory ---------------------------------------------------------------------------------------------------------------
func said(id: String) -> Array:
	var r: Dictionary = friends.rec(id)
	if not r.get("said") is Array:
		r.said = []
		var own: Array = friends.npc_row(id).get("lines", [])
		for i in mini(int(r.get("heard", 0)), own.size()): r.said.append(key(str(own[i])))   # an older save: told under "Catch up"
	return r.said

func say(id: String, l: Dictionary):
	var log_ := said(id)
	log_.erase(l.key)
	log_.append(l.key)

# What she wears, in one word. The first neighbor who has something to say about a change says it, and then it is old news.
func _look() -> String:
	var a = friends.st().get("appearance", {})
	if not a is Dictionary: return ""
	var gear: Array = a.get("gear", {}).values() if a.get("gear") is Dictionary else []
	gear.sort()
	return "%s/%s/%s" % [a.get("outfit", ""), a.get("helmet_colour", ""), ",".join(PackedStringArray(gear.map(func(g): return str(g))))]

func new_clothes() -> bool:
	var s: Dictionary = friends.st()
	if not s.has("look_seen"): s.look_seen = _look()    # a first look, or an older save: nothing new about it
	return str(s.look_seen) != _look()

# --- the first sentence of a talk ------------------------------------------------------------------------------------------
# {t, key, cat, re?}. usual: what this person would say otherwise ("" = nothing), used the first time and when all else is said.
func opener(id: String, usual := "") -> Dictionary:
	var kind: String = str(_talk.get("kind", "day")) if _talk.get("id", "") == id else "day"
	new_clothes()   # so that the first look is noted even by those who never comment on it
	var l := {}
	if kind == "first":
		l = _new_in(id, "first")
		if l.is_empty() and usual != "": l = {"t": usual, "key": key(usual), "cat": "first"}
	elif kind == "again":
		l = _new_in(id, "did")   # what the two of them have just finished comes before a second hello
		if l.is_empty(): l = _again(id)
	if l.is_empty(): l = _something_new(id)
	if l.is_empty(): l = _something_old(id, usual)
	_told(id, l)
	return l

# They have said it: the next first sentence is another one, a present has had its thanks, and new clothes are old news.
func _told(id: String, l: Dictionary) -> String:
	if l.is_empty(): return ""
	var r: Dictionary = friends.rec(id)
	r.last = l.key
	r.cat = l.cat
	say(id, l)
	match l.cat:
		"thanks": r.erase("got")
		"wear": friends.st().look_seen = _look()
	return l.t

# Who a grey shape in the book of neighbors might be.
func hint(id: String) -> String:
	var l: Array = sheet(id).get("hint", [])
	return "" if l.is_empty() else str(l[0].t)

# What they opened with the last time, for the book of neighbors ("" when nobody knows any more).
func last_words(id: String) -> String:
	var last := str(friends.rec(id).get("last", ""))
	var lists := sheet(id) if last != "" else {}
	for cat in lists:
		for l in lists[cat]:
			if l.key == last and "{" not in l.t: return l.t
	return ""

# A second hello on one day. Two or three short ones that go round, each once a day; a fourth hello gets something else.
func _again(id: String) -> Dictionary:
	var r: Dictionary = friends.rec(id)
	if int(r.get("again_day", -1)) != friends.today():
		r.again_day = friends.today()
		r.again = []
	var l := _oldest(id, ["again"], r.again)
	if not l.is_empty(): r.again.append(l.key)
	return l

func _something_new(id: String) -> Dictionary:
	var before := str(friends.rec(id).get("cat", ""))
	for second_look in [false, true]:   # not two days about the weather while there is anything else to say
		for cat in ORDER:
			if not second_look and cat == before and cat not in ["thanks", "holiday", "day"]: continue
			var l := _new_in(id, cat)
			if not l.is_empty(): return l
	return {}

# Everything has been said: the true sentence that is longest ago, never the last one.
func _something_old(id: String, usual: String) -> Dictionary:
	var l := _oldest(id, (ORDER + ["again"]).filter(func(cat): return cat not in ONCE))
	if usual == "" or key(usual) == str(friends.rec(id).get("last", "")): return l
	var told := said(id)
	return l if not l.is_empty() and told.find(l.key) <= told.find(key(usual)) else {"t": usual, "key": key(usual), "cat": "day"}

# The first line of a list that is true now and has not been said yet.
func _new_in(id: String, cat: String) -> Dictionary:
	if not _list_open(id, cat): return {}
	var told := said(id)
	var lines := _thanks(id) if cat == "thanks" else sheet(id).get(cat, []) as Array
	if cat == "about":   # whoever stands near comes first
		var near := lines.filter(func(l): return _near(id, str(l.of)))
		lines = near + lines.filter(func(l): return l not in near)
	for l in lines:
		if l.key not in told and _fits_list(id, cat, l): return l
	return {}

# Of these lists the line they said longest ago (or never), not their last first sentence and none of `except`.
func _oldest(id: String, cats: Array, except := []) -> Dictionary:
	var told := said(id)
	var last := str(friends.rec(id).get("last", ""))
	var best := {}
	var age := INF
	for cat in cats:
		if not _list_open(id, cat): continue
		for l in sheet(id).get(cat, []):
			var i := told.find(l.key)
			if i < age and l.key != last and l.key not in except and _fits_list(id, cat, l):
				best = l
				age = i
	return best

# Yesterday's gift: about exactly that thing, else what this person says about any present.
func _gift_fallback(id: String, gift: String) -> String:
	if gift in ["wildflowers", "yard_flowers"] and "flowers" in friends.npc_row(id).get("loves", []):
		return "flowers"
	return ""

func _thanks(id: String) -> Array:
	var r: Dictionary = friends.rec(id)
	var got := str(r.get("got", ""))
	if got == "" or int(r.get("gift_day", -1)) == friends.today(): return []
	var gift_lines: Array = sheet(id).get("gift", [])
	var lines: Array = gift_lines.filter(func(l): return l.of == got)
	if lines.is_empty():
		var alt := _gift_fallback(id, got)
		if alt != "": lines = gift_lines.filter(func(l): return l.of == alt)
	if lines.is_empty(): lines = sheet(id).get("gift_any", [])
	var that := str(words.get(got, "that present"))
	return lines.map(func(l):
		var c: Dictionary = l.duplicate()
		c.t = str(l.t).replace("{that}", that).replace("{That}", that.substr(0, 1).to_upper() + that.substr(1))
		c.key = key(c.t)
		c.cat = "thanks"
		return c)

# --- "How have you been?" ---------------------------------------------------------------------------------------------------
# One more thing they have not told her yet: first what a new heart opened, then what they say about others, then anything.
func one_more(id: String) -> Dictionary:
	for cat in ["heart", "about", "day", "season", "evening", "night"]:
		var l := _new_in(id, cat)
		if not l.is_empty(): return l
	return {}

# --- gifts, hellos in passing, goodbyes, the Bike Taxi -------------------------------------------------------------------------
# What they say at once to a loved gift, about exactly that gift; "" when nothing fits (the general thanks stands alone then).
# "any" = a sentence of theirs that fits every gift they love: it takes turns with the other one.
func _pick_love(id: String, keys: Array, told: Array) -> Dictionary:
	var best := {}
	for l in sheet(id).get("love", []):
		if l.of in keys and (best.is_empty() or told.find(l.key) < told.find(best.key)): best = l
	return best

func love_line(id: String, gift: String) -> String:
	var told := said(id)
	var best := _pick_love(id, [gift, "any"], told)
	if best.is_empty():
		var alt := _gift_fallback(id, gift)
		if alt != "": best = _pick_love(id, [alt], told)
	if best.is_empty(): return ""
	say(id, best)
	return best.t

# A short hello for somebody riding past. Never the one before.
func passing(id: String) -> String:
	var used: Array = _passed.get_or_add(id, [])
	var best := {}
	var age := INF
	for l in sheet(id).get("pass", []):
		var i := used.find(l.key)
		if i < age and fits(id, l):
			best = l
			age = i
	if best.is_empty(): return ""
	used.erase(best.key)
	used.append(best.key)
	return best.t

func bye(id: String) -> String:
	var lines: Array = sheet(id).get("bye", []).filter(func(l): return fits(id, l))
	return str(lines[(friends.today() + absi(id.hash())) % lines.size()].t) if not lines.is_empty() else ""

# --- on a ride (crowd/ride_talk.gd) -------------------------------------------------------------------------------------------
# She gets in: a driver's first words to her, a second hello on one day, or a plain "hop in".
func hop_in(id: String) -> String:
	var l := {}
	if not friends.has_met(id): l = _new_in(id, "first")
	elif int(friends.rec(id).get("talk_day", -1)) == friends.today(): l = _again(id)
	return _told(id, l if not l.is_empty() else _oldest(id, ["pickup"]))

# One more sentence on the way: what is new comes first, as in a talk.
func on_the_way(id: String) -> String:
	var l := _something_new(id)
	return _told(id, l if not l.is_empty() else _oldest(id, ORDER.filter(func(cat): return cat not in ONCE)))

# About a place that goes by. "" when they have nothing to say about it, or have said it not long ago.
func goes_by(id: String, place: String) -> String:
	var told := said(id)
	for l in sheet(id).get("passing", []):
		var i := told.find(l.key)
		if l.of == place and (i < 0 or told.size() - i > LATELY) and fits(id, l): return _told(id, l)
	return ""

# Of one of their lists ("dropoff", "curb") the line they said longest ago.
func turn(id: String, cat: String) -> String:
	return _told(id, _oldest(id, [cat]))
