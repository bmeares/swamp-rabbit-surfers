extends "res://../tools/check_reedy.gd"
# The Liberty Bridge: what one rides on (world/liberty.gd) against the paths at its ends, against the riders, and against the two
# models that are drawn there (assets/v2/landmarks/liberty_bridge.glb and its far copy). On the stage of check_reedy.gd, about 25 s.
#   tools/run_check.sh check_liberty
var L: GDScript        # world/liberty.gd
var B: Node3D          # the landmark's node
var inv: Transform3D   # world -> the bridge's frame

func tag() -> String: return "LIBERTY"

func run():
	await stage(["falls_park"])   # the park is there, the bridge's model not yet: what carries and holds a rider must not wait for it
	L = w.LIBERTY; B = w.landmarks.liberty_bridge; inv = B.transform.affine_inverse()
	rails("before the model is there")
	joins()
	for mode in ["walk", "bike"]: await lean(mode)
	await charge()
	var drawn: Array = w._lm_load(B.get_meta("lm"), B)
	for i in 3: await physics_frame
	rails("with the model")
	await models(drawn)
	await cross()
	await lean("bike")
	for n: Node in drawn: n.free()   # as the streaming does it when one is far away
	for i in 3: await physics_frame
	rails("after the model is gone again")
	done()

func on(a: float, s := 0.0, y := 0.0) -> Vector3: return B.transform * L.at(a, s, y)
func ray(from: Vector3, to: Vector3, mask := 1) -> Dictionary:
	q.from = from; q.to = to; q.collision_mask = mask
	return w.get_world_3d().direct_space_state.intersect_ray(q)
func spot() -> Vector3:   # where the rider is: (angle, metres aside, metres over the deck)
	var l := inv * p.global_position
	var k: Vector2 = L.where(l)
	return Vector3(k.x, k.y, l.y - L.deck_y(k.x))
func metres(a: float) -> String: return "%.1f m from the plaza" % ((a - L.EAST) * L.RADIUS)

# ---------------------------------------------------------------- floor and rails
func rails(state: String):
	var holes := []; var gaps := []
	for i in 219:
		var a: float = L.EAST + (0.35 + i * 0.5) / L.RADIUS
		for s: float in [-1.7, 0.0, 1.7]:
			var hit := ray(on(a, s, 0.8), on(a, s, -0.8))
			var off: float = 9.0 if hit.is_empty() else absf((inv * hit.position).y - L.deck_y(a))
			if off > 0.02: holes.append([off, metres(a)])
		if a < L.EAST + 1.05 / L.RADIUS or a > L.WEST - 1.05 / L.RADIUS: continue   # open there, for the paths
		for side: float in [-1.0, 1.0]:
			for h: float in [0.15, 0.6, 1.1]:
				var hit := ray(on(a, 0.0, h), on(a, side * 3.0, h))
				if hit.is_empty() or absf(L.where(inv * hit.position).y) < L.WALK - 0.05 or absf(L.where(inv * hit.position).y) > L.RAIL_S + 0.05: gaps.append([h, "%s side %+d" % [metres(a), side]])
	check(holes.is_empty(), "%s the deck is where the numbers say, along the whole bridge: %d places are not; %s" % [state, holes.size(), worst(holes)])
	check(gaps.is_empty(), "%s both rails stand closed from a hand to a metre over the deck: %d gaps; %s" % [state, gaps.size(), worst(gaps)])

# ---------------------------------------------------------------- the ends
func foot(at: Vector3) -> float:   # how deep a shoe or a tyre comes down there: a ball, for it does not fall into a crack as a ray does
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = 0.12
	ball.collision_mask = 1
	ball.exclude = q.exclude
	ball.transform.origin = at + Vector3.UP * 0.8
	ball.motion = Vector3.DOWN * 2.8
	return at.y + 0.8 - 0.12 - 2.8 * w.get_world_3d().direct_space_state.cast_motion(ball)[0]

