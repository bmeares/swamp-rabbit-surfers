extends SceneTree
# The errands of the World Missions that are done by hand (game/content/handwork/): every step has its place, every thing its
# model and its spot, and what a save from before finds there. Needs no world.
#   cd game && godot --headless --path . -s ../tools/check_handwork.gd
const SITES := preload("res://content/handwork/sites.gd")
const ERRAND := preload("res://content/handwork/errand.gd")
const PRINTS := preload("res://content/handwork/prints.gd")
const VISITOR := preload("res://content/handwork/visitor.gd")
const ART := "res://content/handwork/art/"
const REAL := ["Mike", "Steve", "Shannon", "Mary", "Tina", "Knox", "Ty ", "Calin", "Cameron", "Santa"]
const SOUNDS := ["take", "plant", "pot", "splash", "flutter", "match", "click", "wipe", "roll", "press", "peel", "ready"]
var checks := 0
var failures := 0

# Stands in for world_missions.gd and main.gd: a save and two answers.
class Town extends Node:
	var save := {"quests": {}}
	var over: Array = []
	var relaxed := false
	var main: Node = self
	func state() -> Dictionary: return save
	func completed(id: String) -> bool: return id in over
	func free_play() -> bool: return relaxed

func check(ok: bool, label: String):
	checks += 1
	if ok: return
	failures += 1
	print("HANDWORK FAIL ", label)

func _initialize(): call_deferred("run")

