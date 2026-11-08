# On-screen controls for phones and tablets (only when a touch screen is present, the mobile export, or
# `-- --touch`): a floating left joystick (move), a right-half drag area (camera look), and round thumb
# buttons laid out inside the display safe area: Use / Jump / Sprint / Wheels in an arc at the bottom right,
# Map / Photo / Pause as small chips at the top right. Every control presses the same InputMap actions the
# keyboard does (move_forward / move_back / move_left / move_right with the stick's strength, use, jump, sprint,
# cycle_mode, map, photo, pause), so game code is unchanged. Look drags accumulate in `look` (design px) for
# the rider camera (player.gd takes it with take_look() and clamps the pitch).
#
# Real multitouch: InputEventScreenTouch / ScreenDrag indices, read in _unhandled_input so GUI controls
# (dialogue choices, shop buttons, the map) always win a touch over the stick / look area.
#
# Sign convention (the one the keyboard uses): screen up = stick y < 0 = move_forward, screen down = move_back,
# left = move_left, right = move_right. player.gd: throttle = get_axis("move_back", "move_forward").
extends Control

const MENUS = preload("res://ui/menus.gd")
const HUD_SCRIPT = "res://ui/hud.gd"
const STICK_R := 64.0        # joystick travel radius (design px, 1280x720 canvas)
const KNOB_R := 27.0
const DEAD := 0.14           # stick dead zone (fraction of STICK_R)
const LOOK_GAIN := 1.0
const SETTINGS := "user://settings.json"
const LOOK_DEFAULT := 0.35

static var look := Vector2.ZERO   # accumulated look drag, design px; the camera consumes it
static var present := false       # touch controls are up (the camera ignores emulated mouse drags then)

static func look_sensitivity() -> float:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else {}
	return clampf(float(data.get("touch_look_sensitivity", LOOK_DEFAULT)), 0.25, 2.0) if data is Dictionary else LOOK_DEFAULT

static func set_look_sensitivity(value: float) -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(SETTINGS)) if FileAccess.file_exists(SETTINGS) else {}
	if not data is Dictionary:
		data = {}
	data.touch_look_sensitivity = clampf(value, 0.25, 2.0)
	var file := FileAccess.open(SETTINGS, FileAccess.WRITE)
	if file: file.store_string(JSON.stringify(data))

static func take_look() -> Vector2:
	var l := look
	look = Vector2.ZERO
	return l

# Wanted on this device: a touch screen, the mobile export, or forced (--touch, render stills).
static func wanted() -> bool:
	return OS.has_feature("mobile") or "--touch" in OS.get_cmdline_user_args()

var stick_touch := -1
var stick_home := Vector2.ZERO    # resting centre (bottom left of the safe area)
var stick_c := Vector2.ZERO       # current centre (floats to where the thumb lands)
var stick_v := Vector2.ZERO       # -1..1, y down
var look_touch := -1
var look_last := Vector2.ZERO
var buttons := []                 # [{name, action, icon, c: Vector2, r, touch, t}]
var insets := [0.0, 0.0, 0.0, 0.0]  # safe-area left, top, right, bottom (design px)

func _init():
	name = "TouchControls"
	if not InputMap.has_action("jet_down"):
		InputMap.add_action("jet_down")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for b in [["use", "use", "tap", 44.0], ["jump", "jump", "jump", 36.0], ["sprint", "sprint", "sprint", 36.0],
			["mode", "cycle_mode", "wheels", 29.0], ["map", "map", "map", 25.0], ["photo", "photo", "photo", 25.0], ["pause", "pause", "pause", 25.0],
			["bell", "bell", "bell", 29.0], ["hammock", "hammock", "hammock", 25.0], ["trick", "trick", "trick", 27.0], ["actions", "read_book", "actions", 25.0], ["view", "toggle_view", "view", 25.0]]:  # descent is separate from look and horizontal movement
		buttons.append({"name": b[0], "action": b[1], "icon": b[2], "r": b[3], "c": Vector2.ZERO, "touch": -1, "t": 0.0})

