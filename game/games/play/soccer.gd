extends "res://games/stage.gd"
## Big Ball: soccer in Unity Park with a ball as tall as you, soft walls all around, nothing ever goes out.
const HALF := Vector2(13.0, 7.6)      # the pitch from its middle (x to the goals, z to the sides)
const MOUTH := 2.9                    # half the goal's width
const TALL := 2.7
const DEEP := 2.0
const CORNER := 2.6
const R := .82
const WIN_LEAD := 5
const GOAL_BREAK := 1.2
var balls := []                       # {pos, vel, node, last}
var _charge := {}                     # seat id -> s the button is held
var _kick := {}                       # seat id -> [s left, power, aim at release]
var _slide := {}                      # seat id -> [s left, direction, s until the next]
var _pause := 0.0
var _receiving := -1
var _golden := false
var _two := false
var _mind := {}                       # CPU: seat id -> {t, goal, ...}
var _spots := []

func build():
	light(Color("86c5e6"), Color("fff2d6"), Vector3(-55, -30, 0), 1.3, .78, Color("dff0d8"))
	KIT.put(self, KIT.flat(Vector2(160, 110)), Vector3(0, -.03, -10), KIT.ground(Color("8aa956"), Color("7c9b4b")))
	KIT.put(self, KIT.flat(Vector2(HALF.x * 2 + 1.4, HALF.y * 2 + 1.4)), Vector3(0, 0, 0), KIT.ground(Color("78a94a"), Color("6c9c42"), 2.4))
	KIT.solid(self, KIT.box_shape(Vector3(60, 1, 40)), Vector3(0, -.5, 0))
	_lines()
	# soft walls: two rolls high, blue half and gold half
	for sx in [-1.0, 1.0]:
		var c: Color = KIT.TEAM[0] if sx < 0 else KIT.TEAM[1]
		for sz in [-1.0, 1.0]:
			_roll(Vector3(sx * .05, 0, sz * (HALF.y + .35)), Vector3(sx * (HALF.x - CORNER + .1), 0, sz * (HALF.y + .35)), c)
			_roll(Vector3(sx * (HALF.x + .35), 0, sz * (MOUTH + .25)), Vector3(sx * (HALF.x + .35), 0, sz * (HALF.y - CORNER + .1)), c)
			var mid := Vector3(sx * (HALF.x - CORNER), 0, sz * (HALF.y - CORNER))
			for i in 4:
				var a := PI / 8 * i
				var b := PI / 8 * (i + 1)
				_roll(mid + Vector3(sx * cos(a), 0, sz * sin(a)) * (CORNER + .35), mid + Vector3(sx * cos(b), 0, sz * sin(b)) * (CORNER + .35), c if i % 2 else KIT.PAPER)
		_goal(sx, c)
	# Unity Park behind it
	KIT.model(self, "landmarks/unity_park_observation_tower.glb", Vector3(-13, 0, -29), .4, .8)
	KIT.model(self, "landmarks/unity_park_playground.glb", Vector3(16, 0, -26), 0, .8)
	var seats_at := []
	for row in 2:
		if ResourceLoader.exists("res://games/art/stand.glb"): KIT.own(self, "stand", Vector3(-3.05 + row * 6.1, 0, -HALF.y - 2.9), PI)
		else: KIT.block(self, Vector3(12, .45 + row * .45, 1.0), Vector3(0, 0, -HALF.y - 2.2 - row), Color("b98a5c").darkened(row * .06))
		for i in 7: seats_at.append(Vector3(-5.1 + i * 1.7 + row * .5, .45 + row * .45, -HALF.y - 2.1 - row * .8))
	crowd(seats_at, Vector3(0, 0, 4), true)
	KIT.model(self, "props/food_truck_2.glb", Vector3(11, 0, -13.5), .25)
	KIT.model(self, "props/market_tent_3.glb", Vector3(-10.5, 0, -13), 0)
	for x in [-19.0, 19.0]:
		KIT.put(self, KIT.pillar(.1, 5.0), Vector3(x, 0, -11), Color("6b4a35"))
	KIT.bunting(self, Vector3(-19, 4.9, -11), Vector3(0, 5.6, -13), [], .9)
	KIT.bunting(self, Vector3(0, 5.6, -13), Vector3(19, 4.9, -11), [], .9)
	KIT.put(self, KIT.pillar(.1, 5.7), Vector3(0, 0, -13), Color("6b4a35"))
	for i in 24:
		var x := -40.0 + i * 3.5
		KIT.tree(self, Vector3(x, 0, -33 - (i * 7) % 9), 6 + (i * 5) % 4, i, i % 4 == 0)
	for i in 5:
		KIT.tree(self, Vector3(-21 - i % 2 * 2, 0, -9 + i * 5), 5 + i % 3, i, i % 3 == 0)
		KIT.tree(self, Vector3(21 + i % 2 * 2, 0, -8 + i * 5), 5 + (i + 1) % 3, i + 2, i % 3 == 1)
	for s in 6: _spots.append(Vector3([3.4, 7.0, 7.0, 10.0, 4.5, 10.0][s], 0, [0.0, -3.4, 3.4, 0.0, 5.2, -5.2][s]))
	guests([Vector3.ZERO])
	_line_up()
	balls.append(_ball(Color("dd6b3f")))
	_drop(balls[0])
	cam = preload("res://games/cam.gd").new()
	cam.pitch = 44
	cam.near_d = 15; cam.far_d = 27
	cam.margin = 1.6
	cam.limit = Rect2(-6, -2.0, 12, 3.6)
	add_child(cam)
	cam.current = true

