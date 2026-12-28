extends "res://games/stage.gd"
## The Greenville Cup: three laps in toy karts. Rules, pictures for everybody, places. The rest is in kart.gd (driving), track.gd and way.gd
## (the road), land.gd (what it looks like), brain.gd (computers), things.gd (items), body.gd, eye.gd, panel.gd.
const TRACK := preload("res://games/cup/track.gd")
const KART := preload("res://games/cup/kart.gd")
const BODY := preload("res://games/cup/body.gd")
const EYE := preload("res://games/cup/eye.gd")
const BRAIN := preload("res://games/cup/brain.gd")
const PANEL := preload("res://games/cup/panel.gd")
const LAPS := 3
const ITEMS := ["peach", "soap", "carrot", "umbrella", "ducks"]
var track: TRACK
var land: Node3D
var things: Node3D
var karts := {}                 # seat id -> kart.gd
var bodies := {}
var brains := {}
var eyes := []                  # [camera, kart, viewport or null, panel]
var order := []                 # karts, first to last
var dodge := []                 # puddles, for the computers
var calm := false
var auto_gas := false
var env: Environment
var built := []                  # ms for land, place, rest
var _over := 0.0                # s since the first person was in
var _finishers := []            # people over the line this tick, awaiting the other karts
var _last_lap := false
var _marks: MultiMesh
var _mark_i := 0
var _look_t := 0.0
var _layer: CanvasLayer
var _hums := []
var _place_named := {"trail": "res://games/cup/trail.gd", "main": "res://games/cup/street.gd", "falls": "res://games/cup/falls.gd"}

func build():
	split = true
	clock = INF
	var t0 := Time.get_ticks_msec()
	calm = preload("res://player/feel_prefs.gd").reduce_motion()
	var info: Dictionary = get_meta("info")
	auto_gas = info.get("auto_gas", false)
	var id: String = info.track
	track = TRACK.new(preload("res://games/cup/plans.gd").of(id))
	land = preload("res://games/cup/land.gd").new()
	add_child(land)
	land.race = self
	var here := seats.filter(func(q): return q.kind == SEAT.HUMAN).size()
	land.thrift = 1.0 if here < 2 else (.8 if here == 2 else (.62 if here <= 4 else .5))      # small pictures need less in the distance
	load(_place_named[id]).new().build(self, land)
	built.append(Time.get_ticks_msec() - t0)
	land.plant()
	land.save_far()
	built.append(Time.get_ticks_msec() - t0)
	guests([Vector3.ZERO])
	_line_up()
	things = preload("res://games/cup/things.gd").new()
	add_child(things)
	things.build(self)
	_make_marks()
	_pictures()
	_make_hums()
	built.append(Time.get_ticks_msec() - t0)

func _line_up():
	# people start in the middle of the field, in seat order; the computers around them
	var grid := seats.duplicate()
	grid.sort_custom(func(a, b): return int(a.human()) < int(b.human()) if a.human() != b.human() else a.id < b.id)
	var cpus := grid.filter(func(q): return not q.human())
	var folk := grid.filter(func(q): return q.human())
	grid = cpus.slice(0, cpus.size() / 2) + folk + cpus.slice(cpus.size() / 2)
	var len := track.main.length
	for n in grid.size():
		var s = grid[n]
		var k := KART.new()
		k.race = self; k.seat = s; k.track = track
		add_child(k)
		k.put(0, len - 3.6 - n * 1.9, [-2.7, 2.7][n % 2] if grid.size() < 9 else [-3.6, 0.0, 3.6][n % 3])
		k.lap = -1; k.s = track.lap_s(0, k.i, k.t); k.way_s = k.s - len
		if not s.human(): k.help = 0.0
		elif get_meta("info").get("strong_steering", false): k.help = .95
		k.place = n + 1
		karts[s.id] = k
		order.append(k)
		var b := BODY.new()
		k.add_child(b)
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		b.build(k, av[s.id])
		b.on_layer(1 << (4 + n))
		bodies[s.id] = b
		brains[s.id] = BRAIN.new(s.level if not s.human() else 1, 100 + s.id * 7 + rng.randi() % 50)