func _ready():
	present = true
	_layout()
	get_viewport().size_changed.connect(_layout)

func _exit_tree():
	present = false
	_release_all()

func button(n: String) -> Dictionary:
	for b in buttons:
		if b.name == n:
			return b
	return {}

func _layout():
	insets = load(HUD_SCRIPT).safe_insets(get_viewport())
	var s := get_viewport_rect().size
	var l: float = insets[0] + 24.0
	var r: float = s.x - insets[2] - 24.0
	var t: float = insets[1] + 18.0
	var b: float = s.y - insets[3] - 22.0
	stick_home = Vector2(l + STICK_R + 30.0, b - STICK_R - 26.0)
	# bottom-right thumb arc around Use
	var use := Vector2(r - 58.0, b - 60.0)
	button("use").c = use
	button("jump").c = use + Vector2(-104.0, 14.0)
	button("sprint").c = use + Vector2(-82.0, -84.0)
	button("mode").c = use + Vector2(4.0, -106.0)
	button("bell").c = use + Vector2(-178.0, -34.0)
	button("hammock").c = use + Vector2(-140.0, -118.0)
	button("trick").c = use + Vector2(-172.0, -108.0)
	# top-right chips: map, photo, pause (pause in the corner)
	button("pause").c = Vector2(r - 26.0, t + 26.0)
	button("photo").c = Vector2(r - 26.0 - 62.0, t + 26.0)
	button("map").c = Vector2(r - 26.0 - 124.0, t + 26.0)
	button("actions").c = Vector2(r - 26.0 - 186.0, t + 26.0)
	button("view").c = Vector2(r - 26.0 - 248.0, t + 26.0)
	var host := get_node_or_null("/root/Main")
	var party := host.get_node_or_null("Party") if host else null
	if party and party.engaged():
		var kind: String = str(party.state.get("kind", ""))
		if kind in ["trail_sprint", "soccer", "baseball", "market_relay", "manhunt"]:
			if s.x < 650.0:
				stick_home = Vector2(l + STICK_R + 12.0, b - 90.0)
				button("use").c = Vector2(r - 44.0, b - 55.0)
				if s.y >= 600.0:
					button("jump").c = Vector2(r - 44.0, b - 163.0)
					button("sprint").c = Vector2(r - 44.0, b - 259.0)
					button("mode").c = Vector2(r - 44.0, b - 353.0)
				else:
					button("use").c = Vector2(r - 44.0, b - 50.0)
					button("jump").c = Vector2(r - 44.0, b - 158.0)
					button("sprint").c = Vector2(r - 136.0, b - 242.0)
					button("mode").c = Vector2(r - 136.0, b - 148.0)
			if kind in ["soccer", "baseball"]:
				button("bell").c = button("use").c
			elif kind == "manhunt":
				button("bell").c = button("mode").c
	if stick_touch < 0:
		stick_c = stick_home
	queue_redraw()

# The bell button is up only while the local rider is on wheels (bike, ebike, trishaw, skates).
const WHEELS := ["bike", "ebike", "trishaw", "skates"]
func _party_results() -> bool:
	var host:=get_node_or_null("/root/Main")
	var party:=host.get_node_or_null("Party") if host else null
	return party!=null and party.state.get("phase","")=="results"

func _watching_launch() -> bool:
	var host:=get_node_or_null("/root/Main")
	var party:=host.get_node_or_null("Party") if host else null
	var rider: Node=host.me() if host and host.has_method("me") else null
	if not party or not party.engaged() or party.state.get("kind","")!="baseball" or not rider: return false
	var info: Dictionary=party._game_module().phase_info(party._id(rider))
	return info.get("target_phase","") in ["flight","landed"] or info.get("phase","") in ["flight","result","complete"]

