extends SceneTree
## tools/run_check.sh --fps tools/party/check_cup.gd
## Drive both lines. Measure the actual building triangles beneath the kart, including the eaves.
const CATALOG := preload("res://games/catalog.gd")
const DT := 1.0 / 60.0

class Host extends Node:
	func cue(_event): pass

var failures := 0
var course := ""
var roof := TriangleMesh.new()

func _initialize(): run.call_deferred()

func check(ok: bool, what: String):
	if not ok:
		failures += 1
		print("CUP ", course, " FAIL ", what)

func start(g, at: float, x: float, speed: float):
	var k = g.karts[0]
	k.put(0, at, x)
	k.lap = 0; k.s = at; k.way_s = at; k.v = speed
	k.item = ""; k.item_wait = 0; k.trick = 0; k.boost = 0; k.climb = 0
	k.boost_k = 1.0; k.catch_up = 1.0; k.landed = 0; k.draft = 0; k.hop = 0
	k.wrong = 0; k.wet = 0; k.safe = 0; k.help = .34
	k.seat.put(Vector2.ZERO)
	g.auto_gas = false
	for c in g.track.crates: c.back = 0
	g.cam.cut()

func flight(g, test: String):
	var r: Dictionary = g.track.launch
	var k = g.karts[0]
	var offset: float = (r.wide - .24) * signf(r.x) if test in ["edge", "inside"] else 0.0
	if test == "inside": offset = -offset
	start(g, r.s - 2.0, r.x + offset, 3.0 if test == "slow" else 22.0)
	if test in ["boost", "edge", "inside"]: k.give_boost(4.0, 1.06)
	if test == "sweep":
		# Cut across from the other lane just before the lip.
		start(g, r.lip - 1.65, r.x - signf(r.x) * (r.wide - .83 + tan(.68) * 1.65), 31.27)
		k.yaw -= signf(r.x) * .68
		k.give_boost(4.0, 1.06)
	if test == "assists": g.auto_gas = true; k.help = .95
	g.cam.wide = test in ["edge", "assists", "brake", "trick"]
	g.cam.calm = test in ["assists", "left"]
	var wheels := 0
	var margin := INF
	var airtime := 0.0
	var peak := 0.0
	var lifts := 0
	var saw_crate := false
	var steady := true
	var view_clear := true
	for tick in 380:
		var was: bool = k.soaring
		var steer := 0.0
		if was and test == "left": steer = -1.0
		if was and test == "right": steer = 1.0
		var brake := was and test == "brake"
		var tap: bool = test in ["trick", "brake"] and k.air > .45 and k.air < .47
		if test == "hop" and tick == 9 or test == "lip" and tick == 22: tap = true
		var gas := 0.0 if brake or test == "assists" else (.2 if test == "slow" else 1.0)
		var before: Vector3 = k.pos
		var along: float = k.s
		k.seat.put(Vector2(steer, 0), ["rb"] if tap else [], gas, 1.0 if brake else 0.0)
		g.steer(k.seat, null, DT)
		g._rules(DT)
		g.cam.follow(DT)
		if k.soaring and not was: lifts += 1
		if k.item_wait > 0 and k.soaring: saw_crate = true
		if k.pos.distance_to(before) > .85 or k.wet > 0 or k.way != 0 or k.lap != 0 or k.s < along: steady = false
		if not k.soaring and was: break
		if not k.soaring: continue
		peak = maxf(peak, k.pos.y - g.track.main.spot(k.s).y)
		airtime = k.air
		var at: Vector3 = r.frame.inverse() * k.pos
		var eye: Vector3 = r.frame.inverse() * g.cam.global_position
		if not roof.intersect_segment(eye, at + Vector3.UP).is_empty(): view_clear = false
		var viewport: Vector2 = g.cam.get_viewport().get_visible_rect().size
		for h in [0.0, 2.2]:
			var pixel: Vector2 = g.cam.unproject_position(k.pos + Vector3.UP * h)
			if pixel.y < 0 or pixel.y > viewport.y: view_clear = false
		if absf(at.z) > r.depth * .5 + 2.0: continue
		for x in [-.68, .68]: for z in [-1.0, 1.0]:
			var p := at + Vector3(x, 0, z)
			var hit := roof.intersect_segment(p + Vector3.UP * 12, p + Vector3.DOWN * 18)
			if not hit.is_empty():
				wheels += 1
				margin = minf(margin, p.y - hit.position.y)
	check(lifts == 1 and wheels > 60 and margin > .25, "%s roof crossing (%d takeoffs, %d wheel samples, %.2f m clear)" % [test, lifts, wheels, margin])
	check(airtime > 1.5 and peak > 9.0, test + " airtime")
	check(steady and view_clear, test + " smooth progress and clear camera")
	check(k.on_ground and k.landed > 0 and k.s > r.mid + r.depth * .5 and absf(k.x) < g.track.main.half[k.i], test + " landing on road")
	if test in ["trick", "lip"]: check(k.trick == 0 and k.boost > .65, test + " trick earns a boost on landing")
	if test == "left": check(k.x < -2.0, "can steer left in the air")
	if test == "right": check(k.x > 2.0, "can steer right in the air")
	if test == "brake": check(k.boost <= 0 and k.v < 22, "brake still works on descent")
	if test == "assists" and r.get("crate", false): check(saw_crate, "bonus crate in reach with steering help")
	if test in ["assists", "slow", "edge"]: print("CUP %s %s %.2f s, peak %.1f m, clearance %.2f m, landed %.1f m from lip" % [course, test, airtime, peak, margin, k.s - r.lip])