func joins():
	for e in [["the plaza", L.EAST, -1.0], ["the west landing", L.WEST, 1.0]]:
		var steps := []; var kinds := {}
		for s: float in [-1.5, -0.75, 0.0, 0.75, 1.5]:
			var last := NAN
			for i in 71:   # every 5 cm from 1.5 m before the end of the deck to 2 m behind it
				var at: Vector3 = B.transform * (L.at(e[1], s) + L.west(e[1]) * e[2] * (i * 0.05 - 1.5))
				var y := foot(at)
				if absf(y - last) > 0.03: steps.append([absf(y - last), "%.2f m behind the end, %.2f m aside" % [i * 0.05 - 1.5, s]])
				last = y
				var hit := ray(at + Vector3.UP * 0.8, at + Vector3.DOWN * 0.3)
				if hit: kinds[str(hit.collider.name)] = true
		check(steps.is_empty(), "the deck runs on into %s without a step of more than 3 cm: %d steps; %s; one walks on %s" % [e[0], steps.size(), worst(steps), ", ".join(kinds.keys())])
		var fall := []   # where the rail leaves room for a body, the ground beside the deck has to be there
		for side: float in [-1.0, 1.0]:
			for i in 24:
				var a: float = e[1] - e[2] * i * 0.05 / L.RADIUS
				if ray(on(a, side, 0.6), on(a, side * 2.6, 0.6)): continue
				var at := on(a, side * 2.3)
				var hit := ray(at + Vector3.UP * 0.8, at + Vector3.DOWN * 9.0)
				var drop: float = at.y - hit.position.y if hit else 9.0
				if drop > 0.7: fall.append([drop, "%.2f m before the end, side %+d" % [i * 0.05, side]])
		check(fall.size() < 7, "nobody falls beside the end of the rails at %s: %d places without a rail over a drop; %s" % [e[0], fall.size(), worst(fall, 2)])

# ---------------------------------------------------------------- the rider, with pressed keys
func put(mode: String, a: float, s: float, toward: Vector3):   # on the deck, looking at a place in the world
	rider(mode, Vector2.ZERO, on(a, s).y)
	p.global_position = on(a, s, 0.2)
	p.rotation.y = atan2(-(toward - p.global_position).x, -(toward - p.global_position).z)
func toward(a: float, s: float):
	var v := on(a, s)
	head_for(Vector2(v.x, v.z))

## Along both rails from one end to the other, pressed against them all the way.
func lean(mode: String):
	for side: float in [-1.0, 1.0]:
		put(mode, L.EAST + 2.0 / L.RADIUS, side, on(L.EAST + 6.0 / L.RADIUS, side))
		var wide := 0.0; var low := 0.0; var ticks := 0; var last := spot(); var ease := 0; var touch := 0
		while ticks < 6000:
			await physics_frame
			ticks += 1
			var at := spot()
			wide = maxf(wide, at.y * side); low = minf(low, at.z)
			if at.x > L.WEST - 2.0 / L.RADIUS or at.z < -1.0: break
			touch += int(p.is_on_wall())
			if ticks % 60 == 0:   # pressed so hard that nothing moves: a little less
				ease = 60 if (at.x - last.x) * L.RADIUS < 1.0 else 0
				last = at
			ease -= 1
			toward(at.x + 3.0 / L.RADIUS, side * (1.0 if ease > 0 else 3.6))
		let_go()
		check(wide < 1.75 and low > -0.1 and spot().x > L.WEST - 3.0 / L.RADIUS and touch > 60, "%s along the rail %s, pressed against it: %.2f m from the middle at most, %.2f m under the deck, %d ticks at the rail, %s" % [mode, "over the falls" if side < 0 else "on the mast side", wide, -low, touch, metres(spot().x)])