func _stationary_event() -> bool:
	var host:=get_node_or_null("/root/Main")
	var rider: Node=host.me() if host and host.has_method("me") else null
	return _watching_launch() or (rider!=null and rider.get("party_stats") is Dictionary and bool(rider.party_stats.get("stationary",false)))

func _freeplay_toy() -> Dictionary:
	var host:=get_node_or_null("/root/Main")
	var manager:=host.get_node_or_null("FreePlayToys") if host else null
	var rider: Node=host.me() if host and host.has_method("me") else null
	if not manager or not rider or not manager.has_method("active_for") or not manager.active_for(rider): return {}
	var item: Dictionary=manager.inventory.get(manager._id(rider),{})
	if item.get("weapon","")=="" and item.get("item","")=="": return {}
	return {"manager":manager,"rider":rider,"item":item}

func _bell_caption() -> String:
	var host:=get_node_or_null("/root/Main")
	var party:=host.get_node_or_null("Party") if host else null
	if party and party.engaged():
		if _party_ghost(): return "Mischief"
		var kind: String=str(party.state.get("kind",""))
		return "Toss" if kind=="cornhole" else "Pop" if kind=="balloon_pop" else "Swing" if kind=="baseball" else "Item" if kind in ["race","rabbit_rally","bumper"] and party.state.get("config",{}).get("items",true) else "Kick" if kind=="soccer" else "Pass" if kind in ["hot_potato","delivery_disaster"] else "Turbo" if kind=="cart_race" else "Fire" if kind in ["shootout","jetpack_battle"] else "Dive" if kind in ["manhunt","crown_chase","bulldog","platform_climb"] else ""
	var toy:=_freeplay_toy()
	if not toy.is_empty(): return "Use" if toy.item.get("item","")!="" else "Fire"
	return ""

func _party_ghost() -> bool:
	var host:=get_node_or_null("/root/Main")
	var party:=host.get_node_or_null("Party") if host else null
	var rider: Node=host.me() if host and host.has_method("me") else null
	if not party or not rider or party.state.get("phase","")!="playing": return false
	var id: String=party._id(rider) if party.has_method("_id") else str(rider.name)
	return bool(party.state.get("roster",{}).get(id,{}).get("eliminated",false)) or id in party.state.get("spectators",[])

func _mode_caption() -> String:
	var host:=get_node_or_null("/root/Main")
	var party:=host.get_node_or_null("Party") if host else null
	if not party or not party.engaged() or _party_ghost() or _rider_mode()!="walk": return ""
	return "Dive" if party.state.get("kind","") in ["market_relay","soccer","shootout"] else ""

func _release_button(button: Dictionary):
	var action: String=str(button.get("held_action",button.action))
	if action!="": Input.action_release(action)
	button.erase("held_action")
	button.touch=-1


func _shown(b: Dictionary) -> bool:
	var party_host := get_node_or_null("/root/Main")
	var party := party_host.get_node_or_null("Party") if party_host else null
	if party and party.engaged():
		if _party_results(): return b.name=="pause"
		if _watching_launch(): return b.name=="pause"
		if _stationary_event(): return b.name in ["bell","pause"]
		if party.state.get("kind","")=="baseball": return b.name in ["bell","jump","sprint","pause"]
		if party.state.get("kind","") in ["soccer","shootout"]: return b.name in ["bell","mode","jump","sprint","pause"]
		if party.state.get("kind","")=="trail_sprint": return b.name in ["use","jump","sprint","pause"]
		if _party_ghost(): return b.name in ["bell","pause"]
		if party.state.get("kind","")=="bumper": return b.name in ["jump", "sprint", "pause"] or (b.name=="bell" and party.state.get("config",{}).get("items",true))
		if b.name=="use" and party.state.get("kind","")=="jetpack_battle": return false
		if b.name=="mode": return _mode_caption()!=""
		if b.name=="bell": return _bell_caption()!=""
		return b.name in ["bell", "use", "jump", "sprint", "pause"]
	if b.name == "hammock": return false
	if b.name == "trick":
		var host := get_node_or_null("/root/Main")
		return host != null and host.me() != null and host.lifestyle != null and host.lifestyle.actions.tricks_unlocked() and host.me().mode in ["bike","ebike","cargo_bike","skates"]
	if b.name != "bell" and b.name != "hammock":
		return true
	var m := get_node_or_null("/root/Main")
	var p: Node = m.me() if m and m.has_method("me") else null
	if b.name == "hammock":  # only beside a valid tree pair (or to pack up a hammock that is out)
		var c: Node = m.get("content") if m else null
		return p != null and c != null and c.has_method("hammock_near") and c.hammock_near(p)
	return not _freeplay_toy().is_empty() or (p != null and p.get("mode") in WHEELS)

