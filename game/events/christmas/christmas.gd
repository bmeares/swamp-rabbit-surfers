extends Node
# Christmas in Greenville, by the real calendar. From December 24 to January 1 a present stands at her cottage door on every
# new day, and what she did not open yet still waits there until January 6 (porch.gd, present.gd). What stays afterwards hangs
# on her porch (keepsakes.gd). On December evenings Santa's float waits at Court Square (santa.gd).
# Child of the Events autoload; main.gd asks it for the line with the key and tells it of the key.
# In the save: "christmas" {opened: {"2026": ["12-24", ...]}, given: [gifts], letters: [read ones, the oldest first],
# santa: she has his garland and his bells, santa_told: the winter in which the game has mentioned him,
# asked: the winter in which it has asked whether winter should come to her town, too}.
const CALENDAR = preload("res://events/christmas/calendar.gd")
const PORCH = preload("res://events/christmas/porch.gd")
const KEEPSAKES = preload("res://events/christmas/keepsakes.gd")
const GIFTS = preload("res://events/christmas/gifts.gd")
const SANTA = preload("res://events/christmas/santa.gd")
const LETTERS := "res://events/christmas/presents.json"
const BELLS := "res://assets/audio/parade/parade_sting_bells.ogg"
const EVENING := [16.0, 22.5]     # the hours in which Santa's float is out
const FROM := 330.0               # m: closer than this to Court Square, it stands there
const VEIL = preload("res://content/veil.gd")
const P = preload("res://ui/palette.gd")

var ev: Node
var home: Node
var porch: Node3D
var keepsakes: Node3D
var santa: Node3D
var _square := Vector3.INF         # Court Square
var _closed := false
var _asked := -1                   # the day for which _taken is known: a festival has Main Street on it
var _taken := false
var _fresh := 0.0                  # s since she came into the town: what stands there then has always stood there
var _steam: StandardMaterial3D
var letters: Array = []
var _waiting: Array = []          # day numbers, 0 = December 24
var _told := ""
var _look_in := 0.0
var _guests: Array = []           # {rider, member}: the other players who stand by the presents
var _signs: Control               # the sheet for the present and the red hat, over the other signs of the map

func _ready():
	name = "Christmas"
	process_mode = PROCESS_MODE_PAUSABLE
	letters = JSON.parse_string(FileAccess.get_file_as_string(LETTERS)).letters
	GIFTS.learn()

func _process(dt: float):
	for g in _guests: _ask_guest(g)
	_look_in -= dt
	if _look_in > 0.0: return
	_look_in = .25
	look()

# --- the save -----------------------------------------------------------------------------------------------------------
func book() -> Dictionary:
	var s: Dictionary = home.st()
	if not s.get("christmas") is Dictionary: s.christmas = {}
	var b: Dictionary = s.christmas
	if not b.get("opened") is Dictionary: b.opened = {}
	for part in ["given", "letters"]:
		if not b.get(part) is Array: b[part] = []
	return b

func _still_closed(today: Dictionary) -> Array:
	var done = book().opened.get(CALENDAR.winter(today), [])
	return range(CALENDAR.brought(today)).filter(func(i): return CALENDAR.DAYS[i] not in done)

# --- four times a second --------------------------------------------------------------------------------------------------
func look():
	_guests.clear()
	var main: Node = ev.main()
	var place: Node = main.get_node_or_null("Home") if main else null
	if place == null or main.me() == null or main.begin_pending or main.env == null:
		_waiting = []
		_fresh = 0.0
		_send_home()
		return
	_fresh += .25
	if home != place:
		home = place
		_told = ""
		for l in letters:              # so that they can be read again at the mailbox
			home.letters.append({"id": l.id, "from": l.from, "from_name": l.from_name, "title": l.title,
				"text": "%s\n\n%s%s" % [l.text, l.sign, "\n\n" + str(l.ps) if l.has("ps") else ""]})
	var today := CALENDAR.today()
	_snow(today)
	_waiting = _still_closed(today) if home.has_key() else []
	if not is_instance_valid(_signs) and main.map: _lay_signs(main.map)
	if "bobble_hat" in book().given: GIFTS.shelve_hat(main.lifestyle)
	if book().get("santa", false): GIFTS.shelve_garland(main.lifestyle)
	_keep_santa(today, main)
	_offer_winter(today, main)
	if home.inside or not is_instance_valid(home.exterior) or not home.exterior.visible:
		_tell(today)
		return
	var night := float(main.env.night)
	var riders: Array = main.local_riders()
	_keep_presents(night)
	_keep_keepsakes(today, night, riders)
	_tell(today)
	if is_instance_valid(porch): _see_guests(porch)

