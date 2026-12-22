extends SceneTree
# Every word the neighbors say (game/data/content/neighbor_lines.json, and what she can ask in dialogue.json), read once
# without starting the game: lists, conditions, places and times that exist, short sentences, nothing said twice, a thank-you
# and a delighted word for every gift somebody loves, a place tag on a sentence that names a place, and no new sentence for
# the ten real people. The format is explained in game/content/small_talk.gd.
#   tools/run_check.sh check_neighbor_lines
const C := "res://data/content/"
const LISTS := ["hint", "first", "again", "holiday", "thanks", "did", "wear", "ride", "snow", "rain", "event", "evening", "night", "season",
	"about", "day", "gift", "gift_any", "love", "pass", "bye", "pickup", "passing", "dropoff", "curb", "line_tags"]
const KEYED := ["gift", "love", "about", "ride", "passing"]
const KINDS := ["on", "dog", "raced", "race", "species", "park", "photo", "snap", "owns", "knows", "near", "asked", "gifts", "flag", "done",
	"season", "weather", "event", "month", "weekday", "date", "free"]
const TIMES := ["morning", "midday", "afternoon", "evening", "night"]
const WORDS := {"again": 20, "pass": 9, "bye": 12, "hint": 14}   # at most; 30 for everything else
const ANSWER := 34
const BUTTON := 44           # letters
# A sentence with one of these names is only true in some places, or true anywhere: it has to say which ("at").
const NAMES := "Unity Park|Falls Park|\\bfalls\\b|Main Street|\\bMain\\b|Liberty Bridge|Honor Tower|Swamp Rabbit Cafe|\\bcafe\\b|Travelers Rest|Furman|Paris Mountain|Reedy|Cleveland Park|Hampton Station|ballpark|Fluor Field|Green Monster|Judson|Brandon|Poe Mill|Bleachery|Sirrine|\\blibrary\\b|Peace Center|Conestee|West End|\\btunnel\\b|\\bPaperclip\\b|splash pad|\\bthis (?:park|bridge|bench|lake)\\b|memorial\\b"
# One word of theirs was untrue at any other hour.
const CORRECTED := {"day": "afternoon"}
var fails := 0
var npcs := {}
var friends := {}
var trees := {}
var rides := {}
var seen := {}
var lines := 0
var words := 0

func bad(text: String):
	fails += 1
	print("LINES FAIL ", text)

func read(name_: String): return JSON.parse_string(FileAccess.get_file_as_string(C + name_))

func _initialize():
	for n in read("npcs.json").npcs: npcs[n.id] = n
	var f: Dictionary = read("friends.json")
	friends = f.npcs
	trees = read("dialogue.json")
	rides = read("rides.json")
	var gifts := {}
	for g in f.gifts: gifts[g.id] = true
	var places := {"any": true, "story:mchan_garden": true}   # Walt's late afternoons (content/first_hour.gd)
	for id in npcs: for s in npcs[id].schedule: places[s.place] = true
	var sheet: Dictionary = read("neighbor_lines.json")
	for g in gifts: if not sheet.that.has(g): bad("no words for the gift " + g)
	var names := RegEx.create_from_string(NAMES)
	for id in npcs: if not sheet.people.has(id): bad(id + " has no lines")
	for id in sheet.people:
		if not npcs.has(id): bad("nobody is called " + id); continue
		var real: bool = npcs[id].get("story", false)
		var row: Dictionary = sheet.people[id]
		for list in row:
			if list not in LISTS: bad("%s: there is no list '%s'" % [id, list]); continue
			for pair in _all(row[list], list):
				var about: String = pair[0]
				var l: Dictionary = pair[1]
				if list in ["gift", "love"] and about != "any" and not gifts.has(about): bad("%s %s: no gift '%s'" % [id, list, about])
				if list == "about" and not npcs.has(about): bad("%s talks about nobody: %s" % [id, about])
				_tags("%s %s" % [id, list], l, places)
				if list == "line_tags": continue
				var text := str(l.get("t", ""))
				if text.begins_with("@"):
					if _resolve(id, text) == "": bad("%s %s: %s leads nowhere" % [id, list, text])
					continue
				if real: bad("a new sentence for a real person, %s: %s" % [id, text])
				_sentence("%s %s" % [id, list], id, text, int(WORDS.get(list, 30)))
				if names.search(text) and not l.has("at") and list not in ["passing", "hint"]: bad("%s %s names a place without 'at': %s" % [id, list, text])
				for r in l.get("re", []):
					if r.size() not in [2, 3] or str(r[0]).length() > BUTTON: bad("%s %s: reply %s" % [id, list, r])
					_sentence("%s %s" % [id, list], id, str(r[1]), 30)
		if real: continue
		for list in ["first", "again", "gift_any", "rain", "season", "hint"]:
			if row.get(list, []).is_empty(): bad("%s: nothing for '%s'" % [id, list])
		for g in friends[id].loves:
			if not row.get("gift", {}).has(g) and row.get("gift_any", []).is_empty(): bad("%s never says thanks for %s" % [id, g])
			if not row.get("love", {}).has(g) and not row.get("love", {}).has("any"): bad("%s loves %s and has no word for it" % [id, g])
	_questions(places)
	_the_ten()
	print("LINES %d people, %d sentences of their own, %d words, %d failure(s)" % [sheet.people.size(), lines, words, fails])
	quit(1 if fails else 0)