func _lines():
	var w := Color("f3f7e4")
	var add := func(size: Vector2, at: Vector3): KIT.put(self, KIT.flat(size), at + Vector3.UP * .012, w).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add.call(Vector2(.14, HALF.y * 2), Vector3.ZERO)
	for sx in [-1.0, 1.0]:
		add.call(Vector2(.14, MOUTH * 2), Vector3(sx * HALF.x, 0, 0))
		add.call(Vector2(.14, 8.4), Vector3(sx * (HALF.x - 3.4), 0, 0))
		for sz in [-1.0, 1.0]: add.call(Vector2(3.4, .14), Vector3(sx * (HALF.x - 1.7), 0, sz * 4.2))
	var c := KIT.put(self, KIT.ring(2.6, .07), Vector3(0, .0, 0), w)
	c.scale.y = .25
	KIT.put(self, KIT.pillar(.2, .02), Vector3.ZERO, w)

func _roll(a: Vector3, b: Vector3, c: Color):
	var l := a.distance_to(b)
	var yaw := atan2(-(b - a).z, (b - a).x)
	for h in 2: KIT.put(self, KIT.pillar(.34, l + .1), a + Vector3.UP * (.32 + h * .5), c if h == 0 else c.lightened(.22), Vector3(0, yaw, -PI / 2))
	KIT.solid(self, KIT.box_shape(Vector3(l + .2, 6, .7)), (a + b) * .5 + Vector3.UP * 3, Vector3(0, yaw, 0))

