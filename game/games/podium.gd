extends "res://games/stage.gd"
## The end of the night: three steps, a Golden Carrot, and everybody dancing.
signal done(x)
const CATALOG := preload("res://games/catalog.gd")
const STORY := preload("res://games/story.gd")
const BUTTON := preload("res://games/button.gd")
const TRAIL := preload("res://games/trail.gd")
const BESIDE := [Vector3(4.5, .5, .3), Vector3(5.3, .5, -1.7), Vector3(5.9, .5, .3), Vector3(4.0, .5, -1.9), Vector3(6.6, .5, -1.7)]      # even: front row, names at the feet
var _t := 0.0
var _done := false
var _carrot: Node3D
var _best := []
var _order := []
var _ui: CanvasLayer
var _next_pop := 3.0
var _shown := false

func _ready():
	light(Color("5a6fa8"), Color("ffcf94"), Vector3(-30, 28, 0), 1.2, .8, Color("ffcfa0"))
	KIT.put(self, KIT.flat(Vector2(120, 90)), Vector3(0, -.02, -20), KIT.ground(Color("6f9d46"), Color("5f8d40")))
	KIT.put(self, KIT.pillar(7.5, .5, 7.3, 48), Vector3.ZERO, Color("b98a5c"))
	KIT.put(self, KIT.ring(7.35, .09), Vector3(0, .5, 0), KIT.RUST)
	KIT.solid(self, KIT.drum_shape(7.4, .5), Vector3(0, .25, 0))
	KIT.solid(self, KIT.box_shape(Vector3(120, 1, 90)), Vector3(0, -.5, 0))
	var order := CATALOG.places(_points())
	_best = order[0].duplicate()
	var steps := [[Vector3(0, .5, -1.2), 1.5, KIT.HONEY, "1"], [Vector3(-2.3, .5, -1.0), 1.0, KIT.PAPER, "2"], [Vector3(2.3, .5, -1.0), .6, KIT.RUST, "3"]]
	var wood := KIT.own(self, "podium", Vector3(0, .5, -1.1), PI)
	if wood:      # the model has its 2 on the right
		for s in [steps[1], steps[2]]: s[0].x = -s[0].x
	for s in steps:
		if wood: break
		KIT.put(self, KIT.box(Vector3(2.2, s[1], 1.9)), s[0] + Vector3.UP * s[1] * .5, s[2])
		var l := Label3D.new()
		l.text = s[3]; l.font = KIT.display(800); l.font_size = 130; l.pixel_size = .005
		l.modulate = KIT.INK; l.outline_size = 0
		l.position = s[0] + Vector3(0, s[1] * .5, .97)
		add_child(l)
	guests([Vector3.ZERO])
	var i := 0
	var flat := []
	for t in order: flat.append_array(t)
	_order = flat
	for id in flat:
		var a = av[id]
		a.frozen = i < 3
		var p := Vector3.ZERO
		if i < 3: p = steps[i][0] + Vector3.UP * steps[i][1]
		else:
			p = BESIDE[(i - 3) / 2]      # to the left and right of the steps, nobody in front of them
			if i % 2: p.x = -p.x
		a.place(p, PI if i < 3 else PI + clampf(p.x * .07, -.4, .4))
		i += 1
	KIT.model(self, "landmarks/liberty_bridge.glb", Vector3(0, -2, -52), PI / 2, .6)
	for q in 16:
		var ang := lerpf(-1.25, 1.25, q / 15.0)
		KIT.tree(self, Vector3(sin(ang) * (15 + q % 3 * 3), 0, -cos(ang) * (15 + q % 3 * 3)), 6.0 + q % 4, q, q % 3 == 0)
	for x in [-8.0, 8.0]: KIT.put(self, KIT.pillar(.1, 6.4), Vector3(x, 0, -4), Color("6b4a35"))
	for z in [-4.0, -4.1]: KIT.bunting(self, Vector3(-8, 6.2 + z + 4, z), Vector3(8, 6.2 + z + 4, z), [], 1.1)
	_rabbit = preload("res://games/clover.gd").make(self, Vector3(-2.7, .5, 1.5), PI - .3, 1.1)
	_carrot = TRAIL.golden(self, Vector3(0, 9, -1.2), .9)
	cam = preload("res://games/cam.gd").new()
	cam.hold = true
	cam.fov = 34
	add_child(cam)
	cam.current = true
	_ui = CanvasLayer.new()
	_ui.layer = 6
	add_child(_ui)
