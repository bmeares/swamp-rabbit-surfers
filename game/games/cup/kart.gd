extends Node3D
## One kart: a point with a heading on a road. Tight, quick, forgiving. No physics engine: it asks track.gd where the ground and the walls are.
## Rules in drive() (60 times a second); body.gd does the looks.
const TOP := 22.0               # m/s
const TURN := 2.55              # rad/s at full lock: a circle of 8 m at top speed
const G := 24.0
const R := .78                  # half as wide as it is
const LEVELS := [.6, 1.1, 1.7]  # s of drift for blue, gold, pink sparks
const GIFT := [.55, .95, 1.5]   # s of boost for them

var race: Node
var seat: RefCounted
var track: RefCounted
var way := 0                    # which road, sample, part of it, m to the right of its middle
var i := 0
var t := 0.0
var x := 0.0
var pos := Vector3.ZERO
var yaw := 0.0
var v := 0.0                    # m/s ahead
var kick := Vector3.ZERO        # what bumps did to it, fades
var vy := 0.0
var air := 0.0                  # s off the ground
var on_ground := true
var steer := 0.0                # what the wheels do, follows the stick in .1 s
var drift := 0                  # -1 left, 1 right
var drift_t := 0.0
var boost := 0.0
var boost_k := 1.0
var hop := 0.0                  # s since the last hop
var trick := 0.0
var spin := 0.0                 # s without control after a hit
var safe := 0.0
var shield := 0.0
var wet := 0.0                  # s until it is back from the river
var turn_back := 0.0            # s the nose is being turned along the road
var draft := 0.0
var off := false                # beside the road
var catch_up := 1.0
var help := .34                 # how much the road helps steering
var lap := 0                    # laps finished; -1 before the line
var s := 0.0
var way_s := 0.0                # the whole way, for the places
var place := 1
var done_at := -1.0             # finishing time
var wrong := 0.0
var rate := 0.0                 # rad/s, for looks and camera
var climb := 0.0
var crash := 0.0                # looks: how hard it hit something, fades
var landed := 0.0
var item := ""
var item_wait := 0.0
var held_t := 0.0               # s the gas is down before GO

func level() -> int:
	var l := 0
	for q in LEVELS: if drift_t >= q: l += 1
	return l if drift != 0 else 0

func put(way_i: int, at_s: float, side: float):
	var w = track.ways[way_i]
	way = way_i
	var q: float = at_s / w.step
	i = w.idx(int(floor(q))); t = q - floor(q); x = side
	pos = w.spot(at_s, side)
	yaw = w.yaw(at_s)
	kick = Vector3.ZERO; vy = 0; on_ground = true; air = 0; steer = 0; drift = 0; spin = 0; turn_back = 0; rate = 0
	position = pos
	rotation = Vector3(0, yaw, 0)
	if is_inside_tree(): reset_physics_interpolation()

func dir() -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
func give_boost(secs: float, k := 1.0): boost = maxf(boost, secs); boost_k = maxf(k, boost_k if boost > 0 else 0.0)

## Hit by something: one second lost, never twice in a row.
func hurt(secs := 1.0) -> bool:
	if safe > 0 or wet > 0: return false
	if shield > 0:
		shield = 0
		safe = 1.0
		race.sound("pop", pos)
		race.burst(pos + Vector3.UP, Color("e58aa8"), 12, 5)
		return false
	spin = secs
	safe = secs + 2.0
	v *= .3
	boost = 0; drift = 0; drift_t = 0
	seat.rumble(.5, .9, .3)
	return true