func _goal(sx: float, c: Color):
	var x := sx * HALF.x
	for sz in [-1.0, 1.0]:
		KIT.put(self, KIT.pillar(.14, TALL + .1), Vector3(x, 0, sz * MOUTH), KIT.PAPER)
		KIT.put(self, KIT.pillar(.07, DEEP * 1.25), Vector3(x + sx * DEEP, 0, sz * MOUTH), c, Vector3(0, 0, sx * .0)).scale.y = .8
		KIT.solid(self, KIT.box_shape(Vector3(DEEP + .3, 6, .3)), Vector3(x + sx * (DEEP * .5 + .15), 3, sz * (MOUTH + .1)))
	KIT.put(self, KIT.pillar(.14, MOUTH * 2 + .28), Vector3(x, TALL, -MOUTH - .14), KIT.PAPER, Vector3(PI / 2, 0, 0))
	KIT.solid(self, KIT.box_shape(Vector3(.3, 6, MOUTH * 2)), Vector3(x + sx * (DEEP + .15), 3, 0))
	# net: a sheet over the roof, the back and both sides
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p := func(u: float, v: float) -> Vector3:      # u along the goal, v down the back
		return Vector3(x + sx * lerpf(0, DEEP, minf(1, v * 1.6)), TALL - (maxf(0, v - .35) / .65) * (TALL - .05) - minf(v, .35) * .9, u * MOUTH)
	var line := func(a: Vector3, b: Vector3):
		var side := (b - a).cross(Vector3(.3, 1, .9)).normalized() * .018
		for q in [a - side, b - side, b + side, a - side, b + side, a + side, a - side, b + side, b - side, a - side, a + side, b + side]:
			st.set_color(Color(1, 1, 1, 1)); st.set_normal(Vector3.UP); st.add_vertex(q)
	for i in 19: for j in 10: line.call(p.call(-1 + i / 9.0, j / 10.0), p.call(-1 + i / 9.0, (j + 1) / 10.0))
	for j in 11: line.call(p.call(-1, j / 10.0), p.call(1, j / 10.0))
	for sz in [-1.0, 1.0]:
		for i in 5: line.call(Vector3(x + sx * DEEP * i / 5, .02, sz * MOUTH), Vector3(x + sx * DEEP * i / 5, TALL - .2 * i / 5.0 - (.6 if i == 4 else 0.0), sz * MOUTH))
		for i in 6: line.call(Vector3(x, TALL * i / 6, sz * MOUTH), Vector3(x + sx * DEEP * (1.0 if i < 5 else .8), TALL * i / 6, sz * MOUTH))
	KIT.put(self, st.commit(), Vector3.ZERO, KIT.paint()).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _ball(c: Color) -> Dictionary:
	# six slices and two caps, like a beach ball
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const U := 36
	const V := 18
	var at := func(i: int, j: int) -> Vector3:
		var a := TAU * i / U
		var b := PI * j / V
		return Vector3(sin(b) * cos(a), cos(b), sin(b) * sin(a))
	for j in V:
		for i in U:
			var col: Color = [KIT.PAPER, c, KIT.PAPER, KIT.TEAL, KIT.PAPER, KIT.HONEY][i / 6]
			if j < 2 or j >= V - 2: col = KIT.PAPER if c != KIT.PAPER else KIT.RUST
			for q in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var v: Vector3 = at.call(q[0], q[1])
				st.set_color(col); st.set_normal(v); st.add_vertex(v * R)
	var n := KIT.put(self, st.commit(), Vector3.ZERO, KIT.paint())
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	return {"pos": Vector3.ZERO, "vel": Vector3.ZERO, "node": n, "last": -1}

func _drop(b: Dictionary, at := Vector3(0, 6.5, 0)):
	b.pos = at
	b.vel = Vector3.ZERO
	b.last = -1
	b.node.position = b.pos
	if b.node.is_inside_tree(): b.node.reset_physics_interpolation()

func _line_up():
	_mind.clear()
	var n := [0, 0]
	for s in seats:
		var p: Vector3 = _spots[n[s.team] % 6]
		n[s.team] += 1
		var side := -1.0 if s.team == 0 else 1.0
		av[s.id].place(Vector3(p.x * side, .02, p.z), -PI / 2 if s.team == 0 else PI / 2)
		_charge[s.id] = 0.0
		_kick[s.id] = [0.0, 0.0, Vector3.ZERO]
		_slide[s.id] = [0.0, Vector3.ZERO, 0.0]

func goal_of(team: int) -> Vector3: return Vector3(HALF.x if team == 0 else -HALF.x, 0, 0)    # where this team shoots

