extends "res://games/stage.gd"
## Who is in, what do they look like, what do we play. Everybody changes their own guest at the same time.
signal done(plan: Dictionary)
const CREW := preload("res://games/crew.gd")
const CATALOG := preload("res://games/catalog.gd")
const BUTTON := preload("res://games/button.gd")
const ROWS := ["name", "outfit", "hair", "hair_colour", "skin_tone", "face", "glasses", "build", "kart"]
const ROW_NAMES := {"name": "Name", "outfit": "Outfit", "hair": "Hair", "hair_colour": "Hair color", "skin_tone": "Skin", "face": "Face", "glasses": "Glasses", "build": "Build", "kart": "Kart"}
const KARTS := ["Rust", "Honey", "Teal", "Moss", "Blue", "Plum"]
const MODES := [["night", "Party Night", "A trail of games. The farthest takes the Golden Carrot."], ["cup", "Greenville Cup", "Three kart races through town."], ["one", "One Game", "Just the one you like."]]
const LEVELS := ["Easy", "Fair", "Sharp"]
const LETTERS := "ABCDEFGHIJKLMNOPQRSTUVWXYZ '-"
static var invited := ""             # a party's room code given to "Join a friend" on the title
static var opener := SEAT.NOBODY      # who pressed Party Mode on the title

var step := "who"
var _ui: CanvasLayer
var _root: Control
var _title: Label
var _sub: Label
var _foot: Control
var _cards := {}          # seat id -> {box, row, rest, ready, typing, ...}
var _down := {}
var _k := 1.0
var _mode := 0
var _line := 0            # which option row is selected in "what"
var _opt := {"stops": 1, "game": 0, "track": 0, "total": 4, "level": 1,
	"together": 0, "keep_hints": 0, "auto_gas": 0, "strong_steering": 0}
var _what: Control
var _rest := 0.0
var _t := 0.0
var _rabbit: Node3D
var _dirty := true
var _net: Control         # the small "play online" card
var _net_who              # who opened it
var _net_step := ""       # menu, code, busy
var _net_line := 0
var _net_code := ""
var _net_say := ""
var _joined := []         # guest: which seats stand here

func _ready():
	_k = 1.0 if host.touch else clampf(get_viewport().get_visible_rect().size.y / 800.0, .7, 2.0)
	_place()
	cam = preload("res://games/cam.gd").new()
	cam.hold = true
	add_child(cam)
	cam.current = true
	_ui = CanvasLayer.new()
	_ui.layer = 6
	add_child(_ui)
	if host.touch:
		_root = host.touch.frame(_ui, 1000.0)
	else:
		_root = Control.new()
		_root.set_anchors_preset(Control.PRESET_FULL_RECT)
		_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ui.add_child(_root)
	_title = KIT.label("Swamp Rabbit Games", int(64 * _k), KIT.PAPER, true, int(20 * _k))
	_title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 18 * _k
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_title)
	_sub = KIT.label("", int(24 * _k), KIT.PAPER, false, int(9 * _k))
	_sub.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_sub.offset_top = 92 * _k
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_root.add_child(_sub)
	if remote:
		_joined = seats.duplicate()
		for s in seats: _welcome(s)
		_feet()
		return
	var saved = host.crew.get("options", {})
	if saved is Dictionary: for o in _opt: if saved.has(o): _opt[o] = int(saved[o])
	_mode = clampi(int(saved.get("mode", 0)) if saved is Dictionary else 0, 0, 2)
	for s in host.humans(): s.team = 0
	host.seats = host.humans()
	seats = host.seats
	for s in seats: _welcome(s)
	if seats.is_empty():
		var pads := _pads()
		if opener != SEAT.NOBODY and (opener == SEAT.KEYS or opener in pads): _join(opener)
	elif seats.size() > 0:
		for s in seats: _cards[s.id].ready = true
		_go_what()
	_feet()

