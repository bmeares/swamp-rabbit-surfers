extends "res://../tools/check_reedy.gd"
# The rim of the falls' model: there its own ground ends and the game's ground goes on, cut open for it. All around, corners
# included: no hole, no ledge a wheel would stop at, and a body walks across both ways. On the stage of check_reedy.gd, 20 s.
#   tools/run_check.sh check_b28_corners
const LEDGE := 0.25   # m: what the player's wheels climb (player.gd STEP_WHEEL)

func tag() -> String: return "B28_CORNERS"

func run():
	await stage()
	var rim := outline(1.0)
	var holes := []; var ledges := []; var n := 0; var seams := 0
	for e in rim:
		var last := {}
		for i in 46:   # from 2 m inside to 2.5 m outside, across the edge
			var hit := down(at_world(e[0] + e[1] * (i * 0.1 - 2.0)) + Vector2(0.0013, 0.0017), 14.0, -22.0)   # off the lattice of the terrain: between two of its cells a ray finds nothing
			n += 1
			if hit.is_empty(): holes.append([1.0, pt(at_world(e[0]))])
			elif not last.is_empty() and earth(hit) and earth(last) and hit.collider != last.collider:   # here the one ground goes over into the other
				seams += 1
				var jump: float = absf(hit.position.y - last.position.y) - 0.1 * tan(acos(minf(hit.normal.y, last.normal.y)))   # more than the slope itself
				if jump > LEDGE: ledges.append([jump, "%s, %.1f m outside" % [pt(at_world(e[0])), i * 0.1 - 2.0]])
			last = hit
	check(n > 15000 and holes.is_empty(), "the ground is closed all around the model: %d holes in %d places along %d m of rim; %s" % [holes.size(), n, rim.size(), worst(holes)])
	check(seams > 80 and ledges.is_empty(), "no ledge over %d cm where the two grounds meet: %d of %d places; %s" % [LEDGE * 100, ledges.size(), seams, worst(ledges)])
	await across(rim)
	done()

func earth(hit: Dictionary) -> bool: return str(hit.collider.name) in ["falls_park_ground", "Terrain3D"]

## The outline of the model's ground, every `step` metres: [place in the falls' frame, the way out], the corners of its boxes too.
func outline(step: float) -> Array:
	var out := []
	for b: Rect2 in F.boxes:
		for side in [[b.position, Vector2(b.end.x, b.position.y), Vector2.UP], [Vector2(b.position.x, b.end.y), b.end, Vector2.DOWN], [b.position, Vector2(b.position.x, b.end.y), Vector2.LEFT], [Vector2(b.end.x, b.position.y), b.end, Vector2.RIGHT]]:
			var m := ceili(side[0].distance_to(side[1]) / step)
			for i in m + 1:
				var l: Vector2 = side[0].lerp(side[1], float(i) / m)
				if not F.inside(l + side[2] * 0.3): out.append([l, side[2]])
	return out

## The real player with pressed keys, every 8 m out over the rim and back in, wherever there is open ground to walk on.
func across(rim: Array):
	var walked := 0; var stuck := []
	for k in range(0, rim.size(), 8):
		var e: Array = rim[k]
		var track := range(-5, 6).map(func(i): return down(at_world(e[0] + e[1] * i * 0.5) + Vector2(0.0013, 0.0017), 14.0, -22.0))
		if track.any(func(h): return h.is_empty() or not earth(h) or h.normal.y < 0.82): continue   # a path, a wall, stones, a slope nobody walks up
		if range(-5, 6).any(func(i): return not is_nan(F.water(e[0] + e[1] * i * 0.5)) or w._in_river_water(at_world(e[0] + e[1] * i * 0.5))): continue
		for way: float in [1.0, -1.0]:
			var from: Vector3 = track[0 if way > 0 else 10].position
			var to: Vector3 = track[10 if way > 0 else 0].position
			rider("walk", Vector2(from.x, from.z), from.y)
			p.rotation.y = atan2(-(to - from).x, -(to - from).z)
			for i in 300:
				await physics_frame
				head_for(Vector2(to.x, to.z))
				if here().distance_to(Vector2(to.x, to.z)) < 0.5: break
			let_go()
			walked += 1
			if here().distance_to(Vector2(to.x, to.z)) > 0.6 or absf(p.global_position.y - to.y) > 0.4: stuck.append([p.global_position.distance_to(to), "%s going %s" % [pt(at_world(e[0])), "out" if way > 0 else "in"]])
	check(walked >= 24 and stuck.is_empty(), "one walks over the rim both ways, %d times; stuck: %s" % [walked, worst(stuck)])