func steer(s, a, dt: float):
	if _pause > 0:
		a.walk(Vector3.ZERO, dt)
		return
	var dir := world_dir(s.move)
	var sl: Array = _slide[s.id]
	sl[2] = maxf(0, sl[2] - dt)
	_kick[s.id][0] = maxf(0, _kick[s.id][0] - dt)
	if not a.able():
		sl[0] = 0.0
		a.clip = ""
		_charge[s.id] = 0.0
		_kick[s.id][0] = 0.0
		a.walk(Vector3.ZERO, dt)
		return
	if s.hit("x") and sl[2] <= 0 and a.grounded():
		sl[0] = .42
		sl[1] = (dir if dir.length() > .3 else a.forward()).normalized()
		sl[2] = 1.1
		a.facing = atan2(-sl[1].x, -sl[1].z)
		_charge[s.id] = 0.0
		_kick[s.id][0] = 0.0
		sound("whoosh", a.global_position, -8)
		puff(a.global_position, 5)
	if sl[0] > 0:
		sl[0] -= dt
		a.clip = "motion/slide"
		a.push(sl[1] * 11.0 * clampf(sl[0] / .3, .3, 1))
		a.walk(Vector3.ZERO, dt)
		if sl[0] <= 0: a.clip = ""
		return
	if s.held("a"):
		_charge[s.id] = minf(1.0, _charge[s.id] + dt / .65)
	elif _charge[s.id] > 0:
		_kick[s.id] = [.2, _charge[s.id], dir.normalized() if dir.length() >= .3 else a.forward()]
		_charge[s.id] = 0.0
		a.reach("foot_r", Vector3(-.12, .62, -.75))
		get_tree().create_timer(.2, false).timeout.connect(func(): if is_instance_valid(a): a.reach("foot_r"))
		sound("whoosh", a.global_position, -14)
	a.pace = 6.9 * (1.0 - .25 * _charge[s.id])
	a.walk(dir, dt)

func tick(dt: float):
	# The match clock runs through celebrations. A last-second equalizer
	# still gets a kickoff, even if the buzzer falls during the break.
	if _pause > 0:
		if clock <= 0 and team_score[0] != team_score[1]: return
		_pause -= dt
		if _pause <= 0 or clock <= 0: _again()
	else:
		for b in balls:
			_roll_ball(b, dt)
			if _pause > 0: break
	if clock <= 0 and team_score[0] == team_score[1] and not _golden:
		_golden = true
		clock = 30.0
		banner("Next goal wins!")
		sound("last")
	if _pause > 0: return
	for s in seats:         # sliding into somebody
		if _slide[s.id][0] <= 0: continue
		for q in rivals(s):
			var d: Vector3 = av[q.id].global_position - av[s.id].global_position
			if d.length() < 1.15 and av[q.id].bonk(_slide[s.id][1] * 5.0, 4.5, .7):
				sound("bonk", av[q.id].global_position)
				burst(av[q.id].global_position + Vector3.UP, KIT.PAPER, 8, 4)
				s.rumble(.2, .4, .1)
	if not _two and clock > 0 and clock <= 30.0 and not _golden:
		_two = true
		balls.append(_ball(Color("7a5fc0")))
		_drop(balls[1])
		banner("Two balls!")
		sound("power")