func _use_caption() -> String:
	var host:=get_node_or_null("/root/Main")
	var party:=host.get_node_or_null("Party") if host else null
	if party and party.engaged():
		if party.state.get("kind", "") == "market_relay":
			var rider: Node = host.me() if host.has_method("me") else null
			var held: String = str(party.toybox().held_prop(party._id(rider))) if rider else ""
			return "Pass" if held != "" else "Pick up"
		return "Return" if party.state.get("kind","") in ["trail_sprint","platform_climb","shootout"] else "Grab / Throw" if party.state.get("kind","") in ["crown_chase","hot_potato","delivery_disaster","soccer","baseball","platform_climb"] else "Mount" if party.state.get("kind","")=="shootout" else "Rescue"
	return ""

func _hit(p: Vector2) -> Dictionary:
	for b in buttons:
		if _shown(b) and p.distance_to(b.c) <= b.r + 12.0:  # a forgiving thumb margin
			return b
	return {}

func _unhandled_input(e: InputEvent):
	if not is_visible_in_tree():
		return
	if e is InputEventScreenTouch:
		if e.pressed:
			var b := _hit(e.position)
			if not b.is_empty():
				if b.touch >= 0:
					return
				b.touch = e.index
				b.t = 0.0
				var host:=get_node_or_null("/root/Main")
				var toy:=_freeplay_toy() if b.name=="bell" else {}
				var ordinary_bell: bool=b.name=="bell" and toy.is_empty() and host!=null and host.has_method("ring_bell_action") and not preload("res://party/input_guard.gd").competition_active(host)
				# A toy press never enters the bell action, so it cannot ring or fire twice.
				b.held_action="" if not toy.is_empty() or ordinary_bell else b.action
				if b.name=="bell" and host and preload("res://party/input_guard.gd").competition_active(host): b.held_action="bell" if _bell_caption()=="Dive" else "gear"
				if b.name=="mode" and _mode_caption()=="Dive": b.held_action="bell"
				if b.held_action!="": Input.action_press(b.held_action)
				if not toy.is_empty(): toy.manager.request_action(toy.manager._id(toy.rider),"use")
				elif ordinary_bell: host.ring_bell_action()
			elif not _party_results() and not _party_ghost() and not _stationary_event() and e.position.x < get_viewport_rect().size.x * 0.42 and e.position.y > get_viewport_rect().size.y * 0.3 and stick_touch < 0:
				stick_touch = e.index
				stick_c = e.position if e.position.distance_to(stick_home) > STICK_R * 0.5 else stick_home
				_stick(e.position)
			elif not _party_results() and look_touch < 0:
				look_touch = e.index
				look_last = e.position
			else:
				return
		else:
			for b in buttons:
				if b.touch == e.index:
					_release_button(b)
			if e.index == stick_touch:
				stick_touch = -1
				stick_c = stick_home
				_stick(stick_home)
			if e.index == look_touch:
				look_touch = -1
		get_viewport().set_input_as_handled()
		queue_redraw()
	elif e is InputEventScreenDrag:
		if e.index == stick_touch:
			_stick(e.position)
		elif e.index == look_touch:
			var viewport_size := get_viewport_rect().size
			if viewport_size.x > 0.0 and viewport_size.y > 0.0:
				look += Vector2((e.position.x - look_last.x) / viewport_size.x * 1280.0,
					(e.position.y - look_last.y) / viewport_size.y * 720.0) * LOOK_GAIN
			look_last = e.position
		else:
			return
		get_viewport().set_input_as_handled()
		queue_redraw()