func _keep_presents(night: float):
	if _waiting.is_empty() and not (is_instance_valid(porch) and porch.busy()):
		if is_instance_valid(porch): porch.queue_free()
		return
	if not is_instance_valid(porch) or porch.is_queued_for_deletion():
		porch = PORCH.new()
		porch.home = home
		porch.yard = self
		home.exterior.add_child(porch)
	porch.stand(_waiting)
	porch.light(night)

func _keep_keepsakes(today: Dictionary, night: float, riders: Array):
	var given: Array = book().given
	var bells_too: bool = book().get("santa", false)
	if "bird_feeder" not in given and "paper_star" not in given and not bells_too: return
	if not is_instance_valid(keepsakes):
		keepsakes = KEEPSAKES.new()
		keepsakes.home = home
		home.exterior.add_child(keepsakes)
	keepsakes.hang("bird_feeder" in given, "paper_star" in given and (CALENDAR.season(today) or int(ev.date().month) == 12), bells_too)
	keepsakes.look(night, riders)

# One line when the game starts on such a day, and when midnight brings another.
func _tell(today: Dictionary):
	if _waiting.is_empty(): return
	var key := "%s %d" % [CALENDAR.winter(today), CALENDAR.brought(today)]
	if key == _told: return
	_told = key
	var n := _waiting.size()
	home._toasts.append([CALENDAR.words("%02d-%02d" % [today.month, today.day]), "A present at your door" if n == 1 else "%d presents at your door" % n,
		"Somebody left it on your porch in the night." if n == 1 else "They are waiting on your porch, by the lantern."])

# The first quiet snow: from the late afternoon of December 24 into the next morning, by the calendar of the game. On the real
# December 24 it also comes to a game that is in another week of winter. Weather somebody has set by hand stays as it is.
func _snow(today: Dictionary):
	var w := get_node_or_null("/root/Weather")
	if w == null or w.remote or w.forced != null: return
	var d: Dictionary = ev.date()
	var eve: bool = (d.month == 12 and d.day == 24) or (today.month == 12 and today.day == 24 and w.now_season() == "winter")
	if not eve and not (d.month == 12 and d.day == 25): return
	w.planned(w.now_hour())             # the plan for this day is made
	for part in w._plan:
		if part.size() > 2: return
	w._plan = [[0.0, "clear"], [14.0, "overcast"], [16.6, "snow", "christmas"]] if eve else [[0.0, "snow", "christmas"], [8.5, "overcast"], [11.5, "clear"]]

# --- winter for a town that is still in another season ----------------------------------------------------------------------------
# The story keeps its own calendar. When its last chapter is done, and in Free Play, the real one may come in.
func _roams(main: Node) -> bool:
	return main.free_play() or (main.content != null and main.content.story_complete())

# Asked once a winter, in a quiet moment between December 20 and New Year's Eve: from January on there are no lights and no Santa.
func _offer_winter(today: Dictionary, main: Node):
	var winter := CALENDAR.winter(today)
	if _fresh < 6.0 or main.env.season == "winter" or book().get("asked", "") == winter or not _roams(main): return
	if today.month != 12 or today.day < 20: return
	if CALENDAR.pretend == "" and get_tree().get_script(): return      # a test plays the game: nobody is there to answer
	if home.inside or main.lifestyle.inside or not home._quiet() or home._notice_up() or not main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer: return
	if is_instance_valid(main.lifestyle.panel) or main.world_missions.tracked_id() != "" or main.busy(main.multiplayer.get_unique_id()): return
	book().asked = winter
	var life: Node = main.lifestyle
	life.show_panel("It's Christmas" if today.month == 12 and today.day in [24, 25, 26] else "The year is almost over",
		"In your town it is still %s. Should winter come here, too? The lights will be up on Main Street, and in the evening Santa waits at Court Square.\n\nYou can pick another season any time in the pause menu." % main.env.season)
	var warming := {"textures": [], "accepted": false}
	_warm_winter(main.get_node_or_null("World"), life.panel, warming)
	life.button("Yes, let it be winter", func():
		warming.accepted = true
		life.close_panel()
		var change := func():
			bring_winter(today)
			warming.accepted = false
			warming.textures.clear()
		if not VEIL.over(life.layer, change): change.call())
	life.panel.close.text = "Not now"

