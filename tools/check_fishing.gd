extends SceneTree
## tools/run_check.sh --timeout=400 check_fishing
## Fishing (game/interact/fishing/): what lives where, the words, the pictures and the pieces for her walls; then in the
## running game a save from before there was fishing, Frank's five fences, and a whole visit to the water by real buttons:
## the rod, a cast, a press too early, a fish missed, a fish caught and let go, a thing kept, the way back onto the bike.
const DATA := "res://data/content/fish.json"
const PLACES := ["river", "falls", "lake", "pond", "furman"]
const BANDS := ["dawn", "day", "dusk", "night"]
const SEASONS := ["spring", "summer", "fall", "winter"]
const REAL := ["Mike", "Steve", "Shannon", "Mary", "Tina", "Knox", "Calin", "Cameron"]
var main: Node
var p: CharacterBody3D
var fishing: Node
var fails := 0
var passes := 0

func check(ok: bool, label: String):
	if ok: passes += 1
	else:
		fails += 1
		print("FISHING FAIL ", label)

func _initialize(): call_deferred("run")

func frames(n: int):
	for i in n: await process_frame

# Real buttons, for one or more drawn frames.
func press(action: String, n := 2):
	Input.action_press(action)
	await frames(n)
	Input.action_release(action)
	await frames(1)

# Until it is so, at most this many seconds of the game's own time.
func until(what: Callable, secs := 14.0) -> bool:
	var left := secs
	while left > 0.0:
		if what.call(): return true
		await process_frame
		left -= main.get_process_delta_time()
	return what.call()

func the_data():
	var book = load("res://interact/fishing/book.gd").new()
	var data: Dictionary = book.data
	check(data.species.size() == 18 and data.great.size() == 2 and data.finds.size() == 8, "eighteen neighbors, two old gentlemen, eight lost things")
	var tackle = load("res://interact/fishing/tackle.gd")
	var words := []
	for f: Dictionary in data.species + data.great + data.finds:
		check(tackle.model(f.id) != null, f.id + " has a model")
		check(f.lines.size() >= (1 if f.kind == "great" else 2), f.id + " has a line for the first time and one for later")
		check(str(f.hint).length() in range(8, 60), f.id + " has a short hint")
		check(f.where.keys().all(func(k): return k in PLACES) and f.get("when", {}).keys().all(func(k): return k in BANDS) and f.get("season", {}).keys().all(func(k): return k in SEASONS), f.id + " lives in known places and hours")
		check(f.kind == "finds" or f.inches[0] > 0 and f.inches[1] >= f.inches[0] and f.inches[1] < 45, f.id + " has a size")
		words.append_array(f.lines + [f.hint, f.name, f.get("title", "")] + f.get("signs", []) + f.get("greets", []))
	var met := {}
	for place in PLACES:
		for band in BANDS:
			for season in SEASONS:
				for rain in [false, true]:
					var here := {"place": place, "band": band, "season": season, "rain": rain}
					check(data.species.filter(func(f): return book.weight(f, here) > 0.0).size() >= 4, "somebody is always at home: %s" % here)
					for i in 6: met[book.pick(here, met, "", 9).id] = true
	check(met.size() == 26, "everybody but the two great ones can bite (%d)" % met.size())
	check(book.inches(8.5) == "8½ inches" and book.inches(1.0) == "1 inch" and book.inches(12.0) == "12 inches", "sizes in words")
	var friends: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/friends.json"))
	var town := JSON.stringify(friends)
	for row: Dictionary in data.neighbors:
		check(town.contains("\"%s\"" % row.id), row.id + " lives in town")
		words.append(row.line)
	words.append_array(data.misses + data.early + data.bottles.map(func(b): return b.text))
	for line: String in words:
		check(not line.contains("—") and not line.contains("–") and not line.contains("  ") and line == line.strip_edges(), "clean words: " + line)
		check(not REAL.any(func(name): return line.contains(name)), "no new words about real people: " + line)
	for sheet in ["cards", "shapes"]:
		var picture: Texture2D = load("res://interact/fishing/art/%s.png" % sheet)
		check(is_equal_approx(picture.get_size().aspect(), 6 * 320.0 / (5 * 224.0)), sheet + " has six cells across and five down")
	var art = load("res://interact/fishing/wall_art.gd")
	var pieces := 0
	for piece: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://home/decor.json")).items:
		if piece.get("kit", "") != "fish": continue
		pieces += 1
		check(art.PRINTS.has(piece.id) or piece.id in ["fish_print_all", "fish_shelf"], piece.id + " is drawn")
		check(int(piece.trophy.get("n", 1)) <= 20, piece.id + " can be earned")
	check(pieces == 7, "seven pieces for her walls")