func bypass(g):
	var k = g.karts[0]
	var r: Dictionary = g.track.launch
	var w = g.track.main
	var headroom := true
	for i in range(-10, 11):
		var s: float = r.mid + i
		var j := int(s / w.step)
		for x in range(-int(w.wl[j] * 2), int(w.wr[j] * 2) + 1):
			var p: Vector3 = r.frame.inverse() * w.spot(s, x * .5)
			if not roof.intersect_segment(p + Vector3.UP * .1, p + Vector3.UP * 2.8).is_empty(): headroom = false
	check(headroom, "underpass clear from wall to wall")
	start(g, r.s - 2.0, -r.x, 22.0)
	var clear := true
	var reward := false
	for i in 220:
		k.drive(0, 1, 0, false, false, DT)
		g._rules(DT)
		var p: Vector3 = r.frame.inverse() * k.pos
		if not k.on_ground or not roof.intersect_segment(p, p + Vector3.UP * 3.5).is_empty(): clear = false
		if k.item_wait > 0 or k.boost > 0: reward = true
		if k.s > r.mid + r.depth: break
	check(clear and reward and k.s > r.mid + r.depth, "easy road below the roof with a pickup or boost")
	start(g, r.lip + 5.0, r.x, -6.0)
	for i in 90:
		k.drive(0, 0, 1, false, false, DT)
		if k.soaring: break
	check(k.s < r.lip and not k.soaring, "backing up over a ramp never launches")

func landings(g):
	var k = g.karts[0]
	var r: Dictionary = g.track.launch
	start(g, r.lip - .2, r.x, 22.0)
	k.pos.y = g.track.surface(0, k.i, k.t, k.x)
	k.drift = 1; k.drift_t = 1.2
	k.drive(0, 1, 0, false, true, DT)
	check(k.soaring and k.drift == 0 and k.boost > .9, "a charged drift pays out at the lip")
	# At play_check's triple speed a landing can cross more than one metre of height in a tick.
	for offset in [0.0, 1.7, 2.4]:
		start(g, r.lip - 1.11, r.x + offset, 25.5)
		k.pos.y = g.track.surface(0, k.i, k.t, k.x)
		var flew := false
		for tick in 64:
			k.drive(0, 1, 0, false, false, DT * 3)
			if k.soaring: flew = true
			if k.wet > 0 or (flew and k.on_ground): break
		check(flew and k.on_ground and k.wet <= 0 and k.pos.is_finite(), "hard landing stays on dry pavement")
	for gap in g.track.gaps:
		var bank: float = gap.s + gap.len
		start(g, bank - .15, 0, 22.0)
		k.on_ground = false; k.air = .45; k.vy = -10
		k.pos.y = g.track.main.spot(bank).y - 1.4
		k.drive(0, 1, 0, false, false, DT)
		check(k.wet > 0, "missing the far bank still triggers a rescue")
		for tick in 75: k.drive(0, 1, 0, false, false, DT)
		check(k.pos.is_finite() and k.wet <= 0 and k.on_ground and k.s > bank, "rescue returns to the road")