# Read the bare branches while the invitation is open. Bound requests to two
# at a time, finish outstanding loads even on decline, and hold references
# through the fade. An immediate Yes still works without waiting on a queue.
func _warm_winter(world: Node, panel: Node, warming: Dictionary):
	if world == null or not world.get("foliage_mats") is Dictionary: return
	var queue: Array[String] = []
	var pending: Array[String] = []
	for key: String in world.foliage_mats:
		if not key.begins_with("impostor:"): continue
		var js := preload("res://world/canopy.gd").imp_json(key.trim_prefix("impostor:"), "winter")
		if not js.ends_with("_winter_impostor.json"): continue
		for suffix in [".png", "_normal.png"]:
			var path := TexAlias.of(js.get_basename() + suffix)
			if path not in queue and ResourceLoader.exists(path) and not ResourceLoader.has_cached(path):
				queue.append(path)
	while not queue.is_empty() or not pending.is_empty():
		if not is_instance_valid(panel) and not warming.accepted: queue.clear()
		while pending.size() < 2 and not queue.is_empty():
			var path: String = queue.pop_front()
			if ResourceLoader.load_threaded_request(path, "Texture2D") == OK: pending.append(path)
		for path in pending.duplicate():
			var status := ResourceLoader.load_threaded_get_status(path)
			if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS: continue
			pending.erase(path)
			if status == ResourceLoader.THREAD_LOAD_LOADED:
				warming.textures.append(ResourceLoader.load_threaded_get(path))
		await get_tree().process_frame

# Today's date, late in the afternoon, when the lights come on. The days of her game are counted on as before: only the date
# of the first of them moves.
func bring_winter(today: Dictionary):
	var main: Node = ev.main()
	var e: Node = main.env
	if e.hour > EVENING[1]: e.day += 1
	if e.hour < EVENING[0] or e.hour > EVENING[1]: e.set_hour(EVENING[0])
	var noon := Time.get_unix_time_from_datetime_dict({"year": today.year, "month": today.month, "day": today.day, "hour": 12, "minute": 0, "second": 0})
	var first := Time.get_datetime_dict_from_unix_time(noon - e.day * 86400)
	for part in ["year", "month", "day"]: main.save["calendar_" + part] = int(first[part])
	ev.release_story_festival()          # the one Knox opened belongs to the fall
	ev.use_calendar(first.month, first.year, first.day)
	main.set_season("winter")

# --- Santa's float ---------------------------------------------------------------------------------------------------------------
# It is built while she is still far away, and gone when she is far away again. Whoever is there already sees him arrive.
func _scheduled(today: Dictionary, main: Node) -> bool:
	var hour := float(main.env.hour)
	return hour >= EVENING[0] and hour < EVENING[1] and CALENDAR.december(today, ev.date(), _roams(main)) \
		and not _festival_on_main() and main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer

# The same starting point for the float, the map and directions, even before the street streams in.
func _court_square() -> Vector3:
	if _square == Vector3.INF:
		var path: PackedVector2Array = ev.main_st_path(["McBee Avenue", "falls_park"])
		if path.size() < 2: return Vector3.INF
		var at: Vector2 = ev.path_at(path, SANTA.START)[0]
		_square = Vector3(at.x, 0, at.y)
	return _square

func ride_start() -> Vector3:
	if is_instance_valid(santa) and santa.busy(): return Vector3.INF
	if not _scheduled(CALENDAR.today(), ev.main()): return Vector3.INF
	var square := _court_square()
	return ev.ground(Vector2(square.x, square.z)) if square.is_finite() else Vector3.INF

func _keep_santa(today: Dictionary, main: Node):
	var out := _scheduled(today, main)
	if not out and not is_instance_valid(santa):
		_open_street()
		return
	var riders: Array = main.local_riders()
	if is_instance_valid(santa):
		var near := INF
		for r: Node3D in riders: near = minf(near, r.global_position.distance_to(santa.global_position))
		if (near > 95.0 and (not out or santa.done())) or near > FROM + 60.0: _send_home()
		else:
			if santa.busy(): book().santa_told = CALENDAR.winter(today)      # she has found him by herself
			santa.look(riders, float(main.env.night))
			_see_guests(santa)
		return
	if not _court_square().is_finite(): return
	var close := INF
	for r: Node3D in riders: close = minf(close, Vector2(r.global_position.x, r.global_position.z).distance_to(Vector2(_square.x, _square.z)))
	if close > 60.0: _mention(today)
	if close > FROM:
		_open_street()
		return
	_close_street()
	var ready := true
	for part: String in SANTA.PARTS:
		var path: String = SANTA.ART + part + ".res"
		if ResourceLoader.has_cached(path): continue
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE: ResourceLoader.load_threaded_request(path)
		ready = ready and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED
	if not ready: return
	santa = SANTA.new()
	santa.christmas = self
	santa.setup(SANTA.START if close > 80.0 or _fresh < 8.0 else SANTA.COME)
	main.add_child(santa)