## m.x steers (-1..1), gas and brake 0..1, rb: hop and drift
func drive(m: float, gas: float, brake: float, rb_hit: bool, rb: bool, dt: float):
	var w = track.ways[way]
	safe = maxf(0, safe - dt); boost = maxf(0, boost - dt); shield = maxf(0, shield - dt)
	hop += dt; trick = maxf(0, trick - dt); crash = maxf(0, crash - dt * 3); landed = maxf(0, landed - dt * 4)
	if wet > 0:
		_swim(dt)
		return
	if spin > 0:
		spin -= dt
		m = 0; gas = 0; brake = 0; rb = false; rb_hit = false
	var want := signf(m) * pow(absf(m), 1.45)
	steer = move_toward(steer, want, dt / (.1 if absf(want) > absf(steer) or signf(want) != signf(steer) else .07))
	# ---- speed
	off = absf(x) > w.at(w.half, i, t) + .35 and on_ground
	var top := TOP * catch_up
	if draft > .7: top *= 1.05
	if drift == 0: top *= 1.0 - .06 * absf(steer) * clampf(v / TOP, 0, 1)
	else: top *= .965
	if off and boost <= 0: top *= .6
	if brake > .1 and brake > gas:
		boost = 0.0
		if v > .3: v = maxf(0, v - 34.0 * brake * dt)
		else: v = maxf(-7.0, v - 12.0 * brake * dt)
	elif boost > 0: v += (29.5 * boost_k * catch_up - v) * (1.0 - exp(-7.0 * dt))
	elif gas > .1:
		if v < top * gas: v = minf(top * gas, v + ((top * gas - v) / .95 + 2.2) * dt) if v >= 0 else v + 40.0 * dt
		else: v = move_toward(v, top * gas, (24.0 if off else 7.0) * dt)
	else: v = move_toward(v, 0, (14.0 if off else 7.5) * dt)
	# ---- hop and drift
	if rb_hit and on_ground and spin <= 0:
		hop = 0.0
		if race.near_ramp(self): _do_trick()
		else:
			vy = 3.4
			on_ground = false; air = 0.0
			race.sound("hop", pos, -9, 1.25)
	elif rb_hit and not on_ground and air > .02 and hop > .3 and trick <= 0: _do_trick()
	if drift == 0 and rb and hop > .1 and hop < .9 and absf(m) > .3 and v > 9 and spin <= 0 and trick <= 0:
		drift = 1 if m > 0 else -1
		drift_t = 0.0
		race.sound("drift", pos, -8)
	if drift != 0:
		if not rb or v < 7.5 or spin > 0:
			var l := level()
			if l > 0 and spin <= 0 and v >= 7.5:
				give_boost(GIFT[l - 1])
				race.sound("boost", pos, -5, .92 + l * .06)
				seat.rumble(.15 * l, .2 * l, .15)
			drift = 0; drift_t = 0.0
		elif on_ground:
			var was := level()
			drift_t += dt * (.85 + .3 * steer * drift)
			if level() > was: race.sound("tick", pos, -6, .9 + .2 * level())
	# ---- heading
	var grip := smoothstep(0.0, 5.5, absf(v)) * signf(v)
	var turn := steer * TURN * grip
	if drift != 0: turn = drift * (1.72 + 1.4 * steer * drift) * grip
	if not on_ground: turn *= .55
	turn += _help(w, gas) * grip
	if turn_back > 0:
		turn_back -= dt
		var to: float = w.yaw((i + t) * w.step)
		yaw = rotate_toward(yaw, to, 5.5 * dt)
		turn *= .3
	rate = lerpf(rate, turn, 1 - exp(-18 * dt))
	yaw -= turn * dt
	# ---- on it goes
	var go := dir()
	if drift != 0: go = go.rotated(Vector3.UP, drift * .13)       # it slides a little to the outside
	kick = kick.move_toward(Vector3.ZERO, (10.0 + kick.length() * 3.0) * dt)
	pos += (go * v + kick) * dt
	_where()
	_wall(dt)
	_ground(dt)
	position = pos
	rotation = Vector3(0, yaw, 0)
	_lap(dt)

## Pulls the nose softly back when it is about to leave the road.
func _help(w, gas: float) -> float:
	if help <= 0 or v < 8 or gas < .1 or not on_ground or spin > 0: return 0.0
	var far := v * .42
	var q: Array = w.find(pos + dir() * far, i)
	var room: float = w.half[q[0]] - .9
	var out := absf(q[2]) - room
	if out <= 0: return 0.0
	return -signf(q[2]) * minf(out * .8, 1.9) * help

func _where():
	var w = track.ways[way]
	var q: Array = w.find(pos, i)
	i = q[0]; t = q[1]; x = q[2]
	if track.ways.size() < 2: return
	if way == 0:
		if absf(x) < w.half[i] - .2: return
		for k in range(1, track.ways.size()):
			var c = track.ways[k]
			var now: float = (i + t) * w.step
			if fposmod(now - c.s0 + 14, w.length) > fposmod(c.s1 - c.s0, w.length) + 28: continue
			var o: Array = c.search(pos)
			if absf(o[2]) < c.half[o[0]] and (o[0] > 0 or o[1] > .01) and (o[0] < c.n - 2 or o[1] < .99): _go(k, o); return
	else:
		var from := int((w.s0 - 10) / track.main.step)
		var o: Array = track.main.search(pos, from, int((fposmod(w.s1 - w.s0, track.main.length) + 20) / track.main.step))
		if absf(o[2]) < track.main.half[o[0]] - .3: _go(0, o)
func _go(k: int, o: Array): way = k; i = o[0]; t = o[1]; x = o[2]