func _place():
	light(Color("8fc4dd"), Color("ffdba6"), Vector3(-34, 38, 0), 1.35, .72, Color("ffe2b8"))
	KIT.put(self, KIT.flat(Vector2(120, 80)), Vector3(0, 0, -20), KIT.ground(Color("7fae4c"), Color("6b9c44"), 0.0))
	KIT.block(self, Vector3(16, .3, 5.4), Vector3(0, 0, .4), Color("b98a5c"))
	for i in 27: KIT.put(self, KIT.box(Vector3(.54, .06, 5.5), .02), Vector3(-7.8 + i * .6, .31, .4), Color("c99a69") if i % 2 else Color("bd8c5c"))
	KIT.put(self, KIT.flat(Vector2(120, 4.2)), Vector3(0, .02, 6.4), Color("b9a68b"))
	KIT.model(self, "landmarks/travelers_rest_depot.glb", Vector3(0, 0, -11), 0.0)
	KIT.model(self, "props/trail_sign.glb", Vector3(8.8, 0, 1.6), -.35)
	KIT.model(self, "props/bench.glb", Vector3(-9.6, 0, -.6), .5)
	for x in [-9.0, 9.0]: KIT.put(self, KIT.pillar(.09, 4.6), Vector3(x, 0, -2.2), Color("6b4a35"))
	KIT.bunting(self, Vector3(-9, 4.5, -2.2), Vector3(0, 4.9, -2.2))
	KIT.bunting(self, Vector3(0, 4.9, -2.2), Vector3(9, 4.5, -2.2))
	KIT.put(self, KIT.pillar(.09, 5.0), Vector3(0, 0, -2.25), Color("6b4a35"))
	for i in 14:
		var x := -23.0 + i * 3.6
		if absf(x) > 10: KIT.tree(self, Vector3(x, 0, -7 - (i % 3) * 3), 5.5 + (i % 4), i, i % 3 == 0)
	for i in 9: KIT.tree(self, Vector3(-28 + i * 7, 0, -26 - (i % 2) * 3), 8, i, i % 2 == 0)
	for x in [-9.4, -8.6, 9.6, 10.4]: KIT.bush(self, Vector3(x, 0, 3.0 - absf(x) * .1), .8, int(x))
	_rabbit = preload("res://games/clover.gd").make(self, Vector3(-4.6, .34, -1.5), PI - .25, 1.15)

# ---- friends in other houses
func arrive(s):              # the link gave somebody a seat
	seats = host.seats
	_welcome(s)
	_cards[s.id].ready = step == "what"
	_feet()
	for q in seats: _draw_card(q)
	sound("pick"); puff(av[s.id].global_position, 8)

func _state() -> Array:
	var c := {}
	for s in seats: c[s.id] = [_cards[s.id].row, _cards[s.id].ready, _cards[s.id].typing]
	return [step, host.link.rows(), c, _mode, _line, _opt]

func _show_state(m: Array):
	host.link.seats_from(m[1])
	seats = host.seats
	var ids: Array = host.seats.map(func(s): return [s.id, s.look.hash()])
	if ids != _joined:
		_joined = ids
		for a in av.values(): a.queue_free()
		for c in _cards.values(): if c.box: c.box.queue_free()
		av.clear(); _cards.clear()
		for s in seats: _welcome(s)
		_feet()
	for s in seats:
		if not _cards.has(s.id): continue
		var c: Dictionary = _cards[s.id]
		var r: Array = m[2].get(s.id, [0, false, ""])
		if r[1] and not c.ready:
			var a = av[s.id]
			a.cheer(true)
			a.create_tween().tween_callback(a.cheer.bind(false)).set_delay(.9)
		c.row = clampi(r[0], 0, ROWS.size() - 1); c.ready = r[1]; c.typing = r[2]
		_draw_card(s)
	var was := step
	step = m[0]; _mode = m[3]; _line = m[4]; _opt.merge(m[5], true)
	if step == "what": _draw_what()
	elif _what: _what.queue_free(); _what = null
	if step != was: _foot_text()

func _net_open(s):
	_net_who = s
	_net_step = "menu"; _net_line = 0; _net_say = ""; _net_code = ""
	sound("click"); _net_draw()

func _net_close():
	_net_who = null
	if _net: _net.queue_free()
	_net = null
	if host.touch: _foot_text()