# The big parade and the street festivals have Main Street for themselves, the whole day.
func _festival_on_main() -> bool:
	for id: String in ev.active:
		if ev.defs[id].get("road_closed", false): return true
	var day: int = ev.now_day()
	if day != _asked:
		_asked = day
		_taken = ev.order.any(func(id): return ev.defs[id].get("road_closed", false) and ev.day_match(ev.defs[id].when, day))
	return _taken or not ev.story_held().is_empty()

func _send_home():
	if is_instance_valid(santa): santa.queue_free()
	santa = null

# Main Street belongs to the people on foot and on bicycles as long as he is out. The cars on it drive out by themselves.
func _close_street():
	if _closed: return
	_closed = true
	var path: PackedVector2Array = ev.main_st_path(["McBee Avenue", "falls_park"])
	ev.hold_closure("santa", path, "holiday_lights")
	if _fresh > 8.0: ev._instant_until = 0
	ev.refresh()

func _open_street():
	if not _closed: return
	_closed = false
	ev.release_closure("santa")
	ev.refresh()

# events.gd: the lights on Main Street burn with him, whatever month the game is in.
func lights() -> bool:
	return _closed

func _mention(today: Dictionary):
	var b := book()
	var winter := CALENDAR.winter(today)
	if b.get("santa_told", "") == winter or _fresh < 20.0 or not home.has_key(): return
	b.santa_told = winter
	home._toasts.append(["Tonight on Main Street", "Santa is at Court Square", "He rides down to the river and would like company. Look for the red hat on the map."])

# What he gave her: the garland is on her bicycle from now on, the bells hang by her door.
func keep_garland():
	book().santa = true
	GIFTS.give_garland(home)
	home._toasts.append(["From Santa", "Bicycle Garland and Door Bells", "The garland is on your bike. The bells hang by your door."])
	home.commit("")

func steam() -> StandardMaterial3D:
	if _steam == null:
		_steam = StandardMaterial3D.new()
		_steam.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_steam.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_steam.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var soft := GradientTexture2D.new()
		soft.width = 32
		soft.height = 32
		soft.fill = GradientTexture2D.FILL_RADIAL
		soft.fill_from = Vector2(.5, .5)
		soft.fill_to = Vector2(1.0, .5)
		soft.gradient = Gradient.new()
		soft.gradient.colors = PackedColorArray([Color(1, 1, 1, .34), Color(1, 1, 1, 0)])
		_steam.albedo_texture = soft
	return _steam

# --- the key ---------------------------------------------------------------------------------------------------------------------
func prompt(p: Node3D) -> String:
	var line: String = porch.words(p) if is_instance_valid(porch) and home and not home.inside else ""
	return line if line != "" or not is_instance_valid(santa) else santa.words(p)

func use(p: Node3D) -> bool:
	return (is_instance_valid(porch) and home and not home.inside and porch.use(p)) or (is_instance_valid(santa) and santa.use(p))

# The other players on this screen: the ones who stand by the presents, or by the float.
func _see_guests(place: Node3D):
	var main: Node = ev.main()
	if main.coop == null: return
	for m: Dictionary in main.coop.members:
		if is_instance_valid(m.rider) and (place.words(m.rider) != "" or (place == santa and santa.busy())): _guests.append({"member": m, "place": place})

func _ask_guest(g: Dictionary):
	var m: Dictionary = g.member
	if not is_instance_valid(m.rider) or not is_instance_valid(g.place): return
	var say: String = g.place.words(m.rider)
	if say != "":
		m.note = say.replace("F: ", "X: ")
		m.note_t = .3
	if not ControllerUI.blocks_gameplay() and m.rider._ijp("use"): g.place.use(m.rider)

# What is in this one: first the gifts she does not have yet, then cookies; a letter comes back only when all have been read.
func _choose(day: int) -> Dictionary:
	var b := book()
	for l in letters:
		if l.has("gift") and l.gift not in b.given and GIFTS.wanted(home, l.gift): return l
	var late: bool = day >= CALENDAR.DAYS.size() - 2        # New Year's Eve and New Year's Day
	var cookies := letters.filter(func(l): return l.has("cookie") and l.id not in b.letters)
	for l in cookies:
		if l.get("new_year", false) == late: return l
	if not cookies.is_empty(): return cookies[0]
	for id in b.letters:
		for l in letters:
			if l.id == id and l.has("cookie"): return l
	return letters[-1]