var _rabbit: Node3D

func _points() -> Dictionary:
	var d := {}
	for s in seats: d[s.id] = s.carrots
	return d

func _physics_process(dt: float):
	for a in av.values(): a.walk(Vector3.ZERO, dt)
	for s in seats: if s.kind != SEAT.CPU and s.hit("x") and not av[s.id].frozen: av[s.id].jump()
	if remote or _done or _t < 4.2: return
	if host.humans().any(func(s): return s.hit("a")) or not host.auto.is_empty() and _t > 9 or _t > 120:
		_done = true
		sound("yes")
		done.emit(true)

func _process(dt: float):
	if not host.curtain.closed: _t += dt
	var ang := sin(_t * .25) * .22
	var d := lerpf(18, 15.0, smoothstep(0, 3.5, _t))
	cam.global_transform = Transform3D(Basis(), Vector3(sin(ang) * d, 4.15, cos(ang) * d - 1)).looking_at(Vector3(0, 2.38, -.8))
	var wide := 4.0 if av.size() < 4 else 5.2 if av.size() < 6 else 7.1 if av.size() < 10 else 7.6      # everybody in the picture, no empty floor
	var size := get_viewport().get_visible_rect().size
	cam.fov = clampf(rad_to_deg(2 * atan(wide / (15.0 * size.x / maxf(1, size.y)))), 23, 44)
	_carrot.rotation.y += dt * 2.0
	var top: Vector3 = av[_best[0]].position + Vector3.UP * 2.55
	_carrot.position = Vector3(top.x, lerpf(9, top.y, ease(clampf((_t - 1.0) / 1.8, 0, 1), -2.2)), top.z)
	for s in seats:
		var a = av[s.id]
		var win: bool = s.id in _best
		if _t > 2.8:
			a.cheer(win)
			if not win: a.clip = "wave"
		if win and _t > 2.8: a.body.position.y = absf(sin(_t * 6)) * .16
	if _t > 2.8 and not _shown:
		_shown = true
		_rabbit.wave()
		sound("win")
		for x in [-4.0, 4.0]: confetti(Vector3(x, 2, 1), 70, 3)
		_text()
	if _t > _next_pop:
		_next_pop = _t + 1.7
		confetti(Vector3(randf_range(-5, 5), 5, -1), 24, 3)

func _text():
	var k := 1.0 if host.touch else clampf(get_viewport().get_visible_rect().size.y / 800.0, .7, 2.0)
	var parent: Node = host.touch.frame(_ui) if host.touch else _ui
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_TOP_WIDE)
	v.offset_top = 12 * k
	if host.touch:
		v.offset_left = 148; v.offset_right = -148
	parent.add_child(v)
	var l := KIT.label(STORY.prize(host), int(48 * k), KIT.GOLD, true, int(16 * k))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	var row := BUTTON.row([["a", "Go on"]], k)
	row.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -54 * k; row.offset_bottom = -14 * k
	parent.add_child(row)
	for s in seats:      # carrots under every name
		var tag: Label3D = av[s.id].tag
		tag.text = "%s  %d" % [s.name, s.carrots]
		tag.scale = Vector3.ONE * .8
		var at := _order.find(s.id)
		tag.position.y = 2.62 if at in [1, 2] or at > 2 and int((at - 3) / 2) % 2 else -.3