func _roll_ball(b: Dictionary, dt: float):
	var p: Vector3 = b.pos
	var v: Vector3 = b.vel
	v.y -= 17.0 * dt
	var on_ground := p.y <= R + .02
	var f := 1.0 - (.55 if on_ground else .1) * dt
	v.x *= f; v.z *= f
	p += v * dt
	if p.y < R:
		p.y = R
		if v.y < -2.2:
			sound("thud", p, clampf(-14 - v.y, -14, -2))
			v.y *= -.58
		else: v.y = 0
	if p.y > 7: p.y = 7; v.y = minf(0, v.y)
	# guests
	for s in seats:
		var a = av[s.id]
		if a.out: continue
		var c: Vector3 = a.global_position + Vector3.UP * clampf(p.y - a.global_position.y, .3, 1.5)
		var d := p - c
		var near := R + .4
		var flat := Vector3(d.x, 0, d.z)
		var k: Array = _kick[s.id]
		if k[0] > 0 and d.length() < near + .75:
			k[0] = 0.0
			var to: Vector3 = (k[2] * .75 + flat.normalized() * .25).normalized()
			var aim := goal_of(s.team) - p
			aim.y = 0
			if to.angle_to(aim.normalized()) < .45: to = to.slerp(aim.normalized(), .55)      # a little help
			v = to * (10.5 + 11.0 * k[1]) + Vector3.UP * (2.2 + 4.6 * k[1])
			b.last = s.id
			sound("kick", p, -2 if k[1] > .5 else -6)
			burst(p - flat.normalized() * R, KIT.PAPER, 6 + int(k[1] * 10), 4 + k[1] * 4)
			if k[1] > .75: shake(.18)
			s.rumble(.3, .3 + .5 * k[1], .12)
			continue
		if d.length() < near:
			var n: Vector3 = flat.normalized() if flat.length() > .05 else a.forward()
			if p.y - a.global_position.y > 1.75: n = (n + Vector3.UP * 1.3).normalized()       # bounces off a head
			p += n * (near - d.length())
			var av_v: Vector3 = Vector3(a.velocity.x, 0, a.velocity.z)
			var push := av_v.dot(n) * (1.55 if _slide[s.id][0] > 0 else 1.12) + .4
			var have := v.dot(n)
			if have < push:
				var hard := push - have
				v += n * (push - have) * (1.0 if hard < 6 else 1.15)
				if _slide[s.id][0] > 0: v.y += 2.5
				if hard > 5: sound("kick", p, -9)
				b.last = s.id
			p.y = maxf(R, p.y)
	# walls, with the corners rounded off and two holes for the goals
	var gone := absf(p.x) > HALF.x - .1 and absf(p.z) < MOUTH
	if gone:
		var sx := signf(p.x)
		if absf(p.x) + R > HALF.x + DEEP: p.x = sx * (HALF.x + DEEP - R); v.x *= -.2
		if absf(p.z) + R > MOUTH: p.z = signf(p.z) * (MOUTH - R); v.z *= -.4
		if p.y + R > TALL: p.y = TALL - R; v.y = minf(v.y, 0)
		if absf(p.x) > HALF.x + R * .55: _scored(0 if sx > 0 else 1, p)
	else:
		var lim := HALF - Vector2.ONE * R
		var in_mouth := absf(p.z) < MOUTH - R * .75 and p.y < TALL - R * .7
		if absf(p.x) > lim.x and not in_mouth: v = _bounce(p, v, Vector3(-signf(p.x), 0, 0)); p.x = signf(p.x) * lim.x
		if absf(p.z) > lim.y: v = _bounce(p, v, Vector3(0, 0, -signf(p.z))); p.z = signf(p.z) * lim.y
		var c := Vector3(signf(p.x) * (HALF.x - CORNER), p.y, signf(p.z) * (HALF.y - CORNER))
		if absf(p.x) > absf(c.x) and absf(p.z) > absf(c.z):
			var o := p - c
			if o.length() > CORNER - R:
				var n := -o.normalized()
				v = _bounce(p, v, n)
				p = c - n * (CORNER - R)
	# rolling
	var along := Vector3(v.x, 0, v.z)
	if along.length() > .05: b.node.basis = (Basis(Vector3.UP.cross(along).normalized(), along.length() * dt / R) * b.node.basis).orthonormalized()
	b.pos = p; b.vel = v.limit_length(30)
	b.node.position = p

func _bounce(p: Vector3, v: Vector3, n: Vector3) -> Vector3:
	var into := -v.dot(n)
	if into <= 0: return v
	if into > 3: sound("thud", p, clampf(-16 + into, -14, -3), 1.15)
	return v + n * into * 1.72

func _scored(team: int, p: Vector3):
	team_point(team)
	_receiving = 1 - team
	_pause = GOAL_BREAK
	banner("Goal!", KIT.TEAM[team].lightened(.25), GOAL_BREAK)
	sound("goal")
	confetti(p + Vector3.UP * 1.5, 80, 5)
	shake(.4)
	cheer_crowd(2.6)
	for s in seats:
		var a = av[s.id]
		a.clip = ""
		_charge[s.id] = 0.0
		if s.team == team: a.cheer(true)
		var d: Vector3 = a.global_position - p
		if d.length() < 5.5: a.bonk(Vector3(-signf(p.x) * 7, 0, d.z), 6.5, 1.0)
	if _golden or team_score[team] - team_score[_receiving] >= WIN_LEAD: finish()

func _again():
	_pause = 0.0
	_line_up()
	# Give the conceding side a playable first touch. Alternate flanks
	# instead of feeding the same straight shot at an open net every time.
	var x := -2.2 if _receiving == 0 else 2.2
	if _two:
		_drop(balls[0], Vector3(x, 6.5, -2.4))
		_drop(balls[1], Vector3(x, 6.5, 2.4))
	else:
		var z := 1.2 if (team_score[0] + team_score[1]) % 2 else -1.2
		_drop(balls[0], Vector3(x, 2.4, z))
	for s in seats: av[s.id].cheer(false); av[s.id].floored = 0; av[s.id].safe = 0

