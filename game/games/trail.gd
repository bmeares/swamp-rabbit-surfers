extends "res://games/stage.gd"
## Between two games of a Party Night: the trail as a toy landscape. One carrot is one stone; the farthest guest takes the Golden Carrot.
signal done(x)
const CATALOG := preload("res://games/catalog.gd")
const STORY := preload("res://games/story.gd")
const BUTTON := preload("res://games/button.gd")
const GAP := 1.7
var _path := Curve3D.new()
var _stones := 0
var _t := 0.0
var _hop := {}              # seat id -> [from, to, t]
var _ui: CanvasLayer
var _done := false
var _carrot: Node3D
var _rabbit: Node3D
var _look := Vector3.ZERO
var _first := false
var _bubble: Control
var _still_t := 0.0

static func total(plan: Dictionary) -> int:      # the most anybody can win: that many stones
	var n := 0
	for i in plan.games.size(): n += (CATALOG.TEAM_CARROTS[0] if CATALOG.of(plan.games[i]).teams else CATALOG.STAGE_CARROTS[0]) * (2 if i == plan.games.size() - 1 else 1)
	return n

func _ready():
	light(Color("8cc6e0"), Color("fff0d4"), Vector3(-48, 32, 0), 1.3, .75, Color("dcebcf"))
	_first = host.plan.at == 0
	_stones = total(host.plan)
	var need := (_stones + 1) * GAP
	# a lazy S that is as long as the night needs
	var w := 7.0
	var z := 0.0
	var i := 0
	while _path.get_baked_length() < need + 2:
		var x := w if i % 2 == 0 else -w
		_path.add_point(Vector3(x if i > 0 else -w, 0, z), Vector3(0, 0, 3.4) if i > 0 else Vector3.ZERO, Vector3(0, 0, -3.4) if i > 0 else Vector3(5, 0, 0))
		z -= 6.2
		i += 1
	var end := z
	KIT.put(self, KIT.flat(Vector2(90, 40 - end + 60)), Vector3(0, -.06, end * .5), KIT.ground(Color("86b352"), Color("74a448")))
	var len := _path.get_baked_length()
	# the river keeps to the trail's outside
	var rv := Curve3D.new()
	for q in 9: rv.add_point(Vector3(-15.5 + sin(q * 1.9) * 2.2, 0, 14 + (end - 24) * q / 8.0), Vector3(0, 0, 4), Vector3(0, 0, -4))
	KIT.put(self, ribbon(rv, 4.4, .0), Vector3.UP * .0, Color("c9b183"))
	KIT.put(self, ribbon(rv, 3.4, .02), Vector3.UP * .02, KIT.water(Vector2(0, .8), .4))
	KIT.put(self, ribbon(_path, 2.3, .0), Vector3.UP * .012, Color("d9c39a"))
	for q in [0.0, len]: KIT.put(self, KIT.pillar(1.15, .02, 1.15), _path.sample_baked(q) + Vector3.UP * .001, Color("d9c39a"))   # round ends
	for s in _stones + 1:
		var stop := false
		KIT.put(self, KIT.pillar(.58, .14, .53), _stone(s), KIT.PAPER if s % 5 else KIT.HONEY)
	# a small Greenville along the way
	var minis := [["landmarks/travelers_rest_depot.glb", 3.4], ["landmarks/swamp_rabbit_cafe.glb", 3.4], ["landmarks/unity_park_observation_tower.glb", 3.8], ["landmarks/fluor_field.glb", 5.2], ["props/gazebo.glb", 2.0], ["landmarks/furman_bell_tower.glb", 3.6]]
	for n in minis.size():
		var t := KIT.model(self, minis[n][0], Vector3.ZERO)
		if t == null: continue
		var b := KIT.bounds(t)
		var k: float = minis[n][1] / maxf(b.size.x, maxf(b.size.y, b.size.z))
		t.scale = Vector3.ONE * k
		var side := 1.0 if n % 2 == 0 else -1.0
		var tz := end * (n + .3) / minis.size()
		t.position = _beside(tz, side) - b.get_center() * k * Vector3(1, 0, 1) - Vector3.UP * b.position.y * k
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for q in 130:
		var p := Vector3(r.randf_range(-22, 22), 0, r.randf_range(end - 10, 9))
		if _path.get_closest_point(p).distance_to(p) < 2.4 or rv.get_closest_point(p).distance_to(p) < 2.9 or absf(p.x) < 0.0: continue
		if q % 3: KIT.tree(self, p, r.randf_range(1.7, 3.1), q, q % 4 == 0)
		else: KIT.bush(self, p, r.randf_range(.3, .5), q)
	_carrot = golden(self, _stone(_stones) + Vector3.UP * 1.3, 1.1)
	KIT.put(self, KIT.pillar(1.0, .35, .85), _stone(_stones), KIT.RUST)
	_rabbit = preload("res://games/clover.gd").make(self, _stone(_stones) + Vector3(2.2, 0, 0), PI, 1.25)
	guests([Vector3.ZERO])
	for s in seats:
		var a = av[s.id]
		a.frozen = true
		a.ring.visible = false
		var was: int = s.get_meta("stone", 0) if not _first else 0
		_put(s, was)
		s.set_meta("stone", s.carrots)
		_hop[s.id] = [was, s.carrots, 0.0]
	cam = preload("res://games/cam.gd").new()
	cam.hold = true
	cam.fov = 36
	add_child(cam)
	cam.current = true
	_look = _stone(_stones) if _first else _pack()
	_ui = CanvasLayer.new()
	_ui.layer = 6
	add_child(_ui)
	_say(STORY.trail(host))