## Walls are lines beside the road: along them it slides, head-on it bounces and is turned back.
func _wall(dt: float):
	var w = track.ways[way]
	var left: float = w.at(w.wl, i, t) - R
	var right: float = w.at(w.wr, i, t) - R
	if x <= right and x >= -left: return
	if way == 0:         # the mouth of a shortcut has no wall
		for k in range(1, track.ways.size()):
			var c = track.ways[k]
			var o: Array = c.search(pos)
			if absf(o[2]) < c.wl[o[0]] - R and (o[0] > 0 or o[1] > .01) and (o[0] < c.n - 2 or o[1] < .99): _go(k, o); return
	else:
		var o: Array = track.main.search(pos)
		if absf(o[2]) < track.main.wl[o[0]] - R: _go(0, o); return
	var side := 1.0 if x > 0 else -1.0
	var lim := right if side > 0 else left
	var out: Vector3 = w.r[i].lerp(w.r[w.idx(i + 1)], t).normalized() * side
	pos -= out * (absf(x) - lim)
	x = side * lim
	var along := Vector3(out.z, 0, -out.x)         # the way the wall runs, in the direction we go
	if along.dot(dir()) * signf(v if v != 0 else 1.0) < 0: along = -along
	var into := dir().dot(out) * signf(v if v != 0 else 1.0)
	kick -= out * maxf(0, kick.dot(out))
	if into <= .02 or absf(v) < 1.0: return
	if into < .78 or absf(v) < 7 or turn_back > 0:       # along it (or it has just bounced: never twice in a row)
		var hard := into * absf(v)
		v *= 1.0 - minf(.5, into * .55) * minf(1.0, dt * 9.0)
		var to := atan2(-along.x, -along.z) + (PI if v < 0 else 0.0)
		yaw = rotate_toward(yaw, to, (3.0 + 9.0 * into) * dt)
		if hard > 5 and crash <= 0:
			v *= 1.0 - into * .22
			crash = clampf(hard / 16.0, .2, .7)
			race.sound("bump", pos, -9)
			race.burst(pos + out * R + Vector3.UP * .4, Color("fff4dc"), 5, 3)
			seat.rumble(.2, .3, .08)
	else:                               # into it
		kick -= out * minf(9.0, 3.0 + absf(v) * .32)
		crash = 1.0
		v = signf(v) * maxf(absf(v) * .28, 6.0)
		drift = 0; drift_t = 0; boost = 0
		turn_back = .4
		race.sound("bump", pos, -3)
		race.burst(pos + out * R + Vector3.UP * .5, Color("fff4dc"), 10, 5)
		seat.rumble(.5, .7, .18)

func _ground(dt: float):
	var y: float = track.surface(way, i, t, x)
	if on_ground:
		if y < pos.y - .16 - maxf(0, -climb) * dt * 1.5:       # the road is gone: fly
			on_ground = false; air = 0.0
			vy = clampf(climb, 0.0, 6.4)
			if y == -INF or pos.y - y > .5: vy = maxf(vy, 2.0)
		else:
			climb = lerpf(climb, clampf((y - pos.y) / dt, -8, 8), .35)
			pos.y = y
			return
	air += dt
	vy -= G * dt
	pos.y += vy * dt
	if y == -INF:
		if pos.y < track.water - .1:
			wet = 1.2
			race.splash(Vector3(pos.x, track.water, pos.z), 26)
			race.sound("splash", pos)
			seat.rumble(.4, .4, .3)
	elif pos.y <= y:
		if pos.y < y - 1.1 and vy < 0 and air > .3:         # too low for the far bank: into the water as well
			wet = 1.2
			race.splash(Vector3(pos.x, track.water, pos.z), 26)
			race.sound("splash", pos)
			return
		pos.y = y
		on_ground = true
		climb = 0
		if air > .3:
			landed = 1.0
			race.sound("land", pos, -8)
			race.puff(pos, 5)
		if trick > 0:
			trick = 0
			give_boost(.75)
			race.sound("boost", pos, -5)
		air = 0.0

## On a friend's machine, between two messages from the host: straight on as it was going.
func coast(dt: float):
	if wet > 0 or spin > 0: return
	yaw -= rate * dt
	pos += dir().rotated(Vector3.UP, drift * .13) * v * dt
	_where()
	var y: float = track.surface(way, i, t, x)
	if on_ground and y > -INF: pos.y = y
	position = pos
	rotation = Vector3(0, yaw, 0)

func _do_trick():
	trick = 1.6
	race.sound("whoosh", pos, -6, 1.2)
	race.tricked(self)

## Swept away, then set back on the road behind the hole, already rolling.
func _swim(dt: float):
	wet -= dt
	pos.y = lerpf(pos.y, track.water - 1.3, 1 - exp(-3 * dt))
	position = pos
	if wet > 0: return
	var w = track.ways[way]
	var at: float = (i + t) * w.step
	for g in track.gaps: if g.way == way and at > g.s - 12 and at < g.s + g.len + 3: at = g.s + g.len + 4.0
	put(way, at, 0)
	v = 15.0
	safe = 1.6
	race.came_back(self)

func _lap(dt: float):
	var now: float = track.lap_s(way, i, t)
	var len: float = track.main.length
	if race.ended or done_at >= 0:
		s = now # coasting after the flag cannot change the result
		return
	if s > len * .75 and now < len * .25:
		# Two karts can cross in one tick. Estimate when each nose passed the line.
		lap += 1
		race.crossed(self, dt * now / (len - s + now))
	elif s < len * .25 and now > len * .75: lap -= 1
	s = now
	way_s = lap * len + s
	var w = track.ways[way]
	wrong = wrong + dt if dir().dot(w.f[i]) < -.35 and v > 2 else maxf(0, wrong - dt * 3)
