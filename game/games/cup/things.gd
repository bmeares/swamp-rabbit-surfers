extends Node3D
## Carrot crates and what comes out of them: a rolling peach, a soap puddle, a carrot (boost), an umbrella (shield), a row of ducks.
const KIT := preload("res://games/kit.gd")
const CLAY := preload("res://games/cup/clay.gd")
const KINDS := ["peach", "soap", "ducks", "big"]
const MOST := {"peach": 10, "soap": 10, "ducks": 3, "big": 3}
var race: Node
var track: RefCounted
var out := []                   # {kind, way, i, t, x, s, vx, life, owner, goal, node}
var _pool := {}
var _crates := []
var _t := 0.0

func build(r: Node):
	race = r; track = r.track
	var crate := _crate()
	for c in track.crates:
		var n := KIT.put(self, crate, c.pos, CLAY.paint())
		n.visibility_range_end = 120
		n.visibility_range_begin = 3.2          # never in front of the lens
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		_crates.append(n)
	for k in KINDS:
		_pool[k] = []
		for i in MOST[k]:
			var n: Node3D
			match k:
				"peach": n = KIT.put(self, peach(), Vector3.ZERO, CLAY.paint())
				"big": n = KIT.put(self, peach(), Vector3.ZERO, CLAY.paint())
				"soap": n = KIT.put(self, _soap(), Vector3.ZERO, CLAY.paint())
				"ducks":
					n = Node3D.new()
					add_child(n)
					for q in 5: KIT.put(n, duckling(), Vector3([0.0, -.8, .8, -.5, .6][q], 0, [0.0, .9, 1.1, 2.0, 2.3][q]), CLAY.paint())
			if k == "big": n.scale = Vector3.ONE * 4.0
			n.visible = false
			_pool[k].append(n)

func _take(kind: String) -> Node3D:
	for n in _pool[kind]: if not n.visible: return n
	for q in out: if q.kind == kind: drop(q); return q.node
	return null
func drop(q: Dictionary): q.node.visible = false; out.erase(q)

func add(kind: String, way: int, s: float, x: float, owner := -1, goal := -1) -> Dictionary:
	var n := _take(kind)
	var w = track.ways[way]
	var q := {"kind": kind, "way": way, "s": fposmod(s, w.length) if way == 0 else s, "x": x, "vx": 0.0, "life": {"peach": 5.0, "soap": 45.0, "ducks": 7.0, "big": 60.0}[kind], "age": 0.0, "owner": owner, "goal": goal, "node": n}
	out.append(q)
	_lay(q)
	n.visible = true
	if n.is_inside_tree(): n.reset_physics_interpolation()
	return q

func _lay(q: Dictionary):
	var w = track.ways[q.way]
	var i := int(q.s / w.step)
	var y: float = track.surface(q.way, w.idx(i), q.s / w.step - i, q.x)
	var p: Vector3 = w.spot(q.s, q.x)
	if y > -INF: p.y = y
	var yaw: float = w.yaw(q.s)
	match q.kind:
		"peach":
			q.node.position = p + Vector3.UP * .42
			q.node.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -q.s / .42)
		"big":
			q.node.position = p + Vector3.UP * 1.68
			q.node.basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -q.s / 1.68)).scaled(Vector3.ONE * 4.0)
		"soap":
			q.node.position = p + Vector3.UP * .03
			q.node.rotation = Vector3(0, yaw + q.x, 0)
		"ducks":
			q.node.position = p + Vector3.UP * (.55 + .1 * sin(q.age * 9))
			q.node.rotation = Vector3(0, yaw - q.vx * .04, 0)

func tick(dt: float):
	for c in track.crates: c.back = maxf(0, c.back - dt)
	for k in race.karts.values():
		if k.item != "" or k.item_wait > 0 or k.wet > 0 or k.done_at >= 0: continue
		for c in track.crates:
			if c.back <= 0 and c.way == k.way and c.pos.distance_squared_to(k.pos + Vector3.UP * .9) < 2.6:
				c.back = 4.0
				race.picked(k, c.pos)
				break
	for q in out.duplicate():
		q.age += dt; q.life -= dt
		if q.life <= 0: drop(q); continue
		var w = track.ways[q.way]
		var i: int = w.idx(int(q.s / w.step))
		match q.kind:
			"peach":
				q.s += 36.0 * dt; q.x += q.vx * dt
				if q.x > w.wr[i] - .4 or q.x < -w.wl[i] + .4: q.vx *= -.8; q.x = clampf(q.x, -w.wl[i] + .4, w.wr[i] - .4)
			"big":
				q.s += 9.0 * dt; q.x = sin(q.age * .7 + q.owner) * (w.half[i] - 2.2)
			"ducks":
				q.s += 38.0 * dt
				var g = race.karts.get(q.goal)
				if g:
					var to: float = fposmod(g.s - q.s, track.main.length)
					if to < 34 or to > track.main.length - 4:
						q.vx = clampf((g.x if g.way == q.way else 0.0) - q.x, -1, 1) * 9.0
						if to > track.main.length - 4: q.s -= 30.0 * dt
					else: q.vx = (w.line[i] - q.x) * 2.0
					q.x += q.vx * dt
		if q.way == 0: q.s = fposmod(q.s, w.length)
		elif q.s >= w.length: q.way = 0; q.s = w.s1; q.x = 0.0
		_lay(q)
		var r: float = {"peach": 1.15, "soap": 1.35, "ducks": 1.5, "big": 2.3}[q.kind]
		for k in race.karts.values():
			if k.done_at >= 0: continue
			if k.seat.id == q.owner and q.kind != "big" and (q.age < .6 or q.kind == "ducks"): continue
			if k.pos.y - q.node.position.y > (1.0 if q.kind != "big" else 3.2): continue       # hopped over it
			var d: Vector3 = k.pos - q.node.position
			if Vector2(d.x, d.z).length_squared() > r * r: continue
			race.struck(k, q)
			if q.kind == "big": k.kick += Vector3(d.x, 0, d.z).normalized() * 5
			else: drop(q); break