# Stick vector from the thumb position -> the four move actions with analogue strength.
func _stick(p: Vector2):
	var d := (p - stick_c) / STICK_R
	stick_v = d.limit_length(1.0)
	var m := stick_v.length()
	var v := stick_v * (clampf((m - DEAD) / (1.0 - DEAD), 0.0, 1.0) / m if m > 0.0 else 0.0)
	set_stick(v)

# v: x right, y down (screen), each -1..1. Public so checks can drive the real mapping.
func set_stick(v: Vector2):
	stick_v = v
	for a in [["move_forward", -v.y], ["move_back", v.y], ["move_left", -v.x], ["move_right", v.x]]:
		if a[1] > 0.01:
			Input.action_press(a[0], a[1])
		else:
			Input.action_release(a[0])

func _release_all():
	for b in buttons:
		if b.touch >= 0:
			_release_button(b)
	if stick_touch >= 0 or stick_v != Vector2.ZERO:
		stick_touch = -1
		set_stick(Vector2.ZERO)
	look_touch = -1

func _notification(what):
	if (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()) or what == NOTIFICATION_PAUSED:
		_release_all()  # a release that lands while hidden / paused would never reach us
		queue_redraw()

var _bell_up := false
var _last_bell_caption := ""
var _last_use_caption := ""
var _last_mode_caption := ""
var _ghost_up := false
var _hammock_up := false
var _map_blocked := false
var _map_poll := 0.0
var _layout_kind := ""
func _process(dt):
	var host := get_node_or_null("/root/Main")
	var party := host.get_node_or_null("Party") if host else null
	var kind: String = str(party.state.get("kind", "")) if party and party.engaged() else ""
	if kind != _layout_kind:
		_layout_kind = kind
		_layout()
	if _party_results() or _watching_launch(): _release_all()
	var ghost:=_party_ghost()
	if ghost and not _ghost_up: _release_all()
	_ghost_up=ghost
	for b in buttons:
		b.t += dt
	_map_poll -= dt
	if _map_poll <= 0.0:  # b36: while a story beat blocks the map (main.map_block_reason), the Map chip fades
		_map_poll = 0.5
		var m := get_node_or_null("/root/Main")
		var blk: bool = m != null and m.has_method("map_block_reason") and m.map_block_reason() != ""
		if blk != _map_blocked:
			_map_blocked = blk
			queue_redraw()
	for b in buttons:
		if b.touch>=0 and not _shown(b): _release_button(b)
	var caption:=_bell_caption()
	if caption!=_last_bell_caption:
		_last_bell_caption=caption
		queue_redraw()
	var use_caption:=_use_caption()
	var mode_caption:=_mode_caption()
	if use_caption!=_last_use_caption or mode_caption!=_last_mode_caption:
		_last_use_caption=use_caption; _last_mode_caption=mode_caption
		queue_redraw()
	var bu := _shown(button("bell"))
	var hu := _shown(button("hammock"))
	if bu != _bell_up or hu != _hammock_up:  # on / off wheels, beside / away from trees: those buttons appear / go
		if not hu and _hammock_up:
			var hb := button("hammock")
			if hb.touch >= 0:
				Input.action_release(hb.action)
				hb.touch = -1
		_bell_up = bu
		_hammock_up = hu
		queue_redraw()
	if stick_touch >= 0 or buttons.any(func(b): return b.touch >= 0):
		queue_redraw()