static func ribbon(c: Curve3D, wide: float, _y := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var l := c.get_baked_length()
	var n := int(l / .4)
	for i in n + 1:
		var t := c.sample_baked_with_rotation(l * i / n, true)
		var side := (c.sample_baked(minf(l, l * i / n + .5)) - c.sample_baked(maxf(0, l * i / n - .5))).normalized().cross(Vector3.UP)
		for q in [1.0, -1.0]:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(q * .5 + .5, l * i / n / wide))
			st.add_vertex(t.origin + side * q * wide * .5)
	return st.commit()

## The prize, always turning.
static func golden(parent: Node, at: Vector3, size := 1.0) -> Node3D:
	var g := KIT.own(parent, "golden_carrot", at, 0.0, size)
	if g: return g
	g = Node3D.new()
	parent.add_child(g)
	g.position = at
	g.scale = Vector3.ONE * size
	KIT.put(g, KIT.lathe([Vector2(0, -.75), Vector2(.05, -.72), Vector2(.17, -.3), Vector2(.27, .12), Vector2(.3, .32), Vector2(.22, .45), Vector2(0, .48)], 20), Vector3.ZERO, KIT.mat(Color("ffc83d"), .28, .25))
	for i in 5: KIT.put(g, KIT.pillar(.05, .5, .02, 8), Vector3(0, .42, 0), KIT.mat(KIT.MOSS, .6, .1), Vector3(cos(i * TAU / 5) * .4, 0, sin(i * TAU / 5) * .4))
	return g

func _stone(n: int) -> Vector3: return _path.sample_baked(1.0 + n * GAP)
func _ahead(n: int) -> float:
	var d := _path.sample_baked(1.0 + n * GAP + .4) - _path.sample_baked(1.0 + n * GAP - .4)
	return atan2(-d.x, -d.z)

func _put(s, n: int):
	var here := seats.filter(func(q): return (_hop[q.id][0] if _hop.has(q.id) else q.get_meta("stone", 0)) == n)
	av[s.id].place(_stone(n) + _aside(s, n), _ahead(n))
	av[s.id].body.scale = Vector3.ONE

func _aside(s, n: int) -> Vector3:     # several on one stone stand around it
	var same := seats.filter(func(q): return q.carrots == n) if s.carrots == n else seats
	if same.size() < 2: return Vector3.UP * .13
	var i := same.find(s)
	var r := .42 + .16 * same.size()
	return Vector3(cos(TAU * i / same.size() + .5) * r, .02, sin(TAU * i / same.size() + .5) * r)