func computers(g):
	var k = g.karts[0]
	var r: Dictionary = g.track.launch
	var above := 0
	k.seat.kind = g.SEAT.CPU
	for i in 12:
		start(g, r.s - 27.0, 0, 21.0)
		k.help = 0
		k.seat.level = i % 3
		g.brains[0] = g.BRAIN.new(k.seat.level, i * 29 + 3)
		var flew := false
		for step in 330:
			g.think(k.seat, null, DT)
			g._rules(DT)
			if k.soaring: flew = true
			if k.on_ground and k.s > r.mid + r.depth * .5: break
		if flew: above += 1
		check(k.on_ground and k.s > r.mid + r.depth * .5, "computer %d rejoined" % i)
	k.seat.kind = g.SEAT.HUMAN
	check(above > 0 and above < 12, "computers use both routes")
	print("CUP %s computers over %d, under %d" % [course, above, 12 - above])

func assisted_lap(g):
	var k = g.karts[0]
	start(g, 0.0, 0.0, 0.0)
	g.auto_gas = true; k.help = .95
	for i in 4200:
		k.seat.put(Vector2.ZERO)
		g.steer(k.seat, null, DT)
		g._rules(DT)
		if k.lap == 1 or k.wrong > 2.0: break
	check(k.lap == 1 and k.pos.is_finite(), "auto gas and strong steering finish a lap")

## A child with the stick hard over one way or the other, always a little late. aim(): m to the right of the middle, INF = no plan at all.
func child(g, help: float, secs: float, aim: Callable) -> Dictionary:
	var k = g.karts[0]
	var w = g.track.main
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var seen := []
	var out := {"wrong": 0.0, "bumps": 0, "wet": 0, "off": 0.0, "roofs": 0, "cut": false}
	var hold := 0.0
	var stick := 0.0
	var was := 0.0
	g.auto_gas = true; k.help = help
	for i in int(secs / DT):
		var side: float = aim.call(k)
		if side == INF:
			hold -= DT
			if hold <= 0: hold = rng.randf_range(.15, 1.0); stick = [-1.0, 0.0, 1.0][rng.randi() % 3]
		else:
			var to: Vector3 = w.spot(k.s + 9.0 + k.v * .25, side) - k.pos
			seen.append(wrapf(k.yaw - atan2(-to.x, -to.z), -PI, PI))
			if seen.size() > 16: seen.pop_front()
			stick = signf(seen[0]) if absf(seen[0]) > .16 else 0.0
		var flying: bool = k.soaring
		var swam: bool = k.wet > 0
		k.seat.put(Vector2(stick, 0))
		g.steer(k.seat, null, DT)
		g._rules(DT)
		if k.wrong > .8: out.wrong += DT
		if k.crash > .99 and was <= .99: out.bumps += 1
		was = k.crash
		if k.off: out.off += DT
		if k.soaring and not flying: out.roofs += 1
		if k.wet > 0 and not swam: out.wet += 1
		if k.way > 0: out.cut = true
		if k.s > g.track.launch.mid + 30 and side != INF: break
	return out