# ---------------------------------------------------------------- the pictures
func _pictures():
	var mine := seats.filter(func(q): return q.kind == SEAT.HUMAN)
	var n := mine.size()
	_layer = CanvasLayer.new()
	_layer.layer = 1
	add_child(_layer)
	var full := get_viewport().get_visible_rect().size
	cam = EYE.new()
	cam.calm = calm
	add_child(cam)
	cam.current = true
	if n <= 1:
		cam.kart = karts[mine[0].id] if n == 1 else order[0]
		if n == 1: av[mine[0].id].tag.visible = false
		eyes.append([cam, cam.kart, null, _panel(cam.kart, Rect2(Vector2.ZERO, full), full.y / 800.0) if n == 1 else null])
		var course := _map(Rect2(full.x - 190 * full.y / 800, full.y - 190 * full.y / 800, 176 * full.y / 800, 176 * full.y / 800))
		if n == 1 and host.get("touch"):
			var fit := _fit_touch.bind(eyes[0][3], course)
			host.touch.area_changed.connect(fit)
			fit.call(host.touch.area)
			if hud: hud.visibility_changed.connect(func(): _layer.visible = hud.visible)
		return
	# one picture for each person here; from 5 on smaller ones, up to twelve
	var grid := Vector2i(1, 2) if n == 2 else (Vector2i(2, 2) if n <= 4 else (Vector2i(3, 2) if n <= 6 else (Vector2i(3, 3) if n <= 9 else Vector2i(4, 3))))
	# In a grid, leave a shared strip below the item icons of the bottom row.
	var screen := full
	if n > 2 and get_meta("info").get("keep_hints", false): full.y -= 60 * full.y / 800
	var gap := 4.0
	var size := ((full - Vector2(grid - Vector2i.ONE) * gap) / Vector2(grid)).floor()
	get_viewport().disable_3d = true
	var back := ColorRect.new()
	back.color = KIT.INK
	back.size = screen
	_layer.add_child(back)
	for i in n:
		var at := Vector2(i % grid.x, i / grid.x) * (size + Vector2.ONE * gap)
		var v := SubViewport.new()
		v.size = Vector2i(size)
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		v.handle_input_locally = false
		add_child(v)
		host._picture(v)
		if n > 4: v.msaa_3d = Viewport.MSAA_DISABLED; v.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
		var e := EYE.new()
		e.calm = calm
		e.wide = n == 2
		e.kart = karts[mine[i].id]
		if i < 4:                # nobody needs their own name over their head
			av[mine[i].id].tag.layers = 1 << (16 + i)
			e.not_me = 1 << (16 + i)
		v.add_child(e)
		e.current = true
		var t := TextureRect.new()
		t.texture = v.get_texture()
		t.position = at
		t.size = size
		_layer.add_child(t)
		eyes.append([e, e.kart, v, _panel(e.kart, Rect2(at, size), full.y / 800.0 * (.8 if n <= 4 else (.62 if n <= 6 else .5)))])
		eyes[-1][3].mirror = i % grid.x == grid.x - 1 and grid.x > 1
		eyes[-1][3].low = i / grid.x == grid.y - 1
	var m := 168.0 * full.y / 800
	if n == 3: _map(Rect2(Vector2(1, 1) * (size + Vector2.ONE * gap) + size * .5 - Vector2.ONE * size.y * .45, Vector2.ONE * size.y * .9))
	elif n == 2: _map(Rect2(full.x - m - 10, full.y * .5 - m * .5, m, m))
	elif n in [4, 6]: _map(Rect2((full - Vector2(m, m)) * .5, Vector2(m, m)))
	elif n < grid.x * grid.y:         # in the free place
		var side := minf(size.x, size.y) * .9
		_map(Rect2(Vector2(grid - Vector2i.ONE) * (size + Vector2.ONE * gap) + (size - Vector2.ONE * side) * .5, Vector2.ONE * side))

