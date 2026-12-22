extends Node
# Fishing, at any water in the game: the Reedy, the pools of Falls Park, Furman Lake and the ponds. Whoever stands still at
# the bank with a rod reads "F to cast a line". This node offers it, knows who is fishing (two people can stand next to each
# other), what lives where (book.gd), what the two of them have met so far, and who in town has something to say about it.
# Everything caught on this couch goes into one book, the scrapbook's Fish page (ui/fish_album.gd).
const BOOK = preload("res://interact/fishing/book.gd")
const WATER = preload("res://interact/fishing/water.gd")
const SESSION = preload("res://interact/fishing/session.gd")
const TACKLE = preload("res://interact/fishing/tackle.gd")
const SOUND = preload("res://interact/fishing/sounds.gd")
const SIGNS = preload("res://interact/fishing/signs.gd")
const LENDER = preload("res://interact/fishing/lender.gd")
const HUD = preload("res://ui/hud.gd")
const GUARD = preload("res://party/input_guard.gd")
const OFFER := "\nF to cast a line"
const LOOK_S := .25
const STILL_S := .45           # s she stands before anybody asks
const TALK_M := 9.0
const TALK_S := 14.0           # s between two remarks

var main: Node
var book := BOOK.new()
var water := WATER.new()
var signs := SIGNS.new()
var lender: Node3D
var sessions: Array = []
var bring := ""                # checks: who bites next
var _tackle: Array = []        # built before anybody needs it; one for each person at the water
var _offers := {}              # rider -> {still, look, spot}
var _last := ""
var _said := {}                # neighbor -> true, for this visit to the water
var _talk := 4.0
var _lines := {"misses": [], "early": []}

func _ready():
	name = "Fishing"
	add_to_group("fishing")
	main = get_parent()
	TACKLE.prepare()
	SOUND.prepare()
	_tackle.append(TACKLE.new())
	add_child(_tackle[0])
	add_child(signs)
	lender = LENDER.new()
	lender.fishing = self
	add_child(lender)

# --- the save ---------------------------------------------------------------------------------------------------------------
# {rod, seen: {id: {n, best, at, when}}, last, total, since, signs: {great one: times}, places: {furman: n}, mail: bottles}
func st() -> Dictionary:
	return main.econ.get(multiplayer.get_unique_id(), main.save)

func diary() -> Dictionary:
	var s := st()
	if not s.get("fishing") is Dictionary: s.fishing = {}
	var pages: Dictionary = s.fishing
	for k in ["seen", "signs", "places"]: if not pages.get(k) is Dictionary: pages[k] = {}
	return pages

func has_rod() -> bool: return bool(diary().get("rod", false))

func give_rod():
	if has_rod(): return
	diary().rod = true
	_flag("goes_fishing")
	_keep()

# What the neighbors can hear of (content/small_talk.gd, home/letters.gd).
func _flag(what: String):
	var flags: Array = st().get_or_add("flags", [])
	if what not in flags: flags.append(what)

func catches() -> int: return int(diary().get("total", 0))

# How many different animals: the prints on her wall count these (home/home.gd).
func kinds() -> int:
	return diary().seen.keys().filter(func(id): return book.by.has(id) and book.by[id].kind != "finds").size()

func finds() -> int:
	return diary().seen.keys().filter(func(id): return book.by.has(id) and book.by[id].kind == "finds").size()

# Who was here last, for the book.
func last() -> String: return str(diary().get("last", ""))

func _keep():
	var secrets := get_tree().get_first_node_in_group("secrets")
	if secrets: secrets.commit(st())

# --- every frame ----------------------------------------------------------------------------------------------------------------
func _process(dt: float):
	var me: Node3D = main.me()
	if me == null or main.menus == null or main.menus.title_ui != null:
		for s in sessions.duplicate(): _end(s, true)
		signs.visible = false
		return
	var photo := _photo()
	var wait: bool = photo or get_tree().paused or ControllerUI.blocks_gameplay()
	var views := [] if sessions.is_empty() else _views()
	for s in sessions.duplicate():
		s.lens = null
		for v in views: if v.rider == s.p or s.lens == null: s.lens = v.cam
		if s.step != SESSION.OUT and _called_away(s): _end(s, true)
		elif not wait: s.tick(dt)
		if s.over: _end(s, false)
	if busy(me):                    # the map and the notes step back; signs.gd has the few words this needs
		var hud := main.get_node_or_null("HUD")
		if hud: hud._idle = 99.0
	signs.visible = not wait and not sessions.is_empty()
	if signs.visible:
		signs.views_shared = main.coop != null and main.coop.active() and not main.coop.split_active()
		signs.draw(sessions, views, dt)
	if wait: return
	_offer_all(me, dt)
	if not sessions.is_empty(): _remarks(dt)