func _net_draw():
	if _net: _net.queue_free()
	_net = CenterContainer.new()
	_net.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(_net)
	var p := PanelContainer.new()
	p.custom_minimum_size.x = 460 * _k
	p.add_theme_stylebox_override("panel", KIT.card(KIT.PAPER, int(28 * _k), KIT.INK, int(3 * _k), int(24 * _k)))
	_net.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _k))
	p.add_child(v)
	var add := func(t: String, px: int, c: Color, big := false):
		var l := KIT.label(t, int(px * _k), c, big)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(l)
	if _net_step == "menu":
		add.call("Play online", 38, KIT.INK, true)
		for i in 2:
			var q := PanelContainer.new()
			var st := KIT.card(KIT.HONEY if i == _net_line else Color(KIT.OAT, .6), int(16 * _k), KIT.INK, int(3 * _k) if i == _net_line else 0, int(10 * _k))
			st.shadow_size = 0
			q.add_theme_stylebox_override("panel", st)
			var l := KIT.label(["Open a room", "Join a friend's room"][i], int(26 * _k), KIT.INK)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			q.add_child(l)
			v.add_child(q)
	elif _net_step == "code":
		add.call("Your friend's room code", 24, KIT.INK)
		add.call(" ".join((_net_code + "·····".substr(_net_code.length())).split("")), 54, KIT.INK, true)
		v.add_child(BUTTON.row([["ud", "Letter"], ["lr", "Next"], ["a", "Join"]], _k * .8, false))
	else: add.call("One moment …", 28, KIT.INK)
	if _net_say != "": add.call(_net_say, 20, KIT.RUST.darkened(.2))
	if host.touch: _foot_text()

func _net_input(dt: float):
	if _net_who == null or _net_who.gone: _net_who = host.leader()
	var s = _net_who
	if s == null: _net_close(); return
	_rest -= dt
	if s.move.length() < .35: _rest = minf(_rest, 0)
	if _net_step == "busy": return
	if s.hit("b"): sound("no"); _net_close(); return
	if s.hit("a"): _net_go(); return
	if s.move.length() < .55 or _rest > 0: return
	_rest = .17 if _net_step == "code" else .26
	var y := int(signf(s.move.y)) if absf(s.move.y) > absf(s.move.x) else 0
	if _net_step == "menu":
		if y: _net_line = 1 - _net_line
	else:
		const ABC := "0123456789ABCDEFGHJKMNPQRSTVWXYZ"
		if _net_code == "": _net_code = "A"
		elif y: _net_code[-1] = ABC[posmod(ABC.find(_net_code[-1]) + y, ABC.length())]
		elif s.move.x > 0 and _net_code.length() < 5: _net_code += "A"
		elif s.move.x < 0: _net_code = _net_code.left(-1)
	sound("tick"); _net_draw()

func _unhandled_key_input(e: InputEvent):      # the code can simply be typed, too
	if _net_step != "code" or _net == null or not e.pressed or e.echo: return
	if e.keycode == KEY_BACKSPACE: _net_code = _net_code.left(-1)
	else:
		var c := char(e.unicode).to_upper()
		if c.length() == 1 and c in "0123456789ABCDEFGHJKMNPQRSTVWXYZ" and _net_code.length() < 5 and _net_who.device != SEAT.KEYS: _net_code += c
	_net_draw()

func _net_go():
	sound("yes")
	if _net_step == "menu" and _net_line == 1: _net_step = "code"; _net_draw(); return
	if _net_step == "code" and _net_code.length() < 5: _net_say = "A room code has five letters or numbers."; _net_draw(); return
	var joining := _net_step == "code"
	_net_step = "busy"; _net_say = ""; _net_draw()
	var l := preload("res://games/link.gd").new()
	l.show_node = host
	host.add_child(l)
	var why := ""
	if joining: why = await l.join(_net_code, seats)
	else: why = await l.open()
	if not is_inside_tree(): return
	if why != "":
		l.queue_free()
		_net_step = "code" if joining else "menu"; _net_say = why; _net_draw()
		return
	if joining:
		_net_say = "You're in. The host is getting ready."
		_net_step = "busy"; _net_draw()
		host.enter_room(l)
		done.emit({})
	else:
		host.open_room(l)
		host.notice = ""
		_net_close()
		_foot_text()