func _panel(k, r: Rect2, scale: float) -> Control:
	var p := PANEL.new()
	p.race = self; p.kart = k; p.k = scale
	p.position = r.position; p.size = r.size
	_layer.add_child(p)
	return p
func _map(r: Rect2) -> Control:
	var m := preload("res://games/cup/map.gd").new()
	m.race = self
	m.position = r.position; m.size = r.size
	_layer.add_child(m)
	return m

# In a single touch view the two lower corners belong to the driver's thumbs.
func _fit_touch(area: Rect2, panel: Control, course: Control):
	var k := preload("res://games/touch.gd").scale_for(area)
	panel.touch = true
	panel.position = area.position
	panel.size = area.size
	panel.k = k
	course.size = Vector2.ONE * 192 * k
	course.position = Vector2(area.end.x, area.position.y) + Vector2(-208, 144) * k

func _exit_tree():
	get_viewport().disable_3d = false

# ---------------------------------------------------------------- the rules
func start():
	for s in seats:
		var k = karts[s.id]
		var t: float = k.held_t
		if not s.human(): t = rng.randf_range(.05, [2.6, 1.6, .9][s.level])
		if t > .06 and t < .85:       # the gas in time with GO
			k.give_boost(1.0)
			if s.human(): sound("boost", k.pos); s.rumble(.3, .4, .2)
		k.v = 4.0 if t > .06 else 0.0

func steer(s, _a, dt: float):
	var k = karts[s.id]
	if s.kind == SEAT.CPU or k.done_at >= 0: return        # these are driven in tick
	var gas := maxf(s.gas, 1.0 if s.held("a") else 0.0)
	# Only after GO. Leave the starting boost to the driver and let LT brake or reverse.
	if auto_gas and not s.gone: gas = 0.0 if s.brake > .1 else 1.0
	k.drive(s.move.x, gas, s.brake, s.hit("rb"), s.held("rb"), dt)
	if s.hit("x"): use(k)

func think(s, _a, dt: float): _auto(karts[s.id], dt)

func _auto(k, dt: float):
	var o: Array = brains[k.seat.id].drive(k, self, dt)
	var s = k.seat
	if s.human():             # somebody who is in: the kart rolls on by itself
		k.drive(o[0], o[1] * .75, o[2], false, false, dt)
		return
	s.put(Vector2(o[0], 0), o[3], o[1], o[2])
	k.drive(s.move.x, s.gas, s.brake, s.hit("rb"), s.held("rb"), dt)
	if s.hit("x"): use(k)

func tick(dt: float):
	for k in order: if k.done_at >= 0 and k.seat.human() and k not in _finishers: _auto(k, dt)
	_rules(dt)
	var people := seats.filter(func(q): return q.human())
	var judge := people if not people.is_empty() else seats
	var home := judge.filter(func(q): return karts[q.id].done_at >= 0)
	if not home.is_empty(): _over += dt
	elif people.size() < seats.size() and order.all(func(k): return k.seat.human() or k.done_at >= 0): _over += dt * .6      # only people are still out there: 40 s for them
	if home.size() == judge.size() and _over > 1.0:
		_over = maxf(_over, 23.0)
	# Somebody on the last lap gets to see the flag: a grown-up and a child can be half a minute apart.
	var nearly := people.any(func(q): return karts[q.id].done_at < 0 and karts[q.id].lap == LAPS - 1)
	if _over > (40.0 if nearly else 25.0) or time > 420: finish()

