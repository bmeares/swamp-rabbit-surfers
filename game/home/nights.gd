extends Node
# A night at home. She closes her eyes, the lamps go out, the sky turns behind the windows and the sun comes in. The first
# start of a new real day begins the same way: in her own bed, with the flag up on the mailbox. Nobody ever has to sleep;
# it is here because it is nice. home/at_home.gd puts her into the bed, home/letters.gd writes the letter.
const FACE = preload("res://home/face.gd")
const SOUNDS = preload("res://home/sounds.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const LIGHTS_OUT := 1.7                  # s, from closing her eyes until the sky begins to move
const NIGHT := 4.8
const DAWN := 3.4                        # the short piece of night before a new day's first start
const STRETCH := 2.6
const EARLY := 1.7                       # h before sunrise, where that piece begins
const SUN := 5.0                         # degrees: the sun is over the roofs and in her window
const BIRDS := {.15: "bird_cardinal", 1.5: "bird_wren", 3.1: "bird_robin"}   # s after sunrise

var home: Node
var asleep := false                      # her eyes are closed: no button does anything but hurry the night along
var _part := ""                          # "", "out", "night", "up"
var _t := 0.0
var _secs := NIGHT
var _from := 0.0                         # the clock, in hours since the first day
var _to := 0.0
var _hurry := false
var _said := false
var _sung := 0.0
var starting := false                   # a session is loading, its first frame is still to come
var _new_game := false
var _on_porch := false                   # and it will begin at home

func _ready():
	name = "Nights"
	_prepare()

# --- the clock ---------------------------------------------------------------------------------------------------------------
func now() -> float:
	return home.main.env.day * 24.0 + home.main.env.hour

func _next_sunrise(after: float) -> float:
	var hour := 5.0
	while hour < 10.0 and home.main.env.solar(hour).x < SUN: hour += .1
	var at := floorf(after / 24.0) * 24.0 + hour
	return at if at > after + 1.0 else at + 24.0

func _set_clock(hours: float):
	var env: Node3D = home.main.env
	env.day = int(floorf(hours / 24.0))
	env.hour = fposmod(hours, 24.0)
	env._update()

# Six in the morning is when a day begins here: the beds bloom, however the night went by.
func morning_count() -> int:
	return floori((now() - 6.0) / 24.0)

# The clock belongs to whoever hosts. A visitor still gets a good nap.
func _my_clock() -> bool:
	return home.multiplayer.is_server()

# --- falling asleep and waking ------------------------------------------------------------------------------------------------
func sleep():
	if asleep or _part != "" or home.main.me() == null: return
	_from = now()
	_to = _next_sunrise(_from)
	_secs = NIGHT
	home.main.msg = ""
	_go("out")
	asleep = true

func _go(part: String):
	_part = part
	_t = 0.0

# Nobody else in the world, no chapter, no errand and no party: then a new real day may begin in her bed.
func _may_begin_at_home() -> bool:
	var main: Node = home.main
	if not home.has_key() or home.owned_n("bed") == 0 or home.placed_n("bed") == 0: return false
	if main.get("party_session") == true or get_tree().has_meta("party_pending"): return false
	if not main.multiplayer.multiplayer_peer is OfflineMultiplayerPeer: return false
	if main.cutscenes and main.cutscenes.active(): return false
	if main.lifestyle == null or main.lifestyle.inside or main.content == null or main.world_missions == null: return false
	if not main.free_play() and main.content.story_mission_active(): return false
	return str(main.world_missions.tracked_id()) == ""

func _today() -> String:
	return Time.get_date_string_from_system()

# While the game loads, before the rider is placed: the day begins on her own porch, so the right streets load around her.
func _prepare():
	starting = true
	_new_game = bool(home.main.save.get("new_slot", false))
	_on_porch = false
	if _new_game or str(home.state().get("day", "")) == _today() or not _may_begin_at_home(): return
	var porch: Vector3 = home.door_out().origin
	var ground: Vector3 = home.main.ground(Vector2(porch.x, porch.z), false, false)
	if not ground.is_finite(): return
	home.main.save.position = [porch.x, ground.y + home.FL + .3, porch.z]
	_on_porch = true

func _begin_day():
	var h: Dictionary = home.state()
	if str(h.get("day", "")) == _today(): return
	h.day = _today()
	if _new_game: return                 # its first day anyway
	home.post.deliver()
	if not _on_porch or not _may_begin_at_home() or not is_instance_valid(home.exterior):
		home.new_morning()
		home._mail_in = 40               # she is somewhere else and busy: a word about the letter comes a little later
		home.commit("")
		return
	_to = _next_sunrise(now() - .5)
	_from = _to - EARLY
	_set_clock(_from)
	home._fade.visible = true
	home._fade.color.a = 1.0
	home.enter_home(true)
	if not home.living.tuck_in(home.main.me()):
		_set_clock(_to)
		_finish_night()
		home._fade_to(0.0, .5)
		return
	home.main.msg = ""
	home.room.lamps = 0.0
	home._lamp_tune()
	_faces("asleep")
	_secs = DAWN
	_go("night")
	_t = -1.3
	asleep = true
	home._fade_to(0.0, 1.4)

# The day has changed: flowers, vase and whoever wants to know the time.
func _finish_night():
	home.main.env.changed.emit()
	home.new_morning()
	home.main.save_time()

func _process(dt: float):
	if home.main.begin_pending:
		if not starting: _prepare()
		return
	if starting and home.main.me() and home.main.env:
		starting = false
		_begin_day()
	if _part == "": return
	if not home.inside or not is_instance_valid(home.room):
		break_off()
		return
	_t += dt * (4.0 if _hurry and _part != "up" else 1.0)
	match _part:
		"out": _lights_out()
		"night": _pass()
		"up": _wake()

func _lights_out():
	if _t > .5 and not _said:
		_said = true
		_faces("asleep")
	if _t > .9 and home.room.lamps == 1.0: SOUNDS.play(self, "switch", -9.0)
	home.room.lamps = 1.0 - smoothstep(.9, 1.35, _t)
	if _t < LIGHTS_OUT: return
	_said = false
	_go("night")

func _pass():
	var u := clampf(_t / _secs, 0.0, 1.0)
	var calm := FEEL.reduce_motion()
	if _my_clock():
		if calm: _set_clock(_from if u < .5 else _to)
		else: _set_clock(lerpf(_from, _to, u * u * (3.0 - 2.0 * u)))
	if _secs == NIGHT:   # the deepest hour is a little darker still
		home._fade.visible = true
		home._fade.color.a = sin(u * PI) * (.94 if calm else .38)
	if u < 1.0: return
	if _secs == NIGHT: home._fade.visible = false
	if _my_clock(): _finish_night()
	_sung = 0.0
	_go("up")

func _wake():
	for at: float in BIRDS:
		if _t >= at and _sung < at:
			_sung = at
			var audio := get_node_or_null("/root/Audio")
			if audio: audio.play_event(BIRDS[at], null, -5.0)
	home.room.lamps = smoothstep(1.4, 4.6, _t)
	if asleep and _t >= .8:
		asleep = false
		_hurry = false
		_faces("")
		for s in _in_bed():
			s.words = "F: Get up"
			if s.phase == "on": s.p.hold_clip = "home/stretch"
		home.main.msg = _good_morning()
		home.hints.wake()
	if _t >= .8 + STRETCH and not _said:
		_said = true
		for s in _in_bed():
			if s.phase == "on" and s.p.hold_clip == "home/stretch": s.p.hold_clip = "home/bed"
	if _t < 4.7: return
	home.room.lamps = 1.0
	_said = false
	_part = ""

# A new real day while the game is open: midnight has passed, or the Steam Deck slept with it and wakes up tomorrow. The mail
# has come as well, wherever she is.
func turn_page() -> bool:
	var h: Dictionary = home.state()
	if str(h.get("day", "")) == _today(): return false
	h.day = _today()
	home.post.deliver()
	home.commit("")
	return true

func _good_morning() -> String:
	turn_page()
	if not _my_clock(): return "That was a good nap. Only your host can make it morning."
	return "Good morning. The flag is up on your mailbox." if home.unread_n() > 0 else "Good morning."

func _in_bed() -> Array:
	return home.living.staying.values().filter(func(s): return s.spot.kind == "bed" and is_instance_valid(s.p))

func _faces(mood: String):
	for s in _in_bed(): FACE.wear(s.p, mood)

# She was taken out of the room in the middle of the night: everything is simply on again.
func break_off():
	if _part == "": return
	if _part == "night": home._fade.visible = false
	_part = ""
	asleep = false
	_hurry = false
	_said = false
	if is_instance_valid(home.room): home.room.lamps = 1.0

# A press while she sleeps hurries the night along.
func _input(e: InputEvent):
	if not asleep or ControllerUI.blocks_gameplay(): return
	for action in ["use", "jump", "gear"]:
		if e.is_action_pressed(action):
			_hurry = true
			get_viewport().set_input_as_handled()
			return