# --- drawing: warm translucent discs, 1.5 px cream rim, gold when held, soft drop shadow ----------------

const INK := MENUS.INK
const TEXT := MENUS.TEXT
const ACCENT := MENUS.ACCENT

func _disc(c: Vector2, r: float, held: bool):
	for i in 4:  # soft shadow
		draw_circle(c + Vector2(0, 2.0), r + 5.0 - i * 1.2, Color(INK, 0.06))
	draw_circle(c, r, Color(ACCENT, 0.42) if held else Color(INK, 0.38))
	draw_arc(c, r, 0, TAU, 48, Color(ACCENT, 0.95) if held else Color(TEXT, 0.5), 1.5, true)
	draw_arc(c, r - 3.5, PI * 1.1, PI * 1.9, 24, Color(TEXT, 0.12), 1.2, true)  # a faint top highlight

func _rider_mode() -> String:
	var m := get_node_or_null("/root/Main")
	var p: Node = m.me() if m and m.has_method("me") else null
	return String(p.get("mode")) if p != null else ""

func _draw():
	if not _party_results() and not _party_ghost() and not _stationary_event():
		# joystick: resting ring (always), knob follows the thumb
		var active := stick_touch >= 0
		for i in 4:
			draw_circle(stick_c + Vector2(0, 2), STICK_R + 14.0 - i * 1.5, Color(INK, 0.05))
		draw_circle(stick_c, STICK_R + 8.0, Color(INK, 0.22 if active else 0.16))
		draw_arc(stick_c, STICK_R + 8.0, 0, TAU, 64, Color(TEXT, 0.42 if active else 0.3), 1.5, true)
		for k in 4:  # four small direction ticks
			var a := k * PI / 2.0
			var d := Vector2(cos(a), sin(a))
			draw_line(stick_c + d * (STICK_R - 4.0), stick_c + d * (STICK_R + 2.0), Color(TEXT, 0.35), 1.5, true)
		var kc := stick_c + stick_v * STICK_R
		draw_circle(kc + Vector2(0, 2), KNOB_R + 2.0, Color(INK, 0.25))
		draw_circle(kc, KNOB_R, Color(TEXT, 0.78 if active else 0.5))
		draw_arc(kc, KNOB_R, 0, TAU, 40, Color(ACCENT, 1.0) if active else Color(ACCENT, 0.6), 2.0, true)
	for b in buttons:
		if not _shown(b):
			continue
		var held: bool = b.touch >= 0
		if b.name == "map" and _map_blocked:  # faded: the map is closed for this story beat
			draw_circle(b.c, b.r, Color(INK, 0.16))
			draw_arc(b.c, b.r, 0, TAU, 48, Color(TEXT, 0.18), 1.2, true)
			icon(self, b.icon, b.c, b.r * 0.5, Color(TEXT, 0.3))
			continue
		_disc(b.c, b.r, held)
		var ic: String = b.icon
		if b.name == "jump" and _rider_mode() == "jetpack":
			ic = "jet"  # the one power button: hold = climb (same as Space); release and gravity descends
		var caption:=_bell_caption() if b.name=="bell" else _use_caption() if b.name=="use" else _mode_caption() if b.name=="mode" else ""
		if caption!="" and b.name=="bell": ic="ball" if caption=="Kick" else "gift" if caption in ["Item","Use"] else "toy"
		if b.name=="mode" and caption=="Dive": ic="toy"
		icon(self, ic, b.c, b.r * 0.5, Color(INK, 0.95) if held else Color(TEXT, 0.92))
		if caption!="":
			var font:=get_theme_default_font()
			var caption_width:=font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x
			draw_string(font,b.c+Vector2(-caption_width*.5,b.r+14),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,14,TEXT)