# ---- people
func _pads() -> Array: return range(4) if "--fakepads" in OS.get_cmdline_user_args() else Array(Input.get_connected_joypads())      # (fake ones: tests)
func _join(device: int):
	var s = host.add_seat(SEAT.HUMAN, device)
	if s == null: return
	seats = host.seats
	if device == SEAT.KEYS: BUTTON.keys = true
	_welcome(s)
	_feet()
	sound("pick")
	if invited != "" and _net == null:     # the code is filled in: one press joins, others can take a controller first
		_net_open(s)
		_net_step = "code"; _net_code = invited; invited = ""
		_net_draw()
	puff(av[s.id].global_position, 8)

func _welcome(s):
	var a := AVATAR.new()
	add_child(a)
	a.setup(s, self)
	a.tag.visible = false
	a.place(Vector3(0, .34, 0), PI)
	av[s.id] = a
	_cards[s.id] = {"row": 0, "rest": 0.0, "ready": false, "typing": "", "box": null}
	_draw_card(s)

func _drop(s):
	_dirty = true
	if av.has(s.id): av[s.id].queue_free()
	av.erase(s.id)
	if _cards.has(s.id) and _cards[s.id].box: _cards[s.id].box.queue_free()
	_cards.erase(s.id)
	host.drop_seat(s)
	seats = host.seats
	if s.device == SEAT.KEYS: BUTTON.keys = false
	_feet()
	for q in seats: _draw_card(q)
	if step == "who" and not seats.is_empty() and seats.all(func(q): return _cards[q.id].ready): _go_what()
	sound("no")

func _spots() -> float: return minf(2.1, 14.4 / maxf(1, seats.size()))
func touch_buttons() -> Array:
	if _net_who and _net_step == "busy": return []
	if step == "what" or _net_who or seats.is_empty(): return ["a", "b"]
	if host.link: return ["a", "b", "x", "y"]
	return ["a", "b", "x", "y", "rb"] # Play online

func _feet():      # line up, evenly
	for i in seats.size():
		var a = av[seats[i].id]
		a.place(Vector3((i - (seats.size() - 1) * .5) * _spots(), .34, .6 + (.0 if i % 2 == 0 or seats.size() < 8 else -.9)), PI)
	_foot_text()

func _foot_text():
	if _foot: _foot.queue_free()
	var l := []
	if step == "who":
		if seats.size() < 12: l.append(["a", "Join with another controller" if not seats.is_empty() else "Join"])
		if not seats.is_empty(): l.append_array([["ud", "Choose"], ["lr", "Change"], ["y", "Surprise me"]])
	else: l = [["ud", "Choose"], ["lr", "Change"], ["a", "Start"], ["b", "Back"]]
	if step == "who" and not seats.is_empty() and host.link == null: l.append(["rb", "Play online"])
	if remote: l = [["ud", "Choose"], ["lr", "Change"], ["y", "Surprise me"], ["b", "Leave"]] if step == "who" else []
	if host.touch and _net_who:
		l = [["ud", "Choose"], ["a", "Select"], ["b", "Back"]] if _net_step == "menu" else []
	_foot = BUTTON.row(l, _k)
	_foot.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_foot.offset_top = -50 * _k; _foot.offset_bottom = -12 * _k
	_root.add_child(_foot)

func _title_of(group: String, id) -> String:
	for e in PLAYER.wardrobe()[group]: if e.get("id", e.get("index")) == id: return e.display
	return str(id)

func _value(s, row: String) -> String:
	match row:
		"name": return s.name
		"outfit": return _title_of("outfits", s.look.outfit)
		"hair": return _title_of("hair", s.look.hair)
		"hair_colour": return _title_of("hair_colours", s.look.hair_colour)
		"skin_tone": return _title_of("skin_tones", s.look.skin_tone)
		"glasses": return _title_of("glasses", s.look.glasses)
		"build": return "Broad" if s.look.build == "male" else "Slim"
		"kart": return KARTS[s.kart]
		"face":
			for e in PLAYER.wardrobe().faces[s.look.build]: if e.id == s.look.face: return e.display
	return ""