func _rules(dt: float):
	things.tick(dt)
	dodge = things.out.filter(func(q): return q.kind == "soap")
	_bump()
	order.sort_custom(func(a, b):
		if a.done_at >= 0 and b.done_at >= 0:
			return a.place < b.place if a.done_at == b.done_at else a.done_at < b.done_at
		if a.done_at >= 0 or b.done_at >= 0: return a.done_at >= 0
		return a.way_s > b.way_s)
	var best: float = order[0].way_s
	var folk := order.filter(func(q): return q.seat.human() and q.done_at < 0)
	for i in order.size():
		var k = order[i]
		k.place = i + 1
		if k.done_at >= 0: continue
		if k.item_wait > 0:
			k.item_wait -= dt
			if k.item_wait <= 0: k.item = _lot(k); if k.seat.human(): sound("pick", k.pos)
		# computers wait a little for people and hurry a little after them, never more than 6 %
		if not k.seat.human():
			var to := 1.0
			if not folk.is_empty():
				var d: float = k.way_s - folk[0].way_s
				to = clampf(1.0 - d * .0011, .94, 1.06)
			k.catch_up = move_toward(k.catch_up, to * [.93, .975, 1.0][k.seat.level], dt * .05)
		else: k.catch_up = 1.0 + clampf((best - k.way_s) * .0004, 0, .05)
		for p in track.pads:
			if k.seat.brake > .1: break
			if p.way != k.way or not k.on_ground or absf(k.x - p.x) > 1.75: continue
			if absf((k.i + k.t) * track.ways[k.way].step - p.s) < 2.4:
				if k.boost < .55 and k.seat.human(): sound("boost", k.pos, -4); k.seat.rumble(.2, .4, .15)
				k.give_boost(.9)
		_slipstream(k, dt)
	for k in _finishers:
		sound("win" if k.place == 1 else "goal")
		confetti(k.pos + Vector3.UP * 2, 60 if k.place <= 3 else 24, 5)
		cheer_crowd(3)
		if k.place <= 3: av[k.seat.id].cheer(true); bodies[k.seat.id]._cheer = 9.0
	_finishers.clear()

func _slipstream(k, dt: float):
	var got := false
	if k.v > 14:
		for q in order:
			if q == k or q.done_at >= 0 or q.v < 12: continue
			var d: Vector3 = q.pos - k.pos
			if d.length_squared() < 130 and d.length_squared() > 6 and d.normalized().dot(k.dir()) > .965: got = true; break
	k.draft = minf(1.4, k.draft + dt) if got else maxf(0, k.draft - dt * 2.5)

func _bump():
	for a in order.size():
		var k = order[a]
		if k.wet > 0 or k.done_at >= 0: continue
		for b in range(a + 1, order.size()):
			var q = order[b]
			if q.wet > 0 or q.done_at >= 0: continue
			var d: Vector3 = q.pos - k.pos
			if absf(d.x) > 1.6 or absf(d.z) > 1.6 or absf(d.y) > 1.2: continue
			d.y = 0
			var l := d.length()
			if l > 1.55: continue
			d = d / l if l > .01 else k.dir().rotated(Vector3.UP, PI / 2)
			var push := (1.55 - l) * .5
			k.pos -= d * push; q.pos += d * push
			var hit: float = ((k.dir() * k.v + k.kick) - (q.dir() * q.v + q.kick)).dot(d)
			if hit > .5:
				var f := minf(6.0, 1.2 + hit * .5)
				k.kick -= d * f * .5; q.kick += d * f * .5
				if hit > 2.5: q.v += minf(2.0, hit * .2) * maxf(0, d.dot(q.dir())); k.v -= minf(2.0, hit * .2) * maxf(0, d.dot(k.dir()))
				if hit > 1.5:
					if k.seat.human() or q.seat.human(): sound("bump", (k.pos + q.pos) * .5, -10 + minf(6, hit))
					burst((k.pos + q.pos) * .5 + Vector3.UP * .5, KIT.PAPER, 4, 3)
					k.seat.rumble(.2, .3, .08); q.seat.rumble(.2, .3, .08)

## Fair by place: in front you get something to defend yourself, at the back something to catch up.
func _lot(k) -> String:
	var t: float = (k.place - 1.0) / maxf(1, order.size() - 1)
	var w := {"soap": 3.0 - 2.4 * t, "umbrella": 2.6 - 1.6 * t, "peach": 1.4 + 1.6 * t, "carrot": .5 + 3.4 * t, "ducks": 2.6 if t > .6 and order.size() > 2 else 0.0}
	var sum := 0.0
	for q in w: sum += w[q]
	var r := rng.randf() * sum
	for q in w:
		r -= w[q]
		if r <= 0: return q
	return "carrot"