func _photo() -> bool:
	var ix := get_node_or_null("/root/Interact")
	return ix != null and ix.get("explore") != null and ix.explore.photo != null and ix.explore.photo.active

func _called_away(s: RefCounted) -> bool:
	if not is_instance_valid(s.p) or not s.p.parked or s.p.hold_clip != "idle" or s.p.global_position.distance_to(s._stood) > 1.5: return true
	return main.travel_pending or main.begin_pending or GUARD.competition_active(main) or (main.cutscenes != null and main.cutscenes.active())

func _end(s: RefCounted, at_once: bool):
	if at_once: s.drop()
	s.close()
	signs.drop(s)
	sessions.erase(s)
	if sessions.is_empty(): _said.clear()

# One picture for everybody, or one each.
func _views() -> Array:
	var coop: Node = main.coop
	if coop and coop.split_active():
		var one: Dictionary = coop.p1_view()
		var out := []
		if not one.is_empty(): out.append({"rider": main.me(), "cam": one.cam, "rect": one.rect})
		for m in coop.members:
			if not is_instance_valid(m.get("cam")): continue
			var box: Control = m.cam.get_viewport().get_parent().get_parent()
			out.append({"rider": m.rider, "cam": m.cam, "rect": Rect2(box.position, box.size)})
		return out
	var lens := get_viewport().get_camera_3d()
	return [{"rider": main.me(), "cam": lens, "rect": get_viewport().get_visible_rect()}] if lens else []

# --- who may, and where ---------------------------------------------------------------------------------------------------------------
func busy(p: Node) -> bool:
	return sessions.any(func(s): return s.p == p and s.step != SESSION.OUT)

# "" when she may fish, else why not (checks, and the Actions menu).
func why_not(p: CharacterBody3D) -> String:
	if p.parked or p.indoors or p.afloat or p.house_view or p.knock_t > 0.0 or p.party_locked or p.hold_clip != "": return "busy"
	if str(p.mode) in ["plane", "jetpack", "trishaw"]: return "not from up here"
	if not p.is_on_floor() or absf(p.speed) > .2: return "moving"
	if main.party_session or main.travel_pending or main.begin_pending or GUARD.competition_active(main): return "busy"
	if main.busy(multiplayer.get_unique_id()) or not main.bakery.is_empty() or main.target != null: return "on a job"
	var c: Node = main.content
	if c == null: return ""
	if c.sitting or c.riding or not c.hammock.is_empty() or c.photo_cam != null: return "busy"
	var block: String = c.free_roam_block()
	if block not in ["", "chapter running"]: return block
	for mission in [c.greenville_welcome, c.room_to_grow, main.world_missions.hands if main.world_missions else null]:
		if is_instance_valid(mission) and mission.has_method("active") and mission.active(): return "mission"
	return ""

# The same in words, for the Actions menu. "" when she can cast right here.
func reason(p: CharacterBody3D) -> String:
	if not has_rod(): return "Borrow a rod first, by the river in Unity Park"
	if why_not(p) != "": return "Stand still for a moment first"
	return "" if not water.spot(p).is_empty() else "Stand by the water"

func _offer_all(me: Node3D, dt: float):
	if not water.known():
		var ix := get_node_or_null("/root/Interact")
		if ix == null or ix.swim == null or ix.swim._lakes.is_empty(): return
		water.learn(ix.swim)
	var riders: Array = main.local_riders()
	for r in _offers.keys(): if not is_instance_valid(r) or r not in riders: _offers.erase(r)
	for r: CharacterBody3D in riders:
		var o: Dictionary = _offers.get_or_add(r, {"still": 0.0, "look": 0.0, "spot": {}, "at": Vector3.INF})
		if absf(r.speed) > .15 or r.parked or busy(r):
			o.still = 0.0
			o.spot = {}
			o.at = Vector3.INF
			continue
		o.still += dt
		o.look -= dt
		if o.look <= 0.0:
			o.look = LOOK_S
			var here := r.global_position + r.global_basis.z * .3
			if not has_rod() or why_not(r) != "": o.spot = {}; o.at = Vector3.INF
			elif o.at.distance_to(here) > .06: o.spot = water.spot(r); o.at = here
	if ready_to(me) and not HUD.is_prompt(main.hud_prompt):
		main.hud_prompt = OFFER if main.hud_prompt == "" else main.hud_prompt + OFFER
	if main.coop == null: return
	for m in main.coop.members:
		if not is_instance_valid(m.rider) or not ready_to(m.rider): continue
		if m.get("note_t", 0.0) <= .5:
			m.note = "X: Cast a line"
			m.note_t = .4
		if m.rider._ijp("use"): start(m.rider)