# Vector glyphs in a unit of `s` (about half the disc radius). Shared with the HUD's prompt pill ("tap").
static func icon(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color):
	var w := maxf(1.6, s * 0.16)
	match kind:
		"view":
			ci.draw_arc(c + Vector2(0, s*.35), s*.9, PI*1.15, PI*1.85, 20, col, w, true)
			ci.draw_arc(c - Vector2(0, s*.35), s*.9, PI*.15, PI*.85, 20, col, w, true)
			ci.draw_circle(c, s*.24, col)
		"tap":  # a fingertip with two ripples
			ci.draw_circle(c + Vector2(0, s * 0.25), s * 0.3, col)
			ci.draw_line(c + Vector2(0, s * 0.25), c + Vector2(0, s * 1.05), col, s * 0.42, true)
			ci.draw_arc(c + Vector2(0, s * 0.25), s * 0.62, PI * 1.05, PI * 1.95, 16, col, w, true)
			ci.draw_arc(c + Vector2(0, s * 0.25), s * 0.95, PI * 1.12, PI * 1.88, 18, Color(col, col.a * 0.6), w, true)
		"jump":  # an up chevron over a ground line
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.7, s * 0.15), c + Vector2(0, -s * 0.6), c + Vector2(s * 0.7, s * 0.15)]), col, w * 1.4, true)
			ci.draw_line(c + Vector2(-s * 0.75, s * 0.7), c + Vector2(s * 0.75, s * 0.7), col, w, true)
		"jet":  # a flame under a chevron: hold to climb
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.6, -s * 0.2), c + Vector2(0, -s * 0.8), c + Vector2(s * 0.6, -s * 0.2)]), col, w * 1.4, true)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.3, s * 0.05), c + Vector2(s * 0.3, s * 0.05), c + Vector2(0, s * 0.85)]), col)
		"sprint":  # double forward chevrons (up)
			for k in 2:
				var o := Vector2(0, s * (0.35 - k * 0.6))
				ci.draw_polyline(PackedVector2Array([c + o + Vector2(-s * 0.62, s * 0.3), c + o + Vector2(0, -s * 0.28), c + o + Vector2(s * 0.62, s * 0.3)]), col, w * 1.3, true)
		"wheels":  # a small bicycle
			var r := s * 0.42
			var a := c + Vector2(-s * 0.58, s * 0.28)
			var bb := c + Vector2(s * 0.58, s * 0.28)
			ci.draw_arc(a, r, 0, TAU, 20, col, w, true)
			ci.draw_arc(bb, r, 0, TAU, 20, col, w, true)
			var seat := c + Vector2(-s * 0.18, -s * 0.42)
			var bar := c + Vector2(s * 0.36, -s * 0.5)
			ci.draw_polyline(PackedVector2Array([a, seat, c + Vector2(s * 0.12, s * 0.28), a]), col, w, true)
			ci.draw_polyline(PackedVector2Array([seat, bar, bb]), col, w, true)
		"map":  # a folded map
			var pts := PackedVector2Array([c + Vector2(-s * 0.8, -s * 0.55), c + Vector2(-s * 0.27, -s * 0.75), c + Vector2(s * 0.27, -s * 0.55),
				c + Vector2(s * 0.8, -s * 0.75), c + Vector2(s * 0.8, s * 0.55), c + Vector2(s * 0.27, s * 0.75), c + Vector2(-s * 0.27, s * 0.55), c + Vector2(-s * 0.8, s * 0.75)])
			pts.append(pts[0])
			ci.draw_polyline(pts, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.27, -s * 0.75), c + Vector2(-s * 0.27, s * 0.55), col, w * 0.8, true)
			ci.draw_line(c + Vector2(s * 0.27, -s * 0.55), c + Vector2(s * 0.27, s * 0.75), col, w * 0.8, true)
		"photo":  # a camera body, lens and viewfinder bump
			var body := Rect2(c + Vector2(-s * 0.85, -s * 0.45), Vector2(s * 1.7, s * 1.15))
			ci.draw_polyline(PackedVector2Array([body.position, Vector2(body.position.x + s * 0.45, body.position.y), Vector2(body.position.x + s * 0.62, body.position.y - s * 0.28),
				Vector2(body.position.x + s * 1.08, body.position.y - s * 0.28), Vector2(body.position.x + s * 1.25, body.position.y), Vector2(body.end.x, body.position.y),
				body.end, Vector2(body.position.x, body.end.y), body.position]), col, w, true)
			ci.draw_arc(c + Vector2(0, s * 0.12), s * 0.36, 0, TAU, 20, col, w, true)
		"trick":
			var font := ThemeDB.fallback_font
			ci.draw_string(font, c + Vector2(-s, 4), "Trick", HORIZONTAL_ALIGNMENT_LEFT, -1, int(s * .8), col)
		"actions":
			for i in 3: ci.draw_circle(c + Vector2((i - 1) * s * 0.65, 0), s * 0.15, col)
		"hammock":  # a hammock: a sagging cloth slung between two posts
			ci.draw_line(c + Vector2(-s * 0.85, -s * 0.6), c + Vector2(-s * 0.85, s * 0.7), col, w, true)
			ci.draw_line(c + Vector2(s * 0.85, -s * 0.6), c + Vector2(s * 0.85, s * 0.7), col, w, true)
			ci.draw_arc(c + Vector2(0, -s * 0.9), s * 0.85, deg_to_rad(20.0), deg_to_rad(160.0), 16, col, w * 1.3, true)
		"toy":
			ci.draw_rect(Rect2(c+Vector2(-.8,-.35)*s,Vector2(1.15,.65)*s),col,false,w)
			ci.draw_line(c+Vector2(.35,-.2)*s,c+Vector2(.9,-.2)*s,col,w*2,true)
			ci.draw_line(c+Vector2(-.25,.3)*s,c+Vector2(-.25,.8)*s,col,w*2,true)
		"gift":
			ci.draw_rect(Rect2(c-Vector2(.65,.5)*s,Vector2(1.3,1.1)*s),col,false,w)
			ci.draw_line(c+Vector2(0,-.5)*s,c+Vector2(0,.6)*s,col,w,true)
			ci.draw_line(c+Vector2(-.65,-.1)*s,c+Vector2(.65,-.1)*s,col,w,true)
		"ball":
			ci.draw_arc(c,s*.75,0,TAU,24,col,w,true)
			ci.draw_polyline(PackedVector2Array([c+Vector2(-.35,-.15)*s,c+Vector2(0,-.4)*s,c+Vector2(.35,-.15)*s,c+Vector2(.2,.3)*s,c+Vector2(-.2,.3)*s,c+Vector2(-.35,-.15)*s]),col,w,true)
		"bell":  # a bicycle bell: dome, rim and a small striker
			ci.draw_arc(c + Vector2(0, s * 0.2), s * 0.62, PI, TAU, 20, col, w * 1.3, true)
			ci.draw_line(c + Vector2(-s * 0.78, s * 0.22), c + Vector2(s * 0.78, s * 0.22), col, w * 1.3, true)
			ci.draw_circle(c + Vector2(0, -s * 0.55), s * 0.12, col)
			ci.draw_line(c + Vector2(0, s * 0.22), c + Vector2(0, s * 0.62), col, w, true)
			ci.draw_arc(c + Vector2(s * 0.55, -s * 0.2), s * 0.5, -PI * 0.25, PI * 0.15, 8, Color(col, col.a * 0.6), w, true)
		"pause":
			ci.draw_line(c + Vector2(-s * 0.3, -s * 0.55), c + Vector2(-s * 0.3, s * 0.55), col, s * 0.3, true)
			ci.draw_line(c + Vector2(s * 0.3, -s * 0.55), c + Vector2(s * 0.3, s * 0.55), col, s * 0.3, true)