# [[key or "", line]] of a list, whatever shape it has.
func _all(from, list: String) -> Array:
	var out: Array = []
	if from is Dictionary:
		if list not in KEYED + ["line_tags"]: bad("'%s' is not a list by name" % list)
		for k in from: for l in (from[k] if from[k] is Array else [from[k]]): out.append([str(k), l if l is Dictionary else {"t": l}])
	else:
		for l in from: out.append(["", l if l is Dictionary else {"t": l}])
	return out

func _list(v) -> Array: return v if v is Array else [v]

func _tags(where: String, l: Dictionary, places: Dictionary):
	for k in l: if k not in ["t", "at", "when", "if", "lvl", "re"]: bad("%s: what is '%s'" % [where, k])
	for p in _list(l.get("at", [])): if not places.has(p): bad("%s: nobody is ever at '%s'" % [where, p])
	for w in _list(l.get("when", [])): if w not in TIMES: bad("%s: no time '%s'" % [where, w])
	for c in _list(l.get("if", [])): _condition(where, str(c))

func _condition(where: String, c: String):
	c = c.trim_prefix("!")
	if "=" not in c and c.get_slice(":", 0) not in KINDS: bad("%s: condition '%s'" % [where, c])
	if c.begins_with("knows:") and not npcs.has(c.get_slice(":", 1)): bad("%s: %s" % [where, c])

func _sentence(where: String, id: String, text: String, most: int):
	var n := text.split(" ", false).size()
	lines += 1
	words += n
	if n > most: bad("%s: %d words, at most %d: %s" % [where, n, most, text])
	for wrong in ["—", "–", " - ", "...", "…", "  "]: if wrong in text: bad("%s has '%s': %s" % [where, wrong, text])
	if n > 3 and seen.has(text): bad("%s says what %s says: %s" % [where, seen[text], text])
	seen[text] = id

func _resolve(id: String, text: String) -> String:
	var which := text.get_slice(":", 1)
	var list: Array = []
	match text.get_slice(":", 0):
		"@line": list = friends[id].lines
		"@greet": list = npcs[id].greetings
		"@love": return friends[id].love_line
		"@node": return str(trees[npcs[id].dialogue_id].nodes.get(which, {}).get("text", ""))
		"@done":
			var tree: Dictionary = trees[npcs[id].dialogue_id]
			for other in tree.nodes[tree.start].get("text_if", []): if other.condition == "completed:" + which: return str(other.text)
			return ""
		"@pickup", "@dropoff": for d in rides.pedicab.drivers: if d.npc == id: list = d[text.get_slice(":", 0).trim_prefix("@")]
	return str(list[int(which)]) if int(which) < list.size() else ""

# What she can ask the forty residents.
func _questions(places: Dictionary):
	for id in npcs:
		if npcs[id].get("story", false) or id.begins_with("cab_") or id == "trolley_driver": continue
		var tree: Dictionary = trees[npcs[id].dialogue_id]
		if tree.nodes[tree.start].choices.size() < 2: bad(id + ": hardly anything to ask")
		for k in tree.nodes:
			var where := "%s [%s]" % [id, k]
			var node: Dictionary = tree.nodes[k]
			_sentence(where, id, str(node.text), 45 if k == tree.start else ANSWER + 11)
			for other in node.get("text_if", []):
				_condition(where, str(other.condition))
				_sentence(where, id, str(other.text), ANSWER)
			for c in node.choices:
				if str(c.text).length() > BUTTON: bad("%s: a long button: %s" % [where, c.text])
				if c.next != null and not tree.nodes.has(c.next): bad("%s: '%s' leads nowhere" % [where, c.text])
				if c.next == null and not c.has("starts"): bad("%s: '%s' does nothing" % [where, c.text])
				for p in _list(c.get("at", [])): if not places.has(p): bad("%s: nobody is ever at '%s'" % [where, p])
				for w in c.get("when", []): if w not in TIMES: bad("%s: no time '%s'" % [where, w])
				for q in c.get("cond", []): _condition(where, str(q))

# The ten real people: their pages may lose a sentence, they never get one (compared with the last commit).
func _the_ten():
	var out: Array = []
	if OS.execute("git", ["-C", ProjectSettings.globalize_path("res://"), "show", "HEAD:game/data/content/dialogue.json"], out) != 0: return
	var before = JSON.parse_string(out[0])
	if not before is Dictionary: return
	for id in npcs:
		if not npcs[id].get("story", false): continue
		var known := _texts(before.get(npcs[id].dialogue_id, {}))
		for t: String in _texts(trees[npcs[id].dialogue_id]):
			var was := t
			for right in CORRECTED: was = was.replace(right, CORRECTED[right])
			if was in known: continue
			for part in t.replace("! ", "!|").replace("? ", "?|").replace(". ", ".|").split("|"):
				if not known.any(func(k): return _plain(part) in _plain(k)): bad("a new sentence for a real person, %s: %s" % [id, part])

static func _plain(text: String) -> String:   # words only: a dash may become a colon
	var out := ""
	for c in text.to_lower(): if c >= "a" and c <= "z" or c >= "0" and c <= "9" or c == " " and not out.ends_with(" "): out += c
	return out.strip_edges()

func _texts(from) -> Array:
	var out: Array = []
	if from is Dictionary:
		for k in from:
			if k == "text": out.append(str(from[k]))
			else: out += _texts(from[k])
	elif from is Array: for v in from: out += _texts(v)
	return out