## Straight at the rails with all the speed there is room for.
func charge():
	var wide := 0.0; var low := 0.0; var speed := 0.0; var out := []
	for i in 12:
		var side := -1.0 if i % 2 else 1.0
		var a: float = lerpf(L.EAST, L.WEST, (i + 0.7) / 12.4)
		put("bike", a, -side * 1.4, on(a, side * 5.0))
		for k in 90:
			press("sprint", 1.0)
			toward(a, side * 5.0)
			await physics_frame
			speed = maxf(speed, absf(p.speed))
		wide = maxf(wide, spot().y * side); low = minf(low, spot().z)
		if absf(spot().y) > 1.75 or spot().z < -0.1: out.append(metres(a))
	let_go()
	check(out.is_empty() and speed > 3.0, "nobody breaks through a rail: 12 times at up to %.1f m/s, %.2f m from the middle at most %s" % [speed, wide, ", ".join(out)])

## From the plaza to the west landing and back, as anybody rides it.
func cross():
	var way := []
	for i in range(-6, 117): way.append(L.at(clampf(L.EAST + i / L.RADIUS, L.EAST, L.WEST)) + L.west(L.EAST if i < 0 else L.WEST) * (minf(i, 0.0) + maxf(i - L.LEN, 0.0)))
	for back in [false, true]:
		if back: way.reverse()
		var from: Vector3 = B.transform * way[2]; var to: Vector3 = B.transform * way[4]
		var floor_y := ray(from + Vector3.UP, from + Vector3.DOWN * 2.0)
		rider("bike", Vector2(from.x, from.z), floor_y.position.y if floor_y else from.y)
		p.rotation.y = atan2(-(to - from).x, -(to - from).z)
		var k := 3; var ticks := 0; var side := 0.0; var bump := 0.0; var slow := 0; var top := 0.0; var up := NAN
		while k < way.size() - 1 and ticks < 3600:
			await physics_frame
			ticks += 1
			while k < way.size() - 1 and here().distance_to(Vector2((B.transform * way[k]).x, (B.transform * way[k]).z)) < 3.0: k += 1
			head_for(Vector2((B.transform * way[k]).x, (B.transform * way[k]).z))
			var at := spot()
			top = maxf(top, absf(p.speed))
			slow += int(ticks > 120 and absf(p.speed) < 2.0)
			if at.x > L.EAST and at.x < L.WEST:
				side = maxf(side, absf(at.y))
				if ticks > 60: bump = maxf(bump, absf(at.z))
		let_go()
		check(k >= way.size() - 1 and side < 1.2 and bump < 0.12 and slow == 0, "a rider crosses %s by keys: %s, %.0f s at up to %.1f m/s, %.2f m from the middle and %.2f m off the deck at most, %d ticks slow" % ["back to the plaza" if back else "from the plaza to the west", "there" if k >= way.size() - 1 else "stuck " + metres(spot().x), ticks / 60.0, top, side, bump, slow])