func ready_to(r: Node) -> bool:
	var o: Dictionary = _offers.get(r, {})
	return not o.is_empty() and o.still > STILL_S and not o.spot.is_empty()

# main.gd: F, when nobody and nothing else wanted it.
func use(p: CharacterBody3D) -> bool:
	return lender.borrow(p) or (ready_to(p) and start(p))

func start(p: CharacterBody3D, note := {}) -> bool:
	if busy(p): return false
	var spot := water.spot(p)
	if spot.is_empty(): return false
	var tackle: Node3D = null
	for one in _tackle: if not sessions.any(func(s): return s.tackle == one): tackle = one
	if tackle == null:
		tackle = TACKLE.new()
		_tackle.append(tackle)
		add_child(tackle)
	var s := SESSION.new()
	var alone: bool = main.coop == null or not main.coop.active()
	tackle.dusk(float(main.env.night) if main.env else 0.0)
	sessions.append(s)
	s.start(self, p, spot, tackle, alone, note)
	_offers.erase(p)
	return true

# Her own ride waits beside her while she fishes, on the side from which nobody looks (k: where the camera is).
func leave_ride(mode: String, p: CharacterBody3D, dir: Vector3, k: float) -> Node3D:
	var n := Node3D.new()
	n.name = "FishingRide"
	if mode in ["bike", "ebike", "cargo_bike"]: n.add_child(preload("res://player/touring.gd").parked(mode, Color.TRANSPARENT, true, p.appearance))
	elif mode in ["longboard", "bmx", "scooter"]: p.NEW_RIDES.build(n, mode, p.deck_color(mode))
	else:
		var path: String = p.VEHICLE % mode if ResourceLoader.exists(p.VEHICLE % mode) else p.VEHICLE_V1 % mode
		if ResourceLoader.exists(path): n.add_child(load(path).instantiate())
	main.add_child(n)
	var side := dir.cross(Vector3.UP).normalized()
	n.rotation.y = atan2(-side.x, -side.z) + .22
	n.global_position = _room_for_ride(p, side * -k, dir)
	return n

func _room_for_ride(p: CharacterBody3D, side: Vector3, dir: Vector3) -> Vector3:
	var box := PhysicsShapeQueryParameters3D.new()
	box.shape = BoxShape3D.new()
	box.shape.size = Vector3(1.7, .8, .6)
	box.exclude = [p.get_rid()]
	var first := Vector3.INF
	for way in [side * 1.5 - dir * .55, side * 1.6 - dir * 1.7, side * 1.7 - dir * 2.9, side * -1.6 - dir * 3.2]:
		var at: Vector3 = p.global_position + way
		at.y = get_node("/root/Interact").ground_y(Vector2(at.x, at.z), p.global_position.y + 1.4, p)
		if first == Vector3.INF: first = at
		if absf(at.y - p.global_position.y) > .7 or water.wet(at): continue
		box.transform = Transform3D(Basis(side, Vector3.UP, side.cross(Vector3.UP)), at + Vector3.UP * .85)
		if p.get_world_3d().direct_space_state.intersect_shape(box, 1).is_empty(): return at
	return first

# --- what comes ----------------------------------------------------------------------------------------------------------------------------
func now(place: String) -> Dictionary:
	var weather := get_node_or_null("/root/Weather")
	return {"place": place, "band": BOOK.band(main.env.hour), "season": main.env.season, "rain": weather != null and str(weather.state) in ["rain", "thunderstorm"]}

# {fish} or {fish, sign}: the sign is one of the two great ones who only goes by.
func what_comes(s: RefCounted) -> Dictionary:
	var here := now(s.spot.place)
	var fish: Dictionary = book.pick(here, diary().seen, _last, int(diary().get("since", 0)))
	if catches() == 0: fish = book.by["redbreast_sunfish" if here.place in ["river", "falls"] else "bluegill"]      # the first one is an easy one, in his good vest
	if fish.is_empty(): fish = book.by.common_carp
	if bring != "":
		var asked: Dictionary = book.by.get(bring.trim_prefix("sign:"), {})
		if bring.begins_with("sign:"): return {"fish": fish, "sign": asked}
		return {"fish": asked}
	for great in book.data.great:
		if not great.where.has(here.place): continue
		if diary().seen.has(great.id):
			if randf() < .06: return {"fish": fish, "sign": great}
			continue
		if not _his_hour(great, here): continue
		var seen := int(diary().signs.get(great.id, 0))
		if seen >= 2 and randf() < .22 + .16 * seen: return {"fish": great}
		if seen == 0 or randf() < .45:
			diary().signs[great.id] = seen + 1
			return {"fish": fish, "sign": great}
	return {"fish": fish}