func beginners(g):
	var k = g.karts[0]
	var r: Dictionary = g.track.launch
	var w = g.track.main
	for help in [.34, .95]:
		for x in [-3.0, 0.0, 3.0]:
			start(g, r.s - 34.0, x, 21.0)
			var up := child(g, help, 8.0, func(_k): return r.x)
			check(up.roofs == 1, "late steering still makes the ramp (help %.2f, from %.0f)" % [help, x])
	start(g, 0.0, 0.0, 0.0)
	var wild := child(g, .95, 60.0, func(_k): return INF)
	check(k.lap >= 1 and wild.wrong == 0 and wild.wet == 0 and wild.bumps <= 1 and wild.off < 2, "strong help keeps a wild driver on the road: %s, lap %d" % [wild, k.lap])
	print("CUP %s wild driver with strong help: %s" % [course, wild])
	# Turned around: the nose comes back by itself.
	start(g, 12.0, 0.0, 8.0)
	g.auto_gas = true; k.help = .95
	k.yaw += PI - .1
	for i in 150: g.steer(k.seat, null, DT)
	check(k.dir().dot(w.f[k.i]) > .8 and k.s > 12, "strong help turns a kart the right way round")
	for side in [-1.0, 1.0]:
		start(g, r.s - 25.0, 0.0, 21.0)
		g.auto_gas = true; k.help = .95
		var flew := false
		for i in 200:
			k.seat.put(Vector2(side, 0))
			g.steer(k.seat, null, DT)
			if k.soaring: flew = true
		check(flew == (side == signf(r.x)), "strong help: a push to the %s picks that lane" % ("right" if side > 0 else "left"))
	var c = g.track.ways[1]
	var way_out: float = signf(w.find(c.p[8], w.idx(int(c.s0 / w.step)))[2])
	for push in [way_out, 0.0]:
		start(g, c.s0 - 40.0, 0.0, 21.0)
		g.auto_gas = true; k.help = .95
		var cut := false
		for i in 540:
			k.seat.put(Vector2(push if k.way == 0 and k.s > c.s0 - 18 and k.s < c.s0 + 40 else 0.0, 0))
			g.steer(k.seat, null, DT)
			if k.way == 1: cut = true
			elif cut: break
		check(cut == (push != 0), "strong help: %s" % ("a push takes the shortcut" if push else "no push stays on the lap"))
		check(k.way == 0 and k.crash < 1, "back on the lap from the shortcut")

## Whoever drives at all gets over the river, whichever way the nose points. Rolling in slowly is still a splash.
func river(g):
	var k = g.karts[0]
	for gap in g.track.gaps:
		for v in [8.0, 17.0, 21.0, 29.0]:
			for x in [-4.0, 0.0, 4.0]:
				for nose in [-.35, 0.0, .35]:
					start(g, gap.s - 9.5, x, v)
					k.yaw += nose
					var wet := false
					for i in 200:
						k.v = v
						k.drive(0, 1, 0, false, false, DT)
						if k.wet > 0: wet = true; break
						if k.s > gap.s + gap.len + 4 and k.on_ground: break
					check(wet == (v < 10), "river at %.0f m/s from %.0f, nose %.2f" % [v, x, nose])

## The race waits for a person on the last lap, not for one who is a lap behind.
func last_flag(g):
	var k = g.karts[0]
	for lap in [2, 1]:
		start(g, 30.0, 0.0, 20.0)
		k.lap = lap; g.ended = false; g._over = 26.0
		g.tick(DT)
		check(g.ended == (lap < 2), "finish line stays open for a driver on lap %d" % (lap + 1))
	g.ended = false; g._over = 0.0

func run():
	physics_interpolation = false
	var host := Host.new()
	root.add_child(host)
	for id in CATALOG.CUPS:
		var info := CATALOG.of(id)
		course = info.track
		var g = load(info.script).new()
		g.host = host
		host.add_child(g)
		g.seats.append(load("res://games/seat.gd").new())
		g.set_meta("info", info)
		g.rng.seed = 42
		g.build()
		var r: Dictionary = g.track.launch
		var house: MeshInstance3D = g.land.get_node("Roof_" + r.roof)
		check(roof.create_from_faces(house.mesh.get_faces()), "landmark has geometry")
		check(house.transform.is_equal_approx(r.frame), "roof aligned with lane")
		for test in ["slow", "boost", "edge", "inside", "sweep", "left", "right", "brake", "trick", "hop", "lip", "assists"]: flight(g, test)
		bypass(g)
		landings(g)
		computers(g)
		assisted_lap(g)
		beginners(g)
		river(g)
		last_flag(g)
		g.free()
	host.free()
	print("CUP ", "PASS" if failures == 0 else "FAIL")
	quit(1 if failures else 0)