func run():
	var quests := {}
	for q in JSON.parse_string(FileAccess.get_file_as_string("res://data/content/quests.json")).quests: quests[q.id] = q
	_steps(quests)
	_things()
	_words()
	_saves()
	print("HANDWORK RESULT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)

func _steps(quests: Dictionary):
	var places: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
	places = places.get("places", places)
	for id in SITES.SITES:
		var s: Dictionary = SITES.SITES[id]
		check(quests.has(s.quest) and quests[s.quest].steps.size() > int(s.step), "%s: its mission step exists" % id)
		var sp: Dictionary = quests[s.quest].steps[int(s.step)]
		check(sp.activity == ("stencil" if s.has("print") else "plan") and sp.place == s.place, "%s: the step is of the right kind and at the same place" % id)
		check(places.has(str(s.place).trim_prefix("story:")), "%s: the place exists" % id)
		check(SITES.at_step(s.quest, int(s.step)) == id, "%s is found by its step" % id)
		check(not sp.has("needs") and not sp.has("target"), "%s: nothing of the old puzzles is left in the step" % id)
	for q in quests.values():
		for i in q.steps.size():
			if q.steps[i].get("activity", "") in ["plan", "stencil"]: check(SITES.at_step(q.id, i) != "", "%s step %d can be done by hand" % [q.id, i])
	for name in SOUNDS: check(ResourceLoader.exists("res://content/handwork/sounds/%s.ogg" % name), "sound %s is there" % name)

func _things():
	for piece in ["print_table", "plate_base", "ink_tin", "ink_top", "roller", "roller_drum", "press_pad", "clothespin"]: check(ResourceLoader.exists(ART + piece + ".res"), "the print table has its " + piece)
	for id in SITES.SITES:
		var s: Dictionary = SITES.SITES[id]
		if s.has("print"):
			var first: Dictionary = PRINTS.FIRST[s.print]
			check(ResourceLoader.exists(PRINTS.ART % s.print), "%s: the block is cut" % id)
			check(first.a != first.b and maxi(first.a, first.b) < PRINTS.INKS.size(), "%s starts with two different inks" % id)
			continue
		for name in s.stage:
			var piece: String = s.stage[name][0]
			check(piece == "cargo_bike" or ResourceLoader.exists(ART + piece + ".res"), "%s: %s is a model" % [id, piece])
		check(s.things.size() in range(3, 5), "%s is three or four things, about a minute" % id)
		var told: Dictionary = ERRAND.told(s)
		var taken := {}
		for spot in told.values(): taken[spot] = true
		check(told.size() == s.things.size() and taken.size() == told.size(), "%s: everything has a spot of its own" % id)
		var free := 0
		for key in s.things:
			var t: Dictionary = s.things[key]
			if not t.has("to"): free += 1
			for part in ["piece", "becomes", "pot"]: if t.has(part): check(ResourceLoader.exists(ART + str(t[part]) + ".res"), "%s: %s is a model" % [id, t[part]])
			check(t.from[0] == "ground" or s.stage.has(t.from[0]), "%s: %s stands on something that is there" % [id, key])
			if t.has("to"): check(s.stage.has(t.to[0]) and t.to[0] not in s.get("early", []), "%s: %s goes onto something that stays" % [id, key])
			if t.has("print"): check(PRINTS.FIRST.has(t.print), "%s: %s shows a print that exists" % [id, key])
			if t.has("guest"): check(VISITOR.WAYS.has(t.guest[0]), "%s: somebody comes for %s" % [id, key])
		check(s.get("spots", []).size() == free, "%s: as many free spots as things to put there" % id)
		check(s.things.values().any(func(t): return t.has("guest")), "%s has a visitor" % id)

func _words():
	for id in SITES.SITES:
		var s: Dictionary = SITES.SITES[id]
		var said: Array = [s.far, s.begin, s.title, s.done]
		if s.has("carry"): said.append_array([s.carry, s.line])
		for t in s.get("things", {}).values():
			said.append("Carry %s %s" % [t.name, s.over])
			if t.has("line"): said.append(t.line)
			for w in t.get("words", []): said.append(w[0])
		for line in said:
			check(line.length() <= 78, "%s fits its card: %s" % [id, line])
			check("—" not in line and "–" not in line and " - " not in line and "!" not in line, "%s stays plain: %s" % [id, line])
			check(not REAL.any(func(name): return name in line), "%s: no new words about a real person: %s" % [id, line])
	for row in PRINTS.INKS: check(row[0].length() <= 8, "ink name fits over its tin: " + row[0])

func _saves():
	var town := Town.new()
	var shop = load("res://content/handwork/workshop.gd").new()      # here, not above: it knows the autoloads
	shop.wm = town
	for id in SITES.SITES:
		var s: Dictionary = SITES.SITES[id]
		town.save = {"quests": {}}
		town.over = []
		check(shop._state_of(id) == "", "%s: nothing stands there before the mission" % id)
		town.save.quests[s.quest] = {"step": float(s.step), "n": 0.0}
		check(shop._state_of(id) == "work", "%s: the step opens it" % id)
		town.relaxed = true
		check(shop._state_of(id) == "", "%s: Free Play asks for nothing" % id)
		town.relaxed = false
		shop.record(id).done = true
		town.save.quests[s.quest].step = float(s.step) + 1.0
		check(shop._state_of(id) == ("stays" if s.stays and not s.has("print") else ""), "%s: what she made stays during the mission, a table comes back after it" % id)
		town.save = {"quests": {}}      # a save from before: the mission is over, and nothing of this is written in it
		town.over = [s.quest]
		check(shop._state_of(id) == ("stays" if s.stays else ""), "%s: a save that finished the old way finds it there" % id)
	town.save = {"quests": {}, "handwork": {"garden": "broken", "cart": {"done": true}}, "prints": {"relay": [], "west_end": {"a": 3, "b": 1, "n": 2}}}
	check(shop.record("garden").set.is_empty() and shop.record("cart").set.is_empty() and shop.record("cart").done, "a damaged record becomes an empty one and keeps what it can")
	check(shop.print_of("relay", true).is_empty() and shop.print_of("relay") == PRINTS.FIRST.relay, "no print of hers: the first two inks")
	check(shop.print_of("west_end", true).a == 3, "her own two inks come back")
	shop.free()
	town.free()