func frame(dt: float):
	_t += dt
	for i in _crates.size():
		var c: Dictionary = track.crates[i]
		var n: MeshInstance3D = _crates[i]
		n.visible = c.back <= 0
		var s := minf(1.0, n.scale.x + dt * 5) if n.visible else .05
		n.scale = Vector3.ONE * s
		n.position = c.pos + Vector3.UP * sin(_t * 2.4 + i) * .1
		n.rotation.y = _t * 1.5 + i * .8

# ---- how they look
static var _m := {}
static func peach() -> Mesh:
	if not _m.has("peach"):
		var c := CLAY.new()
		c.ball(Vector3.ZERO, Vector3(.42, .42, .42), Color("d95f3a"), Color("f9b26a"), 14, 9)
		c.pole(Vector3(0, .38, 0), .035, .16, Color("6f4d39"))
		c.ball(Vector3(.14, .47, 0), Vector3(.17, .04, .08), Color("4d8a3a"), Color("7fb04c"), 8, 4)
		_m.peach = c.mesh()
	return _m.peach
static func duckling() -> Mesh:
	if not _m.has("duck"):
		var c := CLAY.new()
		var y := Color("f8c93f")
		c.ball(Vector3(0, 0, .05), Vector3(.3, .25, .38), y.darkened(.22), y, 11, 7)
		c.ball(Vector3(0, .32, -.2), Vector3(.21, .21, .21), y.darkened(.08), y.lightened(.12), 10, 7)
		c.ball(Vector3(0, .28, -.43), Vector3(.1, .045, .12), Color("e2701f"), Color("f49238"), 8, 4)
		for x in [-.12, .12]: c.ball(Vector3(x, .38, -.36), Vector3.ONE * .035, Color(.1, .07, .05, .5), null, 6, 4)
		for x in [-.27, .27]: c.ball(Vector3(x, .05, .08), Vector3(.08, .15, .24), y.darkened(.12), y.lightened(.05), 8, 5)
		c.ball(Vector3(0, .12, .42), Vector3(.1, .09, .13), y, null, 7, 4)
		_m.duck = c.mesh()
	return _m.duck
static func _soap() -> Mesh:
	if not _m.has("soap"):
		var c := CLAY.new()
		var r := RandomNumberGenerator.new()
		r.seed = 4
		var w := CLAY.a(Color("bfe6f2"), .5)
		for q in [[0, 0, 1.05], [.75, .3, .55], [-.7, .35, .6], [.2, -.75, .55], [-.3, .8, .45], [-.55, -.5, .5]]: c.turned(Vector3(q[0], 0, q[1]), [[q[2], -.02], [q[2] * .97, .03], [q[2] * .8, .05], [0, .055]], 14, w.darkened(.06), w)
		for i in 9: c.ball(Vector3(r.randf_range(-.9, .9), .06, r.randf_range(-.8, .8)), Vector3.ONE * r.randf_range(.07, .2), Color(.75, .92, .97, .5), Color(1, 1, 1, .5), 8, 5)
		_m.soap = c.mesh()
	return _m.soap
static func _crate() -> Mesh:
	if not _m.has("crate"):
		var c := CLAY.new()
		var a := Color("b97f4f")
		c.box(Vector3(0, -.42, 0), Vector3(.86, .74, .86), Color("5a3a26"), Color("6e4a30"), .04)
		for y in [-.42, -.16, .1]:
			for z in [-.45, .45]: c.box(Vector3(0, y, z), Vector3(1.0, .2, .07), a.darkened(.12), a.lightened(.08), .025)
			for x in [-.45, .45]: c.box(Vector3(x, y, 0), Vector3(.07, .2, .92), a.darkened(.12), a.lightened(.08), .025)
		for x in [-.45, .45]: for z in [-.45, .45]: c.box(Vector3(x, -.46, z), Vector3(.13, .84, .13), a.darkened(.25), a, .03)
		for q in [[0, 0, 0], [-.2, .18, .5], [.22, .12, -.5], [.05, -.24, .3]]:
			var b := Basis(Vector3.BACK, q[2])
			c.turned(Vector3(q[0], .18, q[1]), [[.0, -.1], [.13, .1], [.17, .24], [.1, .34], [0, .36]], 10, Color("e06a1e"), Color("f8963f"), b)
			for l in 3: c.stick(Vector3(q[0], .18, q[1]) + b * Vector3(0, .33, 0), Vector3(q[0], .18, q[1]) + b * Vector3(cos(l * 2.1) * .14, .68, sin(l * 2.1) * .14), .035, Color("5f9a3f"), 5, Color("8fbf52"))
		_m.crate = c.mesh()
	return _m.crate