# ---------------------------------------------------------------- the two models
func models(drawn: Array):
	var near: MeshInstance3D = drawn[0].find_child("liberty_bridge", true, false)
	var far: MeshInstance3D = drawn[1].find_child("liberty_bridge", true, false) if drawn.size() > 1 else null
	if not check(near != null and far != null and near.visibility_range_end == far.visibility_range_begin, "there is a near and a far model, and one takes over where the other ends"): return
	as_drawn(near, DRAWN); as_drawn(far, WET)
	for i in 3: await physics_frame
	for e in [["near", DRAWN, 0.03, 0.05], ["far", WET, 0.08, 0.15]]:
		var deck := []; var hand := []; var mast := []
		for i in 105:
			var a: float = L.EAST + (0.5 + i * 1.04) / L.RADIUS
			for s: float in [-1.5, -0.8, 0.0, 0.8, 1.5]:
				var hit := ray(on(a, s, 0.7), on(a, s, -0.7), e[1])
				var off: float = 9.0 if hit.is_empty() else absf((inv * hit.position).y - L.deck_y(a))
				if off > e[2]: deck.append([off, metres(a)])
			for side: float in [-1.0, 1.0]:
				var high := -9.0   # the handrail is a pipe: look for its top a little to both sides
				for d: float in [-0.03, 0.0, 0.03]:
					var hit := ray(on(a, side * (L.RAIL_S + d), 1.7), on(a, side * (L.RAIL_S + d), 0.6), e[1])
					if hit: high = maxf(high, (inv * hit.position).y - L.deck_y(a))
				if absf(high - L.RAIL_Y) > e[3]: hand.append([absf(high - L.RAIL_Y), "%s side %+d" % [metres(a), side]])
		for i in 2:
			for y: float in [L.PAD_Y[i] + 1.0, 2.0, 7.0, 13.0, 19.0, L.MAST_TIP_Y - 0.4]:
				var c: Vector3 = L.mast(i, y); var d: Vector3 = L.west(L.MAST_A[i])
				var one := ray(B.transform * (c - d * 2.0), B.transform * (c + d * 2.0), e[1])
				var two := ray(B.transform * (c + d * 2.0), B.transform * (c - d * 2.0), e[1])
				var off: float = 9.0 if one.is_empty() or two.is_empty() else ((inv * one.position + inv * two.position) / 2.0).distance_to(c)
				if off > 0.12: mast.append([off, "mast %d at height %.1f" % [i, y]])
		check(deck.is_empty(), "the %s model's deck is the one that is ridden on, within %d cm: %d places are not; %s" % [e[0], e[2] * 100, deck.size(), worst(deck)])
		check(hand.is_empty(), "the %s model's handrails run where the numbers say, within %d cm: %d places do not; %s" % [e[0], e[3] * 100, hand.size(), worst(hand)])
		check(mast.is_empty(), "the %s model's masts lean as the numbers say: %d places do not; %s" % [e[0], mast.size(), worst(mast)])
	var bare := []   # one must not ride through a rail that is drawn
	for e in [[L.EAST, 1.0], [L.WEST, -1.0]]:
		for side: float in [-1.0, 1.0]:
			for i in 26:
				var a: float = e[0] + e[1] * i * 0.05 / L.RADIUS
				if ray(on(a, side, 0.6), on(a, side * 2.6, 0.6), DRAWN) and not ray(on(a, side, 0.6), on(a, side * 2.6, 0.6)): bare.append([i * 0.05, "%s side %+d" % [metres(a), side]])
	check(bare.size() <= 12, "the rails are solid as far as they are drawn, but for a hand at the ends: %d places are not; %s" % [bare.size(), worst(bare, 4)])
	# the same shape near and far: the far one has nothing of its own, and lacks no more than a few posts and hangers
	var a := cells(near); var b := cells(far)
	var wires := cells(drawn[0].find_child("liberty_wires", true, false)); var few := cells(drawn[1].find_child("liberty_wires", true, false))
	var more := apart(b.merged(few), a.merged(wires), 1); var less := apart(a, b.merged(few), 2)
	check(more.is_empty() and less.size() <= a.size() / 100, "the far model has the shape of the near one: %d of %d pieces stand where the near one has nothing, %d of %d of the near one are missing by a metre %s" % [more.size(), b.size() + few.size(), less.size(), a.size(), (more + less).slice(0, 3)])

const CELL := 0.5
func cells(m: MeshInstance3D) -> Dictionary:   # the half-metre cubes a mesh passes through
	var out := {}
	var f := m.mesh.get_faces()
	for i in range(0, f.size(), 3):
		var u := f[i + 1] - f[i]; var v := f[i + 2] - f[i]
		var n := maxi(1, ceili(maxf(u.length(), maxf(v.length(), (u - v).length())) / (CELL * 0.8)))
		for j in n + 1:
			for k in n + 1 - j: out[Vector3i(((f[i] + u * j / n + v * k / n) / CELL).floor())] = true
	return out
func apart(from: Dictionary, to: Dictionary, r: int) -> Array:   # cubes of the one with nothing of the other within r cubes
	var out := []
	for c: Vector3i in from:
		var found := false
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				for z in range(-r, r + 1): found = found or to.has(c + Vector3i(x, y, z))
		if not found: out.append(Vector3(c) * CELL)
	return out
