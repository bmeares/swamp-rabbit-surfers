extends CanvasLayer
## Start: a short break. On, once more, or home.
const KIT := preload("res://games/kit.gd")
const BUTTON := preload("res://games/button.gd")
var show_node: Node
var _who: RefCounted
var _box: Control
var _rows: Array = []
var _at := 0
var _rest := 0.0
var _actions: Array = []

func _ready():
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS

func tick():
	if _box == null:
		if show_node.leaving or show_node.phase == "lobby": return
		if show_node.phase in ["play", "count", "trail", "podium"] and not show_node.curtain.closed:
			for s in show_node.seats: if s.kind == s.HUMAN and s.hit("start"): open(s); return
		return
	_rest -= 1.0 / 60
	for s in show_node.seats:
		if s.kind != s.HUMAN or (_who and s != _who and not _who.gone): continue
		if absf(s.move.y) < .4: if s == _who or _who == null: _rest = minf(_rest, 0)
		if absf(s.move.y) > .5 and _rest <= 0:
			_at = posmod(_at + int(signf(s.move.y)), _rows.size())
			_rest = .28
			show_node.snd.play("tick")
			_paint()
		if s.hit("start") or s.hit("b"): close(); return
		if s.hit("a"):
			var act: String = _actions[_at]
			close()
			match act:
				"again": show_node.phase = "again"
				"home": show_node.phase = "ended"; if is_instance_valid(show_node.place) and show_node.place.has_signal("done"): show_node.place.done.emit("")
				"leave_room": show_node.leave_room()
				"title": show_node.leave()
			return

func open(s, why := ""):
	if _box: return
	_who = s
	if not show_node.remote:
		get_tree().paused = true
		show_node.tell(["pause", true])
	show_node.snd.play("click")
	var k := 1.0 if show_node.touch else clampf(show_node.hud.root.get_viewport_rect().size.y / 800.0, .7, 2.0)
	_box = ColorRect.new()
	_box.color = Color(KIT.INK, .45)
	_box.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_box)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	if show_node.touch: show_node.touch.frame(_box, 640.0, 144.0).add_child(c)
	else: _box.add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", KIT.card(KIT.PAPER, int(30 * k), KIT.INK, 0, int(28 * k)))
	p.custom_minimum_size.x = 400 * k
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", int(10 * k))
	p.add_child(v)
	var t := KIT.label("Break", int(46 * k), KIT.INK, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub: String = why if why != "" else ("%s pressed Start" % s.name if s else "")
	if sub != "":
		var l := KIT.label(sub, int(20 * k), KIT.INK.lightened(.25))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	_rows = []
	if show_node.remote: _actions = ["on", "leave_room", "title"]
	else: _actions = ["on"] + (["again"] if show_node.phase == "play" else []) + ["home", "title"]
	for a in _actions:
		var q := PanelContainer.new()
		var l := KIT.label({"on": "Keep playing", "again": "Start this game over", "home": "Back to the lobby", "leave_room": "Leave the room", "title": "Leave the party"}[a], int(26 * k), KIT.INK)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		q.add_child(l)
		q.set_meta("k", k)
		v.add_child(q)
		_rows.append(q)
	_at = 0
	_paint()

func _paint():
	for i in _rows.size():
		var k: float = _rows[i].get_meta("k")
		var st := KIT.card(KIT.HONEY if i == _at else Color(KIT.OAT, .6), int(16 * k), KIT.INK, int(3 * k) if i == _at else 0, int(10 * k))
		st.shadow_size = 0
		_rows[i].add_theme_stylebox_override("panel", st)

func close():
	var was := _box != null
	if _box: _box.queue_free()
	_box = null
	if was and not show_node.remote: show_node.tell(["pause", false])
	if get_tree(): get_tree().paused = false
	for s in show_node.seats: s.still()