func _change(s, row: String, d: int):
	match row:
		"name":
			var names: Array = CREW.NAMES.duplicate()
			if not s.name in names: names.push_front(s.name)
			s.name = names[posmod(names.find(s.name) + d, names.size())]
		"kart": s.kart = posmod(s.kart + d, 6)
		"hair_colour": s.look.hair_colour = posmod(s.look.hair_colour + d, PLAYER.wardrobe().hair_colours.size())
		"skin_tone": s.look.skin_tone = posmod(s.look.skin_tone + d, PLAYER.wardrobe().skin_tones.size())
		_:
			var list: Array = PLAYER.ids({"outfit": "outfits", "hair": "hair", "glasses": "glasses", "face": "faces", "build": "builds"}[row], s.look.build)
			s.look[row] = list[posmod(list.find(s.look[row]) + d, list.size())]
			s.look = PLAYER.normalize(s.look)
	if not row in ["name", "kart"]:
		av[s.id].dress()
		av[s.id]._squash_v = 3.0

func _draw_card(s):
	_dirty = true
	var c: Dictionary = _cards[s.id]
	if c.box: c.box.queue_free()
	var n: int = maxi(1, host.seats.size())
	var w := minf(232, 1210.0 / n) * _k
	var small := n > 6
	var p := PanelContainer.new()
	var st := KIT.card(s.color() if c.ready else KIT.PAPER, int(18 * _k), s.color() if not c.ready else KIT.INK, int(4 * _k), int((6 if small else 10) * _k))
	p.add_theme_stylebox_override("panel", st)
	p.custom_minimum_size = Vector2(w - 8 * _k, 0)
	p.size = Vector2.ZERO
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(2 * _k))
	p.add_child(v)
	var put := func(l: Label):
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		v.add_child(l)
	var row: String = ROWS[c.row]
	if c.ready:
		put.call(KIT.label(s.name, int((19 if small else 27) * _k), KIT.INK, true))
		put.call(KIT.label("Ready", int((15 if small else 20) * _k), KIT.INK))
	else:
		if c.typing != "":
			put.call(KIT.label("Letters", int(15 * _k), KIT.INK.lightened(.35)))
			put.call(KIT.label(c.typing, int((20 if small else 28) * _k), KIT.INK, true))
		else:
			put.call(KIT.label(ROW_NAMES[row], int((14 if small else 17) * _k), KIT.INK.lightened(.35)))
			put.call(KIT.label(("%s" if small else "‹  %s  ›") % _value(s, row), int((16 if small else 21) * _k), KIT.INK))
		if not small:
			var dots := HBoxContainer.new()
			dots.alignment = BoxContainer.ALIGNMENT_CENTER
			dots.add_theme_constant_override("separation", int(5 * _k))
			for i in ROWS.size():
				var d := Panel.new()
				d.custom_minimum_size = Vector2.ONE * 7 * _k
				var ds := KIT.card(KIT.RUST if i == c.row else KIT.OAT.darkened(.1), int(4 * _k), KIT.INK, 0, 0)
				ds.shadow_size = 0
				d.add_theme_stylebox_override("panel", ds)
				dots.add_child(d)
			v.add_child(dots)
			var hint := BUTTON.row([["a", "Done"]] if c.typing != "" else [["a", "Ready"], ["x", "Write"]] if row == "name" else [["a", "Ready"]], _k * .72, false)
			v.add_child(hint)
	_root.add_child(p)
	c.box = p