func frame(dt: float):
	for s in seats:         # a ring that fills while the kick is held
		var a = av[s.id]
		var c: float = _charge.get(s.id, 0.0)
		a.ring.scale = Vector3(1 + c * .5, .3 + c, 1 + c * .5)

func focus() -> Array:
	var out := super()
	for b in balls: out.append(b.pos * Vector3(1, .3, 1))
	return out

# ---- the computer plays. It sees the ball where it is, not where it will be, a little late.
func think(s, a, dt: float):
	if _pause > 0:
		s.put(Vector2.ZERO)
		return
	var m: Dictionary = _mind.get_or_add(s.id, {"t": 0.0, "to": a.global_position, "hold": 0.0, "role": 0})
	m.t -= dt
	var ball: Dictionary = balls[0]
	for b in balls: if b.pos.distance_to(a.global_position) < ball.pos.distance_to(a.global_position): ball = b
	var gate := goal_of(s.team)
	var own_gate := -gate
	if m.t <= 0:
		m.t = [.34, .2, .12][s.level] * randf_range(.8, 1.3)
		var mates := seats.filter(func(q): return q.team == s.team and q.kind == SEAT.CPU)
		mates.sort_custom(func(x, y): return av[x.id].global_position.distance_to(ball.pos) < av[y.id].global_position.distance_to(ball.pos))
		m.role = mates.find(s)
		# a person on this team is at the ball already: leave it to them
		if m.role == 0 and seats.any(func(q): return q.team == s.team and q.human() and q.move.length() > .3 and av[q.id].global_position.distance_to(ball.pos) < 2.6): m.role = 1
		var lead: Vector3 = ball.pos + ball.vel * [.05, .15, .28][s.level]
		lead.y = 0
		var to_goal := (gate - lead).normalized()
		if m.role == 0:
			m.to = lead - to_goal * 1.25
			# on the wrong side of the ball: around it, not through it
			var rel: Vector3 = a.global_position - lead
			if rel.dot(to_goal) > .2 and rel.length() < 3.5: m.to = lead - to_goal * 1.6 + Vector3(0, 0, signf(rel.z if absf(rel.z) > .1 else 1.0) * 2.0)
		elif m.role == mates.size() - 1 and m.role > 0: m.to = own_gate * .82 + Vector3(0, 0, clampf(ball.pos.z * .5, -2.2, 2.2))
		else: m.to = (lead + own_gate * .3) + Vector3(-signf(gate.x) * 3.5, 0, (3.8 if m.role % 2 else -3.8))
		m.to += Vector3(randfn(0, .3), 0, randfn(0, .3)) * [1.8, .9, .4][s.level]
	var here: Vector3 = a.global_position
	var d: Vector3 = ball.pos - here
	d.y = 0
	var aim := (gate - here).normalized()
	var go: Vector3 = m.to - here
	var btn := []
	if d.length() < 2.0 and ball.pos.y < 2.4 and d.normalized().dot(aim) > .45 and m.role < 2 or m.hold > 0:
		if m.hold <= 0: m.hold = randf_range(.12, [.35, .55, .7][s.level])
		m.hold -= dt
		go = d.normalized() * .7 + aim * .8
		if m.hold > 0: btn.append("a")
		else: m.t = 0
	elif d.length() < 2.6 and _slide[s.id][2] <= 0 and randf() < dt * [.15, .5, .9][s.level]: btn.append("x"); go = d
	elif go.length() < .5: go = d * .02
	s.put(stick_to(Vector3.ZERO, go.normalized() if go.length() > 1 else go), btn)

func save_state() -> Dictionary:
	return {"b": balls.map(func(b): return [b.pos, b.vel, b.node.quaternion]), "charge": _charge}

func load_state(d: Dictionary):
	_charge = d.get("charge", {})
	while balls.size() < d.b.size(): balls.append(_ball(Color("7a5fc0")))
	for i in d.b.size():
		var b: Dictionary = balls[i]
		var reset: bool = b.pos.distance_squared_to(d.b[i][0]) > 25.0
		b.pos = d.b[i][0]
		b.vel = d.b[i][1]
		b.node.position = b.pos
		b.node.quaternion = d.b[i][2]
		if reset: b.node.reset_physics_interpolation()