## A free spot next to the trail for a little landmark.
func _beside(z: float, side: float) -> Vector3:
	var best := Vector3(side * 10, 0, z)
	var most := -INF
	for x in range(-11, 12):
		for dz in [-2.0, 0.0, 2.0]:
			var p := Vector3(x, 0, z + dz)
			var d := _path.get_closest_point(p).distance_to(p)
			var v := minf(d, 4.2) - absf(p.x) * .05 - absf(dz) * .1 + (.3 if signf(p.x) == side else 0.0)
			if v > most: most = v; best = p
	return best

func _pack() -> Vector3:
	var p := Vector3.ZERO
	var far := -INF
	for s in seats:
		p += av[s.id].position
	return p / maxf(1, seats.size())

func _say(line: String):
	var k := 1.0 if host.touch else clampf(get_viewport().get_visible_rect().size.y / 800.0, .7, 2.0)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	c.offset_top = -170 * k; c.offset_bottom = -26 * k
	if host.touch: host.touch.frame(_ui, 920.0, 224.0).add_child(c)
	else: _ui.add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", KIT.card(KIT.PAPER, int(26 * k), KIT.INK, 0, int(18 * k)))
	c.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var next := CATALOG.of(host.plan.games[host.plan.at])
	for l in [KIT.label("Stop %d of %d  ·  %s" % [host.plan.at + 1, host.plan.games.size(), next.place], int(19 * k), Color(next.color).darkened(.2)), KIT.label(line, int(27 * k), KIT.INK)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	v.add_child(BUTTON.row([["a", "Go on"]], k * .85, false))
	_bubble = c
	c.modulate.a = 0

func _process(dt: float):
	if host.curtain.closed and _t == 0.0: _camera(1.0)
	elif not get_tree().paused: _t += dt
	_carrot.rotation.y += dt * 1.6
	var moving := false
	var wait := 2.6 if _first else .9
	if _t > wait:
		for s in seats:
			var h: Array = _hop[s.id]
			if h[0] >= h[1]: continue
			moving = true
			h[2] += dt * 3.2
			var a = av[s.id]
			var k: float = minf(1, h[2])
			var from := _stone(h[0]) + (_aside(s, h[0]) if h[0] == s.get_meta("from", -1) else Vector3.UP * .13)
			var to := _stone(h[0] + 1) + (_aside(s, h[1]) if h[0] + 1 == h[1] else Vector3.UP * .13)
			a.position = from.lerp(to, k) + Vector3.UP * sin(k * PI) * .8
			a.body.rotation.y = lerp_angle(a.body.rotation.y, _ahead(h[0]), 1 - exp(-12 * dt))
			a.clip = "motion/jump_rise" if k < .5 else "motion/jump_fall"
			if k >= 1.0:
				h[0] += 1; h[2] = 0.0
				a.clip = ""
				sound("hop", a.position, -10, 1.0 + h[0] * .012)
				puff(a.position, 3)
	_camera(dt)
	_still_t = 0.0 if moving else _still_t + dt
	if _bubble and _t > wait: _bubble.modulate.a = move_toward(_bubble.modulate.a, 1, dt * 4)
	_calm = _t > wait + .4 and not moving
var _calm := false

func _physics_process(_dt: float):
	if remote or _done or not _calm: return
	for s in host.humans(): if s.hit("a"): _go(); return
	if _still_t > (3.0 if not host.auto.is_empty() else 14.0): _go()

func _go():
	_done = true
	sound("yes")
	done.emit(true)

func _camera(dt: float):
	var to := _pack() if not _first or _t > 1.2 else _stone(_stones)
	_look = _look.lerp(to, 1 - exp(-(2.2 if _first else 3.0) * dt))
	var wide := 0.0
	for s in seats: wide = maxf(wide, av[s.id].position.distance_to(_pack()))
	var d := clampf(15.0 + wide * 1.4, 16, 27)
	var b := Basis.from_euler(Vector3(deg_to_rad(-40), 0, 0))
	cam.global_transform = Transform3D(b, _look + Vector3(0, .2, .8) + b.z * d)