# The box is open: it is hers, and the letter goes to the others in the mailbox.
func take(day: int) -> Dictionary:
	var l := _choose(day)
	var b := book()
	var winter := CALENDAR.winter(CALENDAR.today())
	if not b.opened.get(winter) is Array: b.opened[winter] = []
	b.opened[winter].append(CALENDAR.DAYS[day])
	if l.has("gift"):
		b.given.append(l.gift)
		GIFTS.give(home, l.gift)
	b.letters.erase(l.id)
	b.letters.append(l.id)
	var last := 0
	for note in home.mail().values(): last = maxi(last, int(note.get("n", 0)))
	home.mail()[l.id] = {"read": true, "n": last + 1}
	home.commit("")
	return l

func bells(at: Vector3, db := -15.0):
	sound(BELLS, at, db)

func sound(path: String, at: Vector3, db: float):
	var a := AudioStreamPlayer3D.new()
	a.stream = load(path)
	a.volume_db = db
	a.unit_size = 8.0
	a.max_distance = 70.0
	if AudioServer.get_bus_index("SFX") >= 0: a.bus = &"SFX"
	add_child(a)
	a.global_position = at
	a.finished.connect(a.queue_free)
	a.play()

# The part of the screen that belongs to this rider.
func room_of(p: Node3D) -> Rect2:
	var coop = ev.main().get("coop")
	if coop and coop.split_active():
		if p == ev.main().me(): return coop.p1_view().rect
		for m: Dictionary in coop.members:
			if m.rider == p and m.get("view") is Dictionary and is_instance_valid(m.view.get("box")): return Rect2(m.view.box.position, m.view.box.size)
	return get_viewport().get_visible_rect()

# --- the map ---------------------------------------------------------------------------------------------------------------------
# The map puts every new sheet under the older ones: this one goes back on top, under the panels.
func _lay_signs(map: Control):
	_signs = ev.MapOverlay.new()
	_signs.painter = _paint_map
	map.add_child(_signs)
	(func(): if is_instance_valid(_signs): map.move_child(_signs, map.panel.get_index() - 1)).call_deferred()

# A small wrapped box over her house, while one waits, and Santa's hat where his float is.
func _paint_map(o: Control):
	if home == null: return
	var map: Control = o.get_parent()
	if santa_out(): _paint_hat(o, map.to_map(Vector2(santa.global_position.x, santa.global_position.z) if is_instance_valid(santa) else Vector2(_square.x, _square.z)))
	if _waiting.is_empty(): return
	var door: Vector3 = home.door_world()
	var at: Vector2 = map.to_map(Vector2(door.x, door.z)) + Vector2(0, -34)
	o.draw_circle(at, 17.0, P.PAPER, true, -1, true)
	o.draw_rect(Rect2(at + Vector2(-9, -5), Vector2(18, 14)), Color("b3262b"))
	o.draw_rect(Rect2(at + Vector2(-10.5, -7), Vector2(21, 5)), Color("c8322e"))
	o.draw_rect(Rect2(at + Vector2(-2, -7), Vector2(4, 16)), P.PAPER)
	for side in [-1.0, 1.0]: o.draw_arc(at + Vector2(side * 4.2, -9.5), 3.4, 0, TAU, 14, Color("c8322e"), 2.4, true)

func santa_out() -> bool:
	if is_instance_valid(santa): return true
	return _square != Vector3.INF and _scheduled(CALENDAR.today(), ev.main())

func _paint_hat(o: Control, at: Vector2):
	o.draw_circle(at, 17.0, P.PAPER, true, -1, true)
	o.draw_colored_polygon(PackedVector2Array([at + Vector2(-8.5, 4), at + Vector2(-5, -5), at + Vector2(1, -9.5), at + Vector2(8, -7), at + Vector2(11, -1), at + Vector2(6, -3.5), at + Vector2(8.5, 4)]), Color("b3262b"))
	o.draw_line(at + Vector2(-8.5, 5.5), at + Vector2(8.5, 5.5), Color("d8cfbd"), 6.0, true)
	o.draw_line(at + Vector2(-8.5, 5), at + Vector2(8.5, 5), Color.WHITE, 4.6, true)
	o.draw_circle(at + Vector2(11, .5), 3.4, Color("d8cfbd"), true, -1, true)
	o.draw_circle(at + Vector2(11, 0), 3.0, Color.WHITE, true, -1, true)