func _physics_process(dt: float):
	for a in av.values(): a.walk(Vector3.ZERO, dt)
	if host.phase != "lobby": return
	_sub.text = host.notice if host.notice != "" else "Room %s" % host.link.code if host.link else "Pick up a controller to join room %s." % invited if invited != "" else ""
	if remote:
		if host.link and not host.link.lobby.is_empty():
			var m: Array = host.link.lobby
			host.link.lobby = []
			_show_state(m)
		return
	if host.link and _dirty:
		_dirty = false
		host.tell(["l", _state()])
	var now := {}
	for d in _pads(): now[d] = Input.is_joy_button_pressed(d, JOY_BUTTON_A) or Input.is_joy_button_pressed(d, JOY_BUTTON_START)
	now[SEAT.KEYS] = Input.is_physical_key_pressed(KEY_SPACE) or Input.is_physical_key_pressed(KEY_ENTER)
	now[SEAT.TOUCH] = preload("res://games/touch.gd").down.get("a", false)
	if _t > .3 and not host.curtain.closed:
		for d in now:
			if now[d] and not _down.get(d, false) and not seats.any(func(s): return s.device == d) and (_net_who == null or _net_step != "busy"):
				if step == "what": _go_who()
				_join(d)
	if _net_who:
		_down = now
		_net_input(dt)
		return
	if _t > .3 and not host.curtain.closed:
		if step == "who" and seats.is_empty():
			for d in _pads(): if Input.is_joy_button_pressed(d, JOY_BUTTON_B): _leave(); return
			if Input.is_physical_key_pressed(KEY_ESCAPE) or preload("res://games/touch.gd").down.get("b", false): _leave(); return
		if step == "who": for s in seats.duplicate(): _choose(s, dt)
		elif not seats.is_empty(): _what_input(dt)
	_down = now

func _leave():
	set_physics_process(false)
	done.emit({})

func _choose(s, dt: float):
	var c: Dictionary = _cards[s.id]
	c.rest -= dt
	if s.move.length() < .35: c.rest = minf(c.rest, 0)
	if c.ready:
		if s.hit("b"):
			c.ready = false
			av[s.id].cheer(false)
			sound("no"); _draw_card(s)
		return
	if c.typing != "": _type(s, c); return
	if s.hit("b"):
		if s.kind == SEAT.FAR and seats.filter(func(q): return q.peer == s.peer and q.kind == SEAT.FAR).size() == 1: host.link.tell(["bye"], s.peer)
		_drop(s)
		for q in seats: _draw_card(q)
		return
	if s.hit("rb") and s.kind == SEAT.HUMAN and host.link == null: _net_open(s); return
	if s.hit("a") or s.hit("start"):
		c.ready = true
		var a = av[s.id]
		a.cheer(true)
		# A quick second tap can already have replaced the lobby when the cheer ends.
		a.create_tween().tween_callback(a.cheer.bind(false)).set_delay(.9)
		sound("yes"); _draw_card(s)
		if seats.all(func(q): return _cards[q.id].ready): _go_what()
		return
	if s.hit("y"):
		s.look = CREW.chance(randi())
		av[s.id].dress()
		sound("pop"); puff(av[s.id].global_position, 6); _draw_card(s)
	if s.hit("x") and ROWS[c.row] == "name":
		c.typing = "A"
		sound("click"); _draw_card(s)
		return
	if s.move.length() > .55 and c.rest <= 0:
		c.rest = .24
		if absf(s.move.y) > absf(s.move.x): c.row = posmod(c.row + int(signf(s.move.y)), ROWS.size()); sound("tick")
		else: _change(s, ROWS[c.row], int(signf(s.move.x))); sound("click")
		_draw_card(s)

func _type(s, c: Dictionary):
	if s.hit("a") or s.hit("start"):
		var n: String = c.typing.strip_edges().capitalize()
		if n != "": s.name = n
		c.typing = ""
		sound("yes"); _draw_card(s); return
	if s.hit("b"): c.typing = ""; _draw_card(s); return
	if s.move.length() < .55 or c.rest > 0: return
	c.rest = .16
	var t: String = c.typing
	if absf(s.move.y) > absf(s.move.x): t[-1] = LETTERS[posmod(LETTERS.find(t[-1]) - int(signf(-s.move.y)), LETTERS.length())]
	elif s.move.x > 0 and t.length() < 10: t += "A"
	elif s.move.x < 0 and t.length() > 1: t = t.left(-1)
	c.typing = t
	sound("tick"); _draw_card(s)

# ---- what do we play
func _go_who():
	step = "who"
	_dirty = true
	if _what == null and _rabbit: _rabbit.wave()
	if _what: _what.queue_free(); _what = null
	for s in seats:
		_cards[s.id].ready = false
		_draw_card(s)
	_foot_text()

func _go_what():
	step = "what"
	_line = 0
	_opt.total = clampi(_opt.total, maxi(2, seats.size()), 12)
	for s in seats: s.still(); _draw_card(s); av[s.id].tag.text = s.name
	_draw_what()
	_foot_text()