func picked(k, at: Vector3):
	k.item_wait = 1.0 if not _last_lap else .5
	burst(at, KIT.HONEY, 12, 5)
	if k.seat.human(): sound("coin", at, -3)

func use(k):
	if k.item == "" or k.spin > 0 or k.wet > 0: return
	var id: String = k.item
	k.item = ""
	var s: float = (k.i + k.t) * track.ways[k.way].step
	match id:
		"carrot":
			k.give_boost(1.7)
			sound("power", k.pos)
			burst(k.pos + Vector3.UP * .5, KIT.RUST, 10, 5)
		"umbrella":
			k.shield = 9.0
			sound("pop", k.pos)
		"peach":
			var q: Dictionary = things.add("peach", k.way, s + 2.0, k.x, k.seat.id)
			var w = track.ways[k.way]
			q.vx = 36.0 * sin(clampf(angle_difference(k.yaw, w.yaw(s)), -.45, .45))
			sound("throw", k.pos)
		"soap":
			things.add("soap", k.way, maxf(.5, s - 2.4) if k.way else s - 2.4, k.x, k.seat.id)
			sound("squeak", k.pos)
		"ducks":
			things.add("ducks", 0, k.s + 3.0, k.x if k.way == 0 else 0.0, k.seat.id, order[k.place - 2].seat.id if k.place > 1 else k.seat.id)
			sound("quack", k.pos)

func struck(k, q: Dictionary):
	var by = karts.get(q.owner) if q.kind != "big" else null
	if q.kind == "ducks": burst(k.pos + Vector3.UP, KIT.HONEY, 18, 6); sound("quack", k.pos)
	if not k.hurt(1.0 if q.kind != "soap" else .8): return
	sound("bonk" if q.kind != "soap" else "squeak", k.pos)
	burst(k.pos + Vector3.UP * .8, KIT.RUST if q.kind in ["peach", "big"] else Color("cdeef7"), 14, 6)
	pop("Bonk!" if q.kind != "soap" else "Whoops!", k.pos + Vector3.UP * 1.9, KIT.GOLD, 26)
	if by and by != k: by.seat.rumble(.2, .2, .1)
	shake(.2)

# ---- what a kart tells
func near_ramp(k) -> bool:
	if not k.on_ground: return false
	var at: float = (k.i + k.t) * track.ways[k.way].step
	for r in track.ramps: if r.way == k.way and at > r.s + r.len * .4 and at < r.s + r.len + .5 and absf(k.x - r.x) < r.wide: return true
	return false
func tricked(k): bodies[k.seat.id].trick()
func came_back(k):
	for e in eyes: if e[1] == k: e[0].cut()
func keep_off(k, level: int) -> float:       # goes around whoever is right in front
	if level == 0: return 0.0
	for q in order:
		if q == k or q.way != k.way or absf(q.pos.y - k.pos.y) > 2.0: continue
		var ds: float = q.s - k.s
		if ds > 1 and ds < 9 and absf(q.x - k.x) < 1.5 and k.v > q.v - 1: return 2.2 if k.x >= q.x else -2.2
	return 0.0
func good_moment(k, id: String, level: int) -> bool:
	match id:
		"peach":
			for q in order: if q != k and q.way == k.way and q.s - k.s > 4 and q.s - k.s < [40, 32, 26][level] and absf(q.x - k.x) < 3.5: return true
			return false
		"soap": return level == 0 or order.any(func(q): return q != k and k.s - q.s > 3 and k.s - q.s < 22) or rng.randf() < .1
		"carrot":
			for q in 7: if absf(track.main.bend[track.main.idx(k.i + q)]) > 1.0 / 28: return false
			return k.way == 0
	return true