func _his_hour(great: Dictionary, here: Dictionary) -> bool:
	if great.id == "professor": return (catches() >= int(great.after) or int(diary().places.get("furman", 0)) >= 5) and (here.band != "day" or here.rain or catches() >= 24)
	return catches() >= int(great.after)

func sign_line(great: Dictionary) -> String:
	if diary().seen.has(great.id): return great.greets[0]
	return great.signs[clampi(int(diary().signs.get(great.id, 1)) - 1, 0, great.signs.size() - 1)]

func _one_of(which: String) -> String:
	if _lines[which].is_empty():
		_lines[which] = book.data[which].duplicate()
		_lines[which].shuffle()
	return _lines[which].pop_back()

func miss_line() -> String: return _one_of("misses")
func early_line() -> String: return _one_of("early")

# It is in her hands: into the book with it. Returns what the card says.
func caught(s: RefCounted, f: Dictionary) -> Dictionary:
	var book_ := diary()
	var old: Dictionary = book_.seen.get(f.id, {})
	var fresh := old.is_empty()
	var size := BOOK.measure(f)
	var here: String = s.spot.place
	var kept := {"n": int(old.get("n", 0)) + 1, "best": maxf(size, float(old.get("best", 0.0))), "at": old.get("at", _place(s.p)), "when": old.get("when", _moment())}
	book_.seen[f.id] = kept
	_last = f.id
	book_.last = f.id
	var card := {"name": f.name, "new": fresh, "under": f.get("title", ""), "size": "", "line": f.lines[0] if fresh or f.lines.size() < 2 else f.lines[1 + (kept.n % (f.lines.size() - 1))]}
	if not fresh and kept.n % 3 == 0: card.line = f.lines[0]
	if size > 0.0:
		card.size = BOOK.inches(size)
		if not fresh and size > float(old.get("best", 0.0)): card.size += ", your biggest yet"
	if f.kind == "finds":
		book_.since = 0
		if f.id == "message_bottle":
			var mail: Dictionary = book.data.bottles[int(book_.get("mail", 0)) % book.data.bottles.size()]
			book_.mail = int(book_.get("mail", 0)) + 1
			card.letter = mail.text
			card.line = card.line if fresh else ""
	else:
		book_.total = catches() + 1
		book_.since = int(book_.get("since", 0)) + 1
		book_.places[here] = int(book_.places.get(here, 0)) + 1
	_flag("goes_fishing")
	if f.kind == "great": _flag("fish_" + str(f.id))
	_keep()
	_talk = minf(_talk, 1.2)
	return card

func _place(p: Node3D) -> String:
	var ix := get_node_or_null("/root/Interact")
	return ix.explore.place_name(p.global_position) if ix and ix.explore else ""

func _moment() -> String:
	return "%s %s" % [main.env.season, {"dawn": "morning", "day": "morning" if main.env.hour < 12.0 else "afternoon", "dusk": "evening", "night": "night"}[BOOK.band(main.env.hour)]]

# --- the neighbors ----------------------------------------------------------------------------------------------------------------------------
# Whoever stands close by has one thing to say about it, in between and not while something pulls.
func _remarks(dt: float):
	_talk -= dt
	if _talk > 0.0: return
	_talk = 1.0
	var c: Node = main.content
	if c == null or c.friends == null or not is_instance_valid(c.friends.hellos): return
	for s in sessions:
		if s.step not in [SESSION.WAIT, SESSION.SHOW, SESSION.READY] or s.words != "" and s.step == SESSION.WAIT: continue
		for row in book.data.neighbors:
			var n: Node3D = c.npcs.get(row.id)
			if n == null or _said.has(row.id) or not n.visible or n.get_meta("talking", false) or n.global_position.distance_to(s.p.global_position) > TALK_M: continue
			if row.when == "catch" and s.step != SESSION.SHOW: continue
			if row.when == "wait" and s.step == SESSION.SHOW: continue
			_said[row.id] = true
			_talk = TALK_S
			c.friends.hellos.say(row.id, row.line)
			return