func _modes() -> Array: return MODES.filter(func(m): return m[0] != "cup" or host.link == null and CATALOG.CUPS.keys().any(CATALOG.ready))
func _can_team_up() -> bool:
	if host.link != null or seats.size() != 2: return false
	var m: String = _modes()[_mode][0]
	return m == "night" or (m == "one" and CATALOG.of(_one_games()[_opt.game]).teams)

func _together() -> bool: return _opt.together == 1 and _can_team_up()

## Show the actual field, including enough computer players for two equal sides.
func _total() -> int:
	return maxi(4, _opt.total + _opt.total % 2) if _together() else maxi(_opt.total, seats.size())

func _lines() -> Array:
	var m: String = _modes()[_mode][0]
	var rows := [{"night": "stops", "cup": "track", "one": "game"}[m], "total", "level"]
	if _can_team_up(): rows.append("together")
	if m == "cup": rows.append_array(["auto_gas", "strong_steering"])
	rows.append("keep_hints")
	return rows
func _one_games() -> Array: return CATALOG.games()
func _tracks() -> Array: return CATALOG.CUPS.keys().filter(CATALOG.ready)

func _say(o: String) -> Array:
	match o:
		"stops": return ["Stops", str([3, 5, 6][_opt.stops])]
		"track": return ["Tracks", "All three" if _opt.track == 0 else CATALOG.of(_tracks()[_opt.track - 1]).title]
		"game": return ["Game", CATALOG.of(_one_games()[_opt.game]).title]
		"total":
			var n := _total()
			return ["Guests", "%d" % n + ("" if n == seats.size() else "  ·  %d by computer" % (n - seats.size()))]
		"together": return ["Team games", "Together vs. computer" if _together() else "Opposite teams"]
		"keep_hints": return ["Control hints", "Always" if _opt.keep_hints else "Before race" if _modes()[_mode][0] == "cup" else "At the start"]
		"auto_gas": return ["Auto gas", "On" if _opt.auto_gas else "Off"]
		"strong_steering": return ["Steering help", "Strong" if _opt.strong_steering else "Standard"]
	return ["Computer", LEVELS[_opt.level]]

func _shift(o: String, d: int):
	match o:
		"stops": _opt.stops = posmod(_opt.stops + d, 3)
		"track": _opt.track = posmod(_opt.track + d, _tracks().size() + 1)
		"game": _opt.game = posmod(_opt.game + d, _one_games().size())
		"total":
			if _together(): _opt.total = clampi(_total() + 2 * d, 4, 12)
			else: _opt.total = clampi(_opt.total + d, maxi(2, seats.size()), 12)
		"level": _opt.level = clampi(_opt.level + d, 0, 2)
		"together", "keep_hints", "auto_gas", "strong_steering": _opt[o] = 0 if _opt[o] else 1

func _draw_what():
	_dirty = true
	if _what: _what.queue_free()
	_opt.game = clampi(_opt.game, 0, maxi(0, _one_games().size() - 1))
	_opt.track = clampi(_opt.track, 0, _tracks().size())
	_mode = clampi(_mode, 0, _modes().size() - 1)
	_what = CenterContainer.new()
	_what.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_what.offset_top = (112 if _sub.text == "" else 130) * _k
	_what.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_what)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * _k))
	_what.add_child(v)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", int(14 * _k))
	v.add_child(h)
	var ms := _modes()
	for i in ms.size():
		var on := i == _mode
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", KIT.card(KIT.HONEY if on else Color(KIT.PAPER, .93), int(24 * _k), KIT.INK if on and _line == 0 else Color(KIT.INK, .0), int(4 * _k), int(16 * _k)))
		p.custom_minimum_size = Vector2(290, 118) * _k
		var q := VBoxContainer.new()
		q.alignment = BoxContainer.ALIGNMENT_CENTER
		p.add_child(q)
		for l in [KIT.label(ms[i][1], int(32 * _k), KIT.INK, true), KIT.label(ms[i][2], 23 if host.touch else int(17 * _k), KIT.INK.lightened(.15))]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.custom_minimum_size.x = 250 * _k
			q.add_child(l)
		h.add_child(p)
	# Down the left column for game setup, then down the right for optional help.
	var columns := HBoxContainer.new()
	columns.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	columns.add_theme_constant_override("separation", int(14 * _k))
	v.add_child(columns)
	var g: VBoxContainer
	var ls := _lines()
	for i in ls.size():
		if i % 3 == 0:
			g = VBoxContainer.new()
			g.add_theme_constant_override("separation", int(6 * _k))
			columns.add_child(g)
		var on := _line == i + 1
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", KIT.card(KIT.HONEY if on else Color(KIT.PAPER, .93), int(18 * _k), KIT.INK, int(3 * _k) if on else 0, int(9 * _k)))
		var q := HBoxContainer.new()
		q.add_theme_constant_override("separation", int(9 * _k))
		p.add_child(q)
		var t := _say(ls[i])
		p.custom_minimum_size.x = 440 * _k
		var name_l := KIT.label(t[0], 25 if host.touch else int(18 * _k), KIT.INK.lightened(.3))
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q.add_child(name_l)
		q.add_child(KIT.label(("‹  %s  ›" if on else "%s") % t[1], 26 if host.touch else int(21 * _k), KIT.INK))
		g.add_child(p)