func crossed(k, after_line: float):
	if k.lap >= LAPS:
		k.done_at = time - after_line
		k.item = ""; k.item_wait = 0; k.shield = 0
		if k.seat.human(): _finishers.append(k)
	elif k.lap > 0 and k.seat.human(): sound("last" if k.lap == LAPS - 1 else "lap")
	if k.lap == LAPS - 1 and not _last_lap:       # the leader's last lap: three giant peaches get loose
		_last_lap = true
		for i in 3: things.add("big", 0, track.main.length * (.3 + .24 * i), 0.0, i * 2)
		host.cue(["hurry", true])
		if k.seat.human(): cheer_crowd(2.5)

func lap_of(k) -> int: return clampi(k.lap + 1, 1, LAPS)
func points() -> Dictionary:
	var out := {}
	for i in order.size(): out[order[i].seat.id] = 12 - i
	return out
static func clock_text(t: float) -> String: return "%d:%04.1f" % [int(t / 60), fmod(floorf(t * 10) / 10, 60)]
func result_text(s) -> String:
	var k = karts[s.id]
	return clock_text(k.done_at) if k.done_at >= 0 else "lap %d" % lap_of(k)

## Sounds of the race are heard by whoever is near, wherever their picture is.
func sound(id: String, at = null, db := 0.0, pitch := 1.0):
	if at is Vector3:
		var d := INF
		for s in seats: if s.human() and karts.has(s.id): d = minf(d, karts[s.id].pos.distance_to(at))
		if d == INF: d = order[0].pos.distance_to(at)
		if d > 34: return
		db -= d * .55
	super(id, null, db, pitch)

# ---------------------------------------------------------------- after the flag, and before it
func _physics_process(dt: float):
	if remote and not karts.is_empty():
		if _news: _news = false
		else: for k in order: k.coast(dt)
	if remote or karts.is_empty(): return
	if ended and not playing:            # everybody rolls on
		for k in order: _auto_end(k, dt)
	elif not playing:
		for s in seats:
			var on: bool = s.human() and (s.gas > .3 or s.held("a"))
			karts[s.id].held_t = karts[s.id].held_t + dt if on else 0.0
func _auto_end(k, dt: float):
	var o: Array = brains[k.seat.id].drive(k, self, dt)
	k.drive(o[0], o[1] * .55, o[2], false, false, dt)

func frame(dt: float):
	things.frame(dt)
	for e in eyes:
		e[0].follow(dt, not playing and not ended)
		e[0].see(karts, bodies)
	if eyes[0][2] != null: cam.global_transform = eyes[0][0].global_transform
	elif eyes[0][3] == null and playing and fmod(time, 9.0) < dt: cam.kart = order[mini(int(time / 9.0) % 4, order.size() - 1)]; cam.cut()
	for id in karts:
		var k = karts[id]
		var b = bodies[id]
		var d := INF
		for e in eyes: d = minf(d, e[0].global_position.distance_squared_to(k.position))
		b.near = d < 45 * 45
		b.frame(dt, fx, calm)
		if av[id].is_processing() != (d < 55 * 55): av[id].set_process(d < 55 * 55); av[id].anim.active = d < 55 * 55
		if b.near and k.on_ground and absf(k.v) > 8 and (k.drift != 0 or k.spin > 0): _mark(b)
	for c in land.live: c.call(dt)
	_look_t -= dt
	if _look_t <= 0:            # people beside the road move only while somebody is near them
		_look_t = .25
		for c in _crowd:
			var on: bool = eyes.any(func(e): return e[0].global_position.distance_squared_to(c[1].global_position) < 65 * 65)
			if c[0].active != on: c[0].active = on
	_hum(dt)

# ---- marks of the tires: one pool for all
func _make_marks():
	_marks = MultiMesh.new()
	_marks.transform_format = MultiMesh.TRANSFORM_3D
	var q := PlaneMesh.new()
	q.size = Vector2(.2, 1)
	_marks.mesh = q
	_marks.instance_count = 520
	for i in 520: _marks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * .001), Vector3(0, -50, 0)))
	var n := MultiMeshInstance3D.new()
	n.multimesh = _marks
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(.12, .09, .08, .3)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	n.custom_aabb = AABB(Vector3.ONE * -400, Vector3.ONE * 800)
	add_child(n)
