extends SceneTree
# Bike Valet by hand (game/content/valet/): the cast, the ribbons, what a save may contain and when the stand is open.
# Needs no world. Playing a whole day is tools/smoke/valet_day.gd, inside the smoke suite.
#   cd game && godot --headless --path . -s ../tools/check_valet.gd
const RULES := preload("res://content/valet/rules.gd")
const LINES := preload("res://content/valet/lines.gd")
const SITE := preload("res://content/valet/site.gd")
const ART := "res://content/valet/art/"
const REAL := ["main_st_mike", "steve_eager", "shannon_lavrine", "mary_mcgowan", "tima_belge", "knox_white", "ty_houck", "calin_owens", "cameron_campbell", "shanna_raines"]
const SOUNDS := ["snip", "take", "click", "pump", "wipe", "ready", "match", "not_mine", "evening"]
var checks := 0
var failures := 0

func check(ok: bool, label: String):
	checks += 1
	if ok: return
	failures += 1
	print("VALET FAIL ", label)

func _initialize():
	var people := {}
	for row in JSON.parse_string(FileAccess.get_file_as_string("res://data/content/npcs.json")).npcs: people[row.id] = row
	_cast(people)
	_words()
	_days()
	_saves()
	_open()
	_quest()
	print("VALET RESULT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _cast(people: Dictionary):
	for id in RULES.CAST:
		var c: Dictionary = RULES.CAST[id]
		check(people.has(id) and id not in REAL, "%s is one of the invented residents" % id)
		if c.has("with"): check(people.has(c["with"]) and c["with"] not in REAL, "%s comes along with %s" % [c["with"], id])
		var pieces: Array = c.bike.get("carries", []) + c.get("brings", {}).values()
		for piece in pieces: check(ResourceLoader.exists(ART + str(piece) + ".res"), "%s: %s is a model" % [id, piece])
	for name in SOUNDS: check(ResourceLoader.exists("res://content/handwork/sounds/%s.ogg" % name), "sound %s is there" % name)
	var looks := {}
	for r in RULES.RIBBONS: looks["%s %s %d" % [r.ground, r.mark, r.pattern]] = true
	var patterns := {}
	for r in RULES.RIBBONS: patterns[r.pattern] = true
	check(looks.size() == RULES.RIBBONS.size() and patterns.size() == RULES.RIBBONS.size(), "every ribbon has its own pattern, so nobody needs the colors to tell them apart")
	check(SITE.STOPS.size() == 2 and SITE.WAITS.size() == 3, "two bikes stand on the trail at most, three people wait at most")

func _words():
	var n := 1      # "Pretty, but not mine."
	for id in LINES.LINES:
		for key in LINES.LINES[id]:
			var line: String = LINES.LINES[id][key]
			n += 1
			check(id not in REAL, "%s: no new words for a real person" % id)
			check(line.length() <= 76, "%s %s fits a card: %s" % [id, key, line])
			check("—" not in line and " - " not in line and "–" not in line, "%s %s: no dash as punctuation" % [id, key])
	for id in RULES.CAST:
		for key in ["come", "known", "back", "thanks"]: check(LINES.of(id, key, false) != "", "%s has words for %s" % [id, key])
		check(LINES.of(id, "come", true) == LINES.LINES[id].known, "%s greets a friend as a friend" % id)
	check(n <= 62, "about sixty short lines (%d)" % n)

func _valid(day: Dictionary, label: String):
	var ids: Array = day.rows.map(func(r): return r.id)
	var ribbons := {}
	for r in day.rows: ribbons[r.ribbon] = true
	var come: Array = []
	for wave in day.come: come.append_array(wave)
	var back: Array = []
	for wave in day.back: back.append_array(wave)
	var sorted := func(a: Array) -> Array:
		var b := a.duplicate()
		b.sort()
		return b
	check(ribbons.size() == ids.size() and RULES.HERS not in ribbons, label + ": everybody has their own ribbon, and hers stays free")
	check(sorted.call(come) == sorted.call(ids) and sorted.call(back) == sorted.call(ids), label + ": everybody comes once and comes back once")
	check(day.come.all(func(w): return w.size() <= SITE.STOPS.size()) and day.back.all(func(w): return w.size() <= SITE.WAITS.size()), label + ": never more than there is room for")
	check(ids.size() + 1 <= RULES.SLOTS, label + ": a stand for every bike and one for hers")
	check(day.rows.any(func(r): return r.job != ""), label + ": something small to do besides parking")
	check(day.come[-1] != [day.back[0][0]], label + ": nobody turns round and is back at once")

func _days():
	_valid(RULES.story_day(), "story")
	var story: Array = RULES.STORY_RIBBON.keys()
	var seen := {}
	var last: Array = []
	for n in range(1, 61):
		var day := RULES.open_day(n)
		_valid(day, "open day %d" % n)
		var ids: Array = day.rows.map(func(r): return r.id)
		check(ids.size() == RULES.OPEN_BIKES and ids.filter(func(id): return id not in story).size() >= 3, "open day %d: five bikes, mostly people who were not here before" % n)
		check(ids != last, "open day %d is not the last one again" % n)
		check(RULES.open_day(n) == day, "open day %d is the same day after a break" % n)
		last = ids
		for id in ids: seen[id] = true
	for id in RULES.OTHERS: check(seen.has(id), "%s turns up on some Saturday" % id)

# Whatever stands in a save, the day begins or goes on; nothing ever locks.
func _saves():
	for junk in [null, 3, "x", [], {}, {"v": 62}, {"v": 1}, {"v": 1, "rows": []}, {"v": 1, "rows": [{"id": "nobody"}], "come": [], "back": []}, {"v": 1, "rows": [4]}]:
		check(RULES.restore(junk).is_empty(), "a day that makes no sense starts again: %s" % str(junk))
	var day := RULES.story_day()
	day.own = 3
	day.rows[0].at = "parked"; day.rows[0].slot = 5
	day.rows[1].at = "home"
	var again: Dictionary = RULES.restore(JSON.parse_string(JSON.stringify(day)))
	check(int(again.own) == 3 and again.rows[0].at == "parked" and int(again.rows[0].slot) == 5 and again.rows[1].at == "home" and again.rows[2].at == "away", "a day out of a save file goes on where it was")
	check(RULES.taken(again).size() == 2 and not RULES.all_in(again) and RULES.count(again, "away") == 4, "the stands in use are the ones in the save")
	var odd := RULES.story_day()
	for r in odd.rows.slice(0, 2): r.at = "parked"; r.slot = 4
	odd.rows[2].at = "parked"; odd.rows[2].slot = 99
	odd.rows[3].at = "flying"
	odd.rows[4].ribbon = 40
	odd.own = 4
	odd = RULES.restore(odd)
	check(odd.rows[0].at == "parked" and odd.rows[1].at == "away" and odd.rows[2].at == "away" and odd.rows[3].at == "away" and int(odd.own) == -1 and int(odd.rows[4].ribbon) < RULES.RIBBONS.size(), "two bikes never share a stand, and no bike stands where there is none")

func _open():
	var days := range(7).filter(func(d): return RULES.open_today({"weekday": d}, false))
	check(days == [6], "the stand is open on Saturdays (%s)" % str(days))
	check(RULES.open_today({"weekday": 2}, true), "and on the days of the big festivals")
	check(not RULES.open_today({}, false), "a calendar without a weekday opens nothing")
	check(RULES.brings("nan_whitaker", "summer") == "peaches" and RULES.brings("nan_whitaker", "nonsense") == "bread" and RULES.brings("hollis_kemp", "fall") == "", "what they bring back goes with the season")

# The key of the step stays, so a save from before finds its chapter.
func _quest():
	var steps: Array = []
	var untimed := false
	for q in JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json")).quests:
		if q.id == RULES.QUEST:
			steps = q.steps
			untimed = q.get("untimed", false)
	check(untimed, "no mission clock and no car can take the parked bikes away, on any difficulty")
	check(steps.size() == 2 and steps[0].type == "valet" and steps[1].type == "talk_to" and steps[1].npc == "mary_mcgowan", "Mary's chapter still has the step \"valet\" and then a talk with her")