func _what_input(dt: float):
	var s = host.leader()
	if s == null: _go_who(); return
	_rest -= dt
	if s.move.length() < .35: _rest = minf(_rest, 0)
	if s.hit("b"): sound("no"); _go_who(); return
	if s.hit("a") or s.hit("start"): _start(); return
	if s.move.length() < .55 or _rest > 0: return
	_rest = .24
	if absf(s.move.y) > absf(s.move.x):
		_line = posmod(_line + int(signf(s.move.y)), _lines().size() + 1)
		sound("tick")
	elif _line == 0:
		_mode = posmod(_mode + int(signf(s.move.x)), _modes().size())
		sound("click")
	else:
		_shift(_lines()[_line - 1], int(signf(s.move.x)))
		sound("click")
	_draw_what()

func _start():
	sound("yes")
	var m: String = _modes()[_mode][0]
	var o := _opt.duplicate()
	o.mode = _mode
	host.crew.options = o
	set_physics_process(false)
	var games: Array = []
	match m:
		"night": games = CATALOG.night([3, 5, 6][_opt.stops], host.rng)
		"cup": games = _tracks() if _opt.track == 0 else [_tracks()[_opt.track - 1]]
		"one": games = [_one_games()[_opt.game]]
	done.emit({"mode": m, "games": games, "total": _total(), "level": _opt.level,
		"together": _together(), "keep_hints": bool(_opt.keep_hints),
		"auto_gas": bool(_opt.auto_gas), "strong_steering": bool(_opt.strong_steering)})

func _process(dt: float):
	_t += dt
	# On narrow touch screens the name cards go above the guests, clear of both thumbs.
	var above: bool = host.touch and step == "who" and _root.size.x < 1080
	var wide := maxf(4.6, seats.size() * _spots() + 1.4)
	var asp := get_viewport().get_visible_rect().size.aspect()
	var d := maxf(8.2 if step == "who" else 10.4, wide * .5 / (tan(deg_to_rad(16)) * asp))
	if above: d = maxf(d, 12.6)
	var from := Vector3(sin(_t * .12) * .25, 2.3 + d * .08, .6 + d)
	cam.fov = 32
	var height := 1.2 if step == "who" else 2.95
	var want := Transform3D(Basis(), from).looking_at(Vector3(0, 1.65 if above else height, 0))
	cam.global_transform = want if _t < .1 or above else cam.global_transform.interpolate_with(want, 1 - exp(-4 * dt))
	for s in seats:
		var b: Control = _cards[s.id].box
		if b == null or not av.has(s.id): continue
		var p := cam.unproject_position(Vector3(av[s.id].position.x, 3.1 if above else .3, .9))
		b.visible = step == "who" and (not host.touch or not _net)
		av[s.id].tag.visible = false
		if host.touch: p = _root.get_global_transform().affine_inverse() * p
		b.position = Vector2(p.x - b.size.x * .5, minf(p.y + 12 * _k, _root.size.y - b.size.y - 58 * _k))
		if above: b.position.y = maxf(132, p.y - b.size.y - 12)