var _mark_at := {}
func _mark(b):
	var g: Transform3D = b.global_transform
	for x in [-.54, .54]:
		var p := g * Vector3(x, .03, .62)
		var key := [b, x]
		var was: Vector3 = _mark_at.get(key, p)
		var l := was.distance_to(p)
		if l < .45 and _mark_at.has(key): continue
		_mark_at[key] = p
		if l > 2.0 or l < .1: continue
		var z := (was - p) / l
		var right := g.basis.y.cross(z).normalized()
		_marks.set_instance_transform(_mark_i, Transform3D(Basis(right, g.basis.y, z * l), (was + p) * .5))
		_mark_i = (_mark_i + 1) % 520

# ---- a soft hum for each person's kart
func _make_hums():
	var n := 11025
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var t := i / 22050.0
		var a := 0.0
		for q in [[60.0, .5], [120.0, .3], [180.0, .12], [30.0, .22], [240.0, .06]]: a += sin(TAU * q[0] * t) * q[1]
		a *= .8 + .2 * sin(TAU * 30.0 * t)
		data.encode_s16(i * 2, int(clampf(a, -1, 1) * 15000))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 22050
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	w.data = data
	for e in eyes:
		if e[3] == null: continue
		var p := AudioStreamPlayer.new()
		p.stream = w
		p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
		p.volume_db = -60
		add_child(p)
		p.play()
		_hums.append([p, e[1]])
func _hum(dt: float):
	for h in _hums:
		var k = h[1]
		var f := clampf(absf(k.v) / 22.0, 0, 1.4)
		h[0].pitch_scale = lerpf(h[0].pitch_scale, .8 + f * .95 + (.12 if k.drift != 0 else 0.0) + (.1 if not k.on_ground else 0.0), 1 - exp(-8 * dt))
		h[0].volume_db = lerpf(h[0].volume_db, (-33.0 + 5.0 * f if not ended else -60.0) - 2.0 * (_hums.size() - 1), 1 - exp(-5 * dt))

# ---------------------------------------------------------------- for friends far away
func save_state() -> Dictionary:
	return {"k": order.map(func(k): return [k.seat.id, k.pos, k.yaw, k.v, k.way, k.i, k.t, k.x, k.steer, k.drift, k.drift_t, k.boost, k.spin, k.safe, k.shield, k.wet, k.lap, k.done_at, k.item, k.item_wait, k.on_ground, k.rate, k.wrong, k.trick]),
		"c": track.crates.map(func(c): return c.back > 0), "t": things.out.map(func(q): return [q.kind, q.way, q.s, q.x, q.owner])}
var _news := false
func load_state(d: Dictionary):
	_news = true
	order.clear()
	for r in d.k:
		var k = karts.get(r[0])
		if k == null: continue
		var far: bool = k.pos.distance_to(r[1]) > 8
		if r[23] > k.trick + .5: tricked(k)
		var l := ["pos", "yaw", "v", "way", "i", "t", "x", "steer", "drift", "drift_t", "boost", "spin", "safe", "shield", "wet", "lap", "done_at", "item", "item_wait", "on_ground", "rate", "wrong", "trick"]
		for q in l.size(): k.set(l[q], r[q + 1])
		k.s = track.lap_s(k.way, k.i, k.t)
		k.position = k.pos; k.rotation = Vector3(0, k.yaw, 0)
		if far: k.reset_physics_interpolation(); came_back(k)
		order.append(k)
		k.place = order.size()
	for i in mini(d.c.size(), track.crates.size()): track.crates[i].back = 1.0 if d.c[i] else 0.0
	while things.out.size() > d.t.size(): things.drop(things.out[-1])
	for i in d.t.size():
		var q: Array = d.t[i]
		if i < things.out.size() and things.out[i].kind != q[0]: things.drop(things.out[i])
		if i >= things.out.size(): things.add(q[0], q[1], q[2], q[3], q[4]); continue
		things.out[i].way = q[1]; things.out[i].s = q[2]; things.out[i].x = q[3]; things._lay(things.out[i])
