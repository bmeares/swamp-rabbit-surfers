extends RefCounted
## A computer at the wheel. It looks ahead along the road like a person: a line to follow, a late foot now and then, a drift where it pays.
const K := preload("res://games/cup/kart.gd")
var rng := RandomNumberGenerator.new()
var level := 1
var aside := 0.0            # keeps this far from the ideal line, changes now and then
var aside_to := 0.0
var next := 0.0
var slip := 0.0             # s of a mistake
var slip_by := 0.0
var drift := 0
var goal := 1               # this drift is held until so many sparks
var cut := false
var asked := -1
var roof_lap := -1
var over := false
var use := 0.0
var item_was := ""
var stuck := 0.0
var force := false          # for tests: always through the shortcut

func _init(l: int, n: int):
	level = l
	rng.seed = n
	aside_to = rng.randf_range(-1, 1)

## Returns [stick x, gas, brake, buttons]
func drive(k, race, dt: float) -> Array:
	var track = k.track
	var w = track.ways[k.way]
	var step: float = w.step
	next -= dt
	if next <= 0:
		next = rng.randf_range(2.0, 5.0)
		aside_to = rng.randf_range(-1, 1) * [2.6, 1.8, 1.0][level]
		if rng.randf() < [.4, .2, .08][level]: slip = rng.randf_range(.25, .55); slip_by = rng.randf_range(-.6, .6)
	aside = move_toward(aside, aside_to, dt * 1.6)
	slip = maxf(0, slip - dt)
	# through the shortcut?
	if k.way == 0:
		for c in range(1, track.ways.size()):
			var to_cut: float = fposmod(track.ways[c].s0 - k.s, w.length)
			if to_cut < 30 and asked != k.lap * 10 + c:
				asked = k.lap * 10 + c
				cut = force or rng.randf() < [.0, .15, .4][level]
			if to_cut > 40 and to_cut < w.length - 60: cut = false
			if cut and (to_cut < 24 or to_cut > w.length - 30):
				var o: Array = track.ways[c].search(k.pos)
				var out := _steer(k, _on_cut(track.ways[c], (o[0] + clampf(o[1], 0, 1)) * track.ways[c].step + (9.0 if to_cut > 60 else maxf(4.0, 12.0 - to_cut))), 1.0, dt)
				if absf(out[0]) > .8 and k.v > 15: out[1] = .5
				return out
	var s: float = (k.i + k.t) * step
	var look: float = 5.0 + absf(k.v) * .36
	var to: Vector3
	if k.way > 0 and s + look > w.length:
		to = track.main.spot(w.s1 + s + look - w.length, 0)
	else:
		var j: int = w.idx(int((s + look) / step))
		var room: float = w.half[j] - 1.2
		var side: float = clampf(w.line[j] + aside, -room, room)
		if k.way == 0 and not track.launch.is_empty():
			var r: Dictionary = track.launch
			if s >= r.s - 30.0 and s <= r.lip:
				if roof_lap != k.lap:
					roof_lap = k.lap
					over = rng.randf() < [.25, .5, .7][level]
				# Pick a lane before the ramp. The same stick, traffic and spring as a person.
				side = lerpf(side, r.x if over else -r.x, smoothstep(r.s - 30.0, r.s - 16.0, s))
			elif k.soaring: side = -1.0 if r.get("crate", false) and s < r.mid else 0.0
		for q in race.dodge: # puddles and the like
			if q.way == k.way and absf(q.s - s - look * .8) < 5 and absf(q.x - side) < 1.7 and level > 0: side += 2.4 if side >= q.x else -2.4
		side += race.keep_off(k, level)
		to = w.spot(s + look, clampf(side, -room, room))
	# how sharp is it going to be?
	var worst := 0.0
	var here := 0.0
	for q in 14:
		var b: float = w.bend[w.idx(k.i + q)]
		if absf(b) > absf(worst): worst = b
		if q < 5: here += b / 5
	var gas := 1.0
	var out := _steer(k, to, gas, dt)
	var rb := false
	if level > 0 and drift == 0 and k.drift == 0 and k.on_ground and k.v > 15 and absf(here) > 1.0 / 26.0 and k.way == 0:
		var on := 0
		while on < 24 and w.bend[w.idx(k.i + on)] * signf(here) > 1.0 / 30.0: on += 1
		if on * step > [99, 13, 9][level] and absf(out[0]) > .25 and signf(out[0]) == signf(here) and rng.randf() < dt * [0, 4, 9][level]:
			drift = int(signf(here))
			goal = 1 if on * step < 20 else 2
			if level == 2 and on * step > 32: goal = 3
			rb = true
	elif drift != 0:
		rb = true
		var soon: float = w.bend[w.idx(k.i + 4)] * drift
		if k.drift == 0 and k.hop > .5: drift = 0; rb = false
		elif k.drift != 0 and (soon < 1.0 / 60.0 and (k.level() >= 1 or soon < 0) or k.level() >= goal and soon < 1.0 / 24.0): drift = 0; rb = false
	if rb: out[3].append("rb")
	if drift == 0 and absf(worst) > 1.0 / 14.0:
		var fast: float = [15.5, 18.0, 20.5][level]
		if k.v > fast: out[1] = 0.0; out[2] = .35 if level == 0 else 0.0
	if race.near_ramp(k) and level > 0 and rng.randf() < dt * [0, 5, 10][level]: out[3].append("rb")
	if slip > 0: out[0] = clampf(out[0] + slip_by, -1, 1)
	# never stay stuck
	stuck = stuck + dt if absf(k.v) < 2.5 and k.spin <= 0 and k.wet <= 0 else 0.0
	if stuck > 1.0:
		out[1] = 0.0; out[2] = 1.0; out[0] = -out[0]
		if stuck > 1.8: stuck = 0.0
	# the thing it carries
	if k.item != item_was: item_was = k.item; use = rng.randf_range(.8, [5.0, 3.5, 2.2][level])
	if k.item != "":
		use -= dt
		if use <= 0 and race.good_moment(k, k.item, level): out[3].append("x"); use = .6
	return out

func _on_cut(w, s: float) -> Vector3: return w.spot(clampf(s, 4, w.length), 0)

func _steer(k, to: Vector3, gas: float, _dt: float) -> Array:
	var d: Vector3 = to - k.pos
	var err := wrapf(k.yaw - atan2(-d.x, -d.z), -PI, PI)        # + = to the right
	var need := err * 3.4 / K.TURN
	if k.drift != 0: need = (err * 3.6 * k.drift - 1.72) / 1.4 * k.drift
	need = clampf(need, -1, 1)
	return [signf(need) * pow(absf(need), 1.0 / 1.45), gas, 0.0, []]