func begin():
	root.size = Vector2i(1280, 800)
	load("res://world/env.gd").save_quality("Basic")
	main = load("res://main.tscn").instantiate()
	main.SAVE = "user://fishing-test.json"
	root.add_child(main)
	current_scene = main
	await process_frame
	while main.menus == null or main.menus.title_ui == null: await process_frame
	main.menus.hide_title()
	main.save.free_play = true
	main.save.new_slot = true
	await main.begin(false)
	await frames(5)
	p = main.me()
	root.get_node("Interact").enabled = true
	main.env.frozen = true
	main.env.set_hour(11.0)
	fishing = main.get_node("Fishing")

func stand(at: Vector2, to: Vector2):
	await main.teleport(main.ground(at) + Vector3.UP * .3, true)
	p.mode = "bike"
	p.velocity = Vector3.ZERO
	p.speed = 0.0
	p.rotation.y = atan2(at.x - to.x, at.y - to.y)
	await until(func(): return p.is_on_floor(), 3.0)
	for i in 50: await physics_frame

func run():
	the_data()
	await begin()
	main.save.erase("fishing")
	check(not fishing.has_rod() and fishing.kinds() == 0 and fishing.did("no_rod"), "a save from before there was fishing")
	var lender = fishing.lender
	for place: Dictionary in lender.PLACES:
		var way: Vector2 = (place.to - place.at).normalized()
		await stand(place.at - way * 1.5 + way.orthogonal() * .3, place.to)
		var offered: bool = await until(func(): return main.hud_prompt.contains("F to borrow a fishing rod"), 3.0)
		check(offered, "a rod can be borrowed at %s ('%s', '%s')" % [place.at, main.hud_prompt.strip_edges(), fishing.why_not(p)])
	var bucks = main.save.get("bucks", 0)
	var fence: Dictionary = lender.PLACES[0]
	var toward: Vector2 = (fence.to - fence.at).normalized()
	await stand(fence.at - toward * 1.5 + toward.orthogonal() * .3, fence.to)
	await until(func(): return main.hud_prompt.contains("F to borrow"), 3.0)
	await press("use")
	check(fishing.sessions.size() == 1 and fishing.has_rod() and p.parked, "the rod is in her hands")
	if fishing.sessions.is_empty(): return await finish()
	var s = fishing.sessions[0]
	check(s.card.get("go", "") == "Thanks, Frank" and p.mode == "walk", "Frank's note")
	fishing.bring = "bluegill"
	await until(func(): return s.t > .8)
	await press("jump")
	check(await until(func(): return s.step == s.WAIT, 3.0), "the float lands")
	check(fishing.water.wet(s.spot.at), "on the water")
	await until(func(): return s.t > .7)
	await press("jump")
	check(s.step == s.WAIT and fishing.book.data.early.has(s.words), "too early only gets a few words")
	check(await until(func(): return s.step == s.BITE, 9.0), "it bites within a few seconds")
	check(await until(func(): return s.step == s.WAIT, 4.0) and fishing.book.data.misses.has(s.words), "too late only gets a few words")
	check(s._wait < 4.0 and fishing.has_rod(), "and the next one is already on its way")
	check(await until(func(): return s.step == s.BITE, 5.0), "it bites again")
	await press("jump")
	check(s.step == s.PULL, "the pull")
	check(await until(func(): return s.step == s.SHOW, 9.0), "one press is enough")
	check(s.card.name == "Bluegill" and s.card.new and fishing.kinds() == 1 and fishing.last() == "bluegill", "into the book")
	await until(func(): return s.t > .8)
	await press("use")
	check(await until(func(): return s.step == s.READY, 4.0) and s.card.is_empty(), "back it goes")
	fishing.bring = "rubber_duck"
	await until(func(): return s.t > .4)
	await press("use")
	check(await until(func(): return s.step == s.BITE, 12.0), "something else")
	await press("use", 200)
	check(await until(func(): return s.step == s.SHOW, 9.0) and s.card.go == "Keep it" and fishing.finds() == 1 and fishing.kinds() == 1, "a lost thing")
	await until(func(): return s.t > .9)
	await press("move_back", 30)
	check(await until(func(): return fishing.sessions.is_empty(), 4.0) and not p.parked and p.mode == "bike" and p.hold_clip == "", "the stick ends it, and she is on her bike again")
	check(main.find_children("FishingRide*", "", false, false).is_empty() and main.find_children("FishingCam*", "", false, false).is_empty() and not p.has_meta("own_view"), "nothing is left behind")
	check(main.save.get("bucks", 0) == bucks, "it costs nothing")
	await stand(fence.at - toward * 1.5 + toward.orthogonal() * .3, fence.to)
	check(await until(func(): return main.hud_prompt.contains("F to cast a line"), 3.0) and not main.hud_prompt.contains("borrow"), "from now on she has it")
	main.receive_bag(p.global_position + Vector3(80, 0, 0), "Hudson Street", 1, false)
	await until(func(): return false, .8)
	check(not main.hud_prompt.contains("cast a line") and fishing.reason(p) != "", "silent while she carries bread")
	await finish()

func finish():
	print("FISHING DONE passes=", passes, " failures=", fails)
	main.queue_free()
	await frames(6)
	quit(1 if fails else 0)
